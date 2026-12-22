extends Node3D
## Starts the game and wires the parts together.
##
## Start-up: load the saved island (after backing it up), or build a new one;
## mesh it on background threads; put the player on it; autosave every minute
## and when the window closes.
##
## Run with "-- --smoke" for a self-check without a window: it builds a fresh
## test island, places/removes/undoes blocks, saves, reloads, compares, prints
## timings and exits with code 0 if everything matched.

const WORLD_NAME := "My Island"
const SMOKE_WORLD := "smoke-test"
const WORLD_CHUNKS := 16  # 16 x 16 chunks = a 256 x 256 block island
const AUTOSAVE_SECONDS := 60.0

var world: VoxelWorld
var commands: WorldCommands
var atlas: TextureAtlas
var view: WorldView
var player: Player
var hud: Hud
var saves: SaveService
var meta := {}
var world_name := WORLD_NAME
var selected := 0
var smoke := false
var timings := {}
var _ghost: MeshInstance3D
var _highlight: MeshInstance3D
var _autosave := 0.0
var _ready_to_play := false
var _mouse_before_help := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	InputSetup.setup()
	smoke = OS.get_cmdline_user_args().has("--smoke")
	if smoke:
		world_name = SMOKE_WORLD
	get_tree().auto_accept_quit = false
	_make_environment()
	hud = Hud.new()
	add_child(hud)
	saves = SaveService.new()
	await _start()


func _start() -> void:
	hud.set_loading("Building your island...", 0.0)
	await get_tree().process_frame

	var t := Time.get_ticks_msec()
	if not smoke and saves.world_exists(world_name):
		hud.set_loading("Opening your island...", 0.05)
		saves.backup_world(world_name)
		var loaded := saves.load_world(world_name)
		if loaded.is_empty():
			loaded = _recover_from_backup()
		if not loaded.is_empty():
			world = loaded["world"]
			meta = loaded["meta"]
	if world == null:
		await _generate_new()
	timings["world_ms"] = Time.get_ticks_msec() - t

	commands = WorldCommands.new(world)
	atlas = TextureAtlas.build()
	view = WorldView.new()
	add_child(view)
	view.setup(world, atlas)
	view.progress.connect(func(done, total): hud.set_loading("Building your island...", 0.4 + 0.6 * done / max(total, 1)))
	t = Time.get_ticks_msec()
	await view.build_all()
	timings["mesh_ms"] = Time.get_ticks_msec() - t

	_make_player()
	_make_markers()
	var icons: Array[Texture2D] = []
	for id in Blocks.PALETTE:
		icons.append(atlas.icon(id))
	hud.build_bar(icons)
	hud.select(selected)
	hud.block_selected.connect(_select)
	hud.undo_pressed.connect(_undo)
	hud.help_pressed.connect(_toggle_help)
	hud.hide_loading()
	hud.show_click_card(not smoke)
	hud.stats_text = "island %.1f s, meshes %.1f s, %d CPU threads" % [
		timings["world_ms"] / 1000.0, timings["mesh_ms"] / 1000.0, OS.get_processor_count()]
	_ready_to_play = true

	if smoke:
		_run_smoke_test()
	var shot := _arg_value("--screenshot=")
	if shot != "":
		_take_screenshot(shot)


func _arg_value(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return ""


## Developer helper: "-- --screenshot=C:/temp/island.png" saves a picture of
## the island from above the spawn point, then quits.
func _take_screenshot(path: String) -> void:
	hud.show_click_card(false)
	player.flying = true
	player.position += Vector3(-10, 14, 18)
	player.yaw = -0.5
	player.pitch = -0.45
	player._apply_look()
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("Screenshot saved to ", path)
	get_tree().quit()


func _generate_new() -> void:
	world = VoxelWorld.new(WORLD_CHUNKS, WORLD_CHUNKS)
	var seed_value := 12345 if smoke else randi()
	meta = {"seed": seed_value, "generator": TerrainGen.GENERATOR_VERSION}
	hud.set_loading("Building your island...", 0.1)
	var task := WorkerThreadPool.add_task(TerrainGen.generate.bind(world, seed_value), true, "terrain")
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	world.mark_all_dirty()
	if not smoke:
		saves.save_world(world, world_name, meta, true)


func _recover_from_backup() -> Dictionary:
	var backups := saves.list_backups(world_name)
	# Newest first; the newest one was made just now from the broken save, so
	# try the older ones too.
	for i in range(backups.size() - 1, -1, -1):
		if saves.restore_backup(world_name, backups[i]) == OK:
			var loaded := saves.load_world(world_name)
			if not loaded.is_empty():
				push_warning("World restored from backup %s" % backups[i])
				return loaded
	push_warning("World could not be loaded; making a new one.")
	return {}


func _make_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8fd3ff")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.fog_enabled = true
	env.fog_light_color = Color("a9ddff")
	env.fog_density = 0.0035
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _make_player() -> void:
	player = Player.new()
	add_child(player)
	var start := _spawn_point()
	player.setup(world, start)
	var saved: Dictionary = meta.get("player", {})
	if not saved.is_empty():
		player.position = Vector3(saved.get("x", start.x), saved.get("y", start.y), saved.get("z", start.z))
		player.yaw = saved.get("yaw", 0.0)
		player.pitch = saved.get("pitch", -0.2)
		player.flying = saved.get("flying", false)
		player._apply_look()
	commands.blockers.append(player.occupies)
	player.place_requested.connect(_on_place)
	player.remove_requested.connect(_on_remove)


## Middle of the island, on top of the ground (searching outwards for dry land).
func _spawn_point() -> Vector3:
	var cx := world.size_x() / 2
	var cz := world.size_z() / 2
	for r in range(0, 64, 2):
		for p in [Vector2i(cx + r, cz), Vector2i(cx - r, cz), Vector2i(cx, cz + r), Vector2i(cx, cz - r)]:
			var y := world.surface_y(p.x, p.y)
			if y >= TerrainGen.SEA_LEVEL and world.get_block_xyz(p.x, y, p.y) != Blocks.LEAVES:
				return Vector3(p.x + 0.5, y + 1.0, p.y + 0.5)
	return Vector3(cx + 0.5, Chunk.SIZE_Y - 2, cz + 0.5)


func _make_markers() -> void:
	_ghost = _marker(1.0, Color(1, 1, 1, 0.35))
	_highlight = _marker(1.02, Color(1, 1, 1, 0.18))


func _marker(size: float, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	box.material = mat
	m.mesh = box
	m.visible = false
	add_child(m)
	return m


func _process(delta: float) -> void:
	if not _ready_to_play:
		return
	_update_markers()
	hud.show_flying(player.flying)
	_autosave += delta
	if _autosave >= AUTOSAVE_SECONDS:
		_autosave = 0.0
		save_now()


func _update_markers() -> void:
	var t := player.target
	_highlight.visible = not t.is_empty()
	_ghost.visible = false
	if t.is_empty():
		return
	_highlight.position = Vector3(t["pos"]) + Vector3.ONE * 0.5
	var place_at: Vector3i = t["pos"] + t["normal"]
	var block := Blocks.PALETTE[selected]
	if commands.check(WorldCommands.place(place_at, block)) == "":
		_ghost.visible = true
		_ghost.position = Vector3(place_at) + Vector3.ONE * 0.5
		var c: Color = Blocks.DEFS[block]["top"][1]
		(_ghost.mesh as BoxMesh).material.albedo_color = Color(c, 0.45)


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_to_play:
		return
	if event.is_action_pressed("help"):
		_toggle_help()
		return
	if hud.help_open():
		# Only closing works here, so trying out the keys on the picture is safe.
		if event.is_action_pressed("release_mouse"):
			_toggle_help()
		return
	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			player.wait_for_release = true
			hud.show_click_card(false)
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_select(selected - 1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_select(selected + 1)
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.show_click_card(true)
	elif event.is_action_pressed("undo"):
		_undo()
	elif event.is_action_pressed("toggle_fps"):
		hud.toggle_fps()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_9:
			_select(event.keycode - KEY_1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _ready_to_play and not smoke:
			save_now()
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and _ready_to_play and not hud.help_open():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.show_click_card(true)


## Opens or closes the help picture. The player stands still while it is open,
## and afterwards the mouse goes back to what it was doing before.
func _toggle_help() -> void:
	if not _ready_to_play:
		return
	var opening := not hud.help_open()
	hud.show_help(opening)
	player.process_mode = Node.PROCESS_MODE_DISABLED if opening else Node.PROCESS_MODE_INHERIT
	if opening:
		_mouse_before_help = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _mouse_before_help


func _select(index: int) -> void:
	selected = posmod(index, Blocks.PALETTE.size())
	hud.select(selected)


func _on_place(pos: Vector3i) -> void:
	commands.apply(WorldCommands.place(pos, Blocks.PALETTE[selected]))


func _on_remove(pos: Vector3i) -> void:
	commands.apply(WorldCommands.remove(pos))


func _undo() -> void:
	commands.undo()


func save_now() -> Error:
	meta["player"] = {
		"x": player.position.x, "y": player.position.y, "z": player.position.z,
		"yaw": player.yaw, "pitch": player.pitch, "flying": player.flying,
	}
	return saves.save_world(world, world_name, meta)


# ---------- self-check (smoke test) ----------

func _run_smoke_test() -> void:
	var ok := true
	var faces := 0
	for child in view.get_children():
		if child is MeshInstance3D and child.mesh:
			faces += (child.mesh as ArrayMesh).surface_get_array_len(0) / 4
	print("SMOKE island %dx%d, %d visible faces" % [world.size_x(), world.size_z(), faces])

	# Build a 10 x 10 red floor high in the sky, then remove half, then undo.
	var base := Vector3i(world.size_x() / 2 - 5, Chunk.SIZE_Y - 4, world.size_z() / 2 - 5)
	var placed := 0
	for x in 10:
		for z in 10:
			if commands.apply(WorldCommands.place(base + Vector3i(x, 0, z), Blocks.RED)):
				placed += 1
	var removed := 0
	for x in 5:
		for z in 10:
			if commands.apply(WorldCommands.remove(base + Vector3i(x, 0, z))):
				removed += 1
	for i in 50:
		commands.undo()
	var red_count := 0
	for x in 10:
		for z in 10:
			if world.get_block(base + Vector3i(x, 0, z)) == Blocks.RED:
				red_count += 1
	ok = ok and placed == 100 and removed == 50 and red_count == 100
	print("SMOKE place=%d remove=%d after_undo=%d" % [placed, removed, red_count])
	await get_tree().process_frame  # let the changed chunks re-mesh
	ok = ok and view.pending_count() == 0

	var t := Time.get_ticks_msec()
	var err := saves.save_world(world, world_name, meta, true)
	timings["save_ms"] = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	var loaded := saves.load_world(world_name)
	timings["load_ms"] = Time.get_ticks_msec() - t
	var same: bool = not loaded.is_empty() and loaded["world"].checksum() == world.checksum()
	var backup := saves.backup_world(world_name, 2)
	ok = ok and err == OK and same and backup != ""
	print("SMOKE save=%s reload_matches=%s backup=%s" % [error_string(err), same, backup != ""])
	print("SMOKE timings %s" % JSON.stringify(timings))
	print("SMOKE RESULT: %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)
