extends Node3D
## Starts the game and wires the parts together.
##
## Start-up: load the saved island (after backing it up), or build a new one;
## mesh it on background threads; put the player on it; autosave every minute
## and when the window closes.
##
## Shared play: this PC's island can be open to visitors (NetHost), or this
## player can be visiting another PC's island (NetGuest). While visiting, the
## home island is saved and put away, and nothing of the visit is saved here.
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
var _mouse_before := Input.MOUSE_MODE_VISIBLE
var _paused := false

# Shared play
var store: PairingStore
var profiles: ProfileService  # who plays on this PC
var finder: IslandFinder
var panel: TogetherPanel
var host: NetHost  # set while this island is open to visitors
var guest: NetGuest  # set while joining or visiting another island
var visiting := false
var avatars := {}  # seat number -> Avatar
var _new_name := ""  # typed, still choosing a picture
var _photo_for := ""  # whose photo a grown-up is adding, "" for a new player
var _file_dialog: FileDialog
var _asked := {}  # PCs whose list of players was fetched since the page opened
var _after_pin := ""  # what the PIN was asked for
var _go_home_reason := ""  # the visit ended while the island was still loading
var _backed_up := false
var _game_port := NetProtocol.GAME_PORT
var _find_port := NetProtocol.FIND_PORT


func _ready() -> void:
	InputSetup.setup()
	smoke = OS.get_cmdline_user_args().has("--smoke")
	if smoke:
		world_name = SMOKE_WORLD
	get_tree().auto_accept_quit = false
	_make_environment()
	hud = Hud.new()
	add_child(hud)
	# "--data=folder", "--port=" and "--find-port=" let tests run several copies
	# of the game on one PC.
	var data := _arg_value("--data=")
	saves = SaveService.new(data if data != "" else "user://")
	store = PairingStore.new(data if data != "" else "user://")
	profiles = ProfileService.new(data if data != "" else "user://")
	if _arg_value("--name=") != "" and profiles.players.is_empty():
		profiles.add(_arg_value("--name="), ProfileService.PICTURES[0])
	if _arg_value("--port=") != "":
		_game_port = int(_arg_value("--port="))
	if _arg_value("--find-port=") != "":
		_find_port = int(_arg_value("--find-port="))
	_make_together()
	await _start()


func _start() -> void:
	atlas = TextureAtlas.build()
	await _open_home()
	_make_markers()
	var icons: Array[Texture2D] = []
	for id in Blocks.PALETTE:
		icons.append(atlas.icon(id))
	hud.build_bar(icons)
	hud.select(selected)
	hud.block_selected.connect(_select)
	hud.undo_pressed.connect(_undo)
	hud.help_pressed.connect(_toggle_help)
	hud.together_pressed.connect(_toggle_together)
	hud.show_click_card(not smoke)
	hud.stats_text = "island %.1f s, meshes %.1f s, %d CPU threads" % [
		timings["world_ms"] / 1000.0, timings["mesh_ms"] / 1000.0, OS.get_processor_count()]
	_ready_to_play = true
	if store.hosting and not smoke:
		_open_door()
	_on_roster_changed()
	if not smoke and _arg_value("--screenshot=") == "" and _arg_value("--name=") == "":
		_ask_who_plays()

	if smoke:
		_run_smoke_test()
	var shot := _arg_value("--screenshot=")
	if shot != "":
		_take_screenshot(shot)


## Loads this PC's own island (or builds the first one) and puts the player on it.
func _open_home() -> void:
	hud.set_loading("Building your island...", 0.0)
	await get_tree().process_frame
	var t := Time.get_ticks_msec()
	world = null
	if not smoke and saves.world_exists(world_name):
		hud.set_loading("Opening your island...", 0.05)
		if not _backed_up:  # once per game, not after every visit
			saves.backup_world(world_name)
			_backed_up = true
		var loaded := saves.load_world(world_name)
		if loaded.is_empty():
			loaded = _recover_from_backup()
		if not loaded.is_empty():
			world = loaded["world"]
			meta = loaded["meta"]
	if world == null:
		await _generate_new()
	timings["world_ms"] = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	await _show_island(world)
	timings["mesh_ms"] = Time.get_ticks_msec() - t
	var start := _spawn_point()
	player.setup(world, start)
	var saved: Dictionary = meta.get("player", {})
	if not saved.is_empty():
		player.position = Vector3(saved.get("x", start.x), saved.get("y", start.y), saved.get("z", start.z))
		player.yaw = saved.get("yaw", 0.0)
		player.pitch = saved.get("pitch", -0.2)
		player.flying = saved.get("flying", false)
		player._apply_look()
	hud.hide_loading()


## Replaces whatever island is on screen with this one.
func _show_island(island: VoxelWorld) -> void:
	world = island
	if view:
		view.queue_free()
	view = WorldView.new()
	add_child(view)
	view.setup(world, atlas)
	view.progress.connect(func(done, total): hud.set_loading("Building your island...", 0.4 + 0.6 * done / max(total, 1)))
	await view.build_all()
	if player == null:
		_make_player()
	commands = WorldCommands.new(world)
	commands.blockers.append(player.occupies)
	world.block_changed.connect(_on_block_changed)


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
	_update_friends()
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
	if panel.waiting():
		return
	if panel.is_open():
		if event.is_action_pressed("together") or event.is_action_pressed("release_mouse"):
			_toggle_together()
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
	elif event.is_action_pressed("together"):
		_toggle_together()
	elif event.is_action_pressed("undo"):
		_undo()
	elif event.is_action_pressed("toggle_fps"):
		hud.toggle_fps()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_9:
			_select(event.keycode - KEY_1)
			return
		for i in NetProtocol.EMOTES.size():
			if event.is_action_pressed("emote_%d" % i):
				_emote(i)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _ready_to_play and not smoke:
			save_now()
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and _ready_to_play and not _paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.show_click_card(true)


## Opens or closes the help picture.
func _toggle_help() -> void:
	if not _ready_to_play or panel.is_open() or panel.waiting():
		return
	hud.show_help(not hud.help_open())
	panel.show_play_buttons(not hud.help_open())
	_update_pause()


## The player stands still while a picture or window covers the game, and
## afterwards the mouse goes back to what it was doing before.
func _update_pause() -> void:
	var pause := hud.help_open() or panel.is_open() or panel.waiting()
	if pause == _paused:
		return
	_paused = pause
	player.process_mode = Node.PROCESS_MODE_DISABLED if pause else Node.PROCESS_MODE_INHERIT
	if pause:
		_mouse_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _mouse_before
		player.wait_for_release = true


func _select(index: int) -> void:
	selected = posmod(index, Blocks.PALETTE.size())
	hud.select(selected)


func _on_place(pos: Vector3i) -> void:
	if visiting:
		guest.request_place(pos, Blocks.PALETTE[selected])
	else:
		commands.apply(WorldCommands.place(pos, Blocks.PALETTE[selected]))


func _on_remove(pos: Vector3i) -> void:
	if visiting:
		guest.request_remove(pos)
	else:
		commands.apply(WorldCommands.remove(pos))


func _undo() -> void:
	if visiting:
		guest.request_undo()
	else:
		commands.undo()


func _on_block_changed(pos: Vector3i, _old: int, new_id: int) -> void:
	if Blocks.is_solid(new_id) and player.occupies(pos):
		player.unstick()


## Saves this PC's own island. During a visit there is nothing to save here:
## the island belongs to the other PC.
func save_now() -> Error:
	if visiting:
		return OK
	meta["player"] = {
		"x": player.position.x, "y": player.position.y, "z": player.position.z,
		"yaw": player.yaw, "pitch": player.pitch, "flying": player.flying,
	}
	if host:
		for slot in host.guests:
			host._remember_place(host.guests[slot])
		meta["guests"] = host.last_places
	return saves.save_world(world, world_name, meta)


# ---------- playing together ----------

func _make_together() -> void:
	finder = IslandFinder.new()
	finder.setup(store, _find_port)
	finder.changed.connect(_show_found_islands)
	add_child(finder)
	panel = TogetherPanel.new()
	panel.profiles = profiles
	add_child(panel)
	panel.closed.connect(_close_panel)
	panel.me_pressed.connect(_show_players)
	panel.player_chosen.connect(_on_player_chosen)
	panel.name_edit_pressed.connect(_edit_player)
	panel.name_entered.connect(_on_name_entered)
	panel.picture_chosen.connect(_on_picture_chosen)
	panel.add_photo_pressed.connect(func(id):
		_photo_for = id
		_ask_pin("photo"))
	panel.photo_file_wanted.connect(_choose_photo_file)
	panel.photo_cropped.connect(_on_photo_cropped)
	panel.photo_removed.connect(_on_photo_removed)
	panel.door_pressed.connect(_on_door)
	panel.island_pressed.connect(_on_island)
	panel.go_home_pressed.connect(func():
		_close_panel()
		_go_home())
	panel.stop_waiting_pressed.connect(_on_stop_waiting)
	panel.emote_pressed.connect(_emote)
	panel.grown_ups_pressed.connect(_ask_pin.bind("grown_ups"))
	panel.pin_entered.connect(_on_pin)
	panel.code_entered.connect(_on_code)
	panel.new_code_pressed.connect(func(): if host: host.open_pairing())
	panel.address_entered.connect(_on_address)


# --- who is playing ---

## At every start each child picks their own picture. Somebody new types a name
## and chooses a face. If this PC is paired, players made on the other PCs
## appear here by themselves.
func _ask_who_plays() -> void:
	if profiles.players.is_empty() and store.islands.is_empty():
		_edit_player("")
	else:
		_show_players()


func _show_players() -> void:
	if not _ready_to_play or hud.help_open() or panel.waiting() or panel.is_open():
		return
	_asked.clear()
	panel.show_players(profiles.players, profiles.current_id, profiles.can_add())
	if not visiting:
		finder.start()
	_update_pause()


## Compares lists of players with every paired PC whose island is open.
func _fetch_players() -> void:
	for id in finder.found:
		var f: Dictionary = finder.found[id]
		if _asked.has(id) or not store.islands.has(id) or f["version"] != NetProtocol.VERSION:
			continue
		_asked[id] = true
		var g := NetGuest.new()
		g.list_only = true
		g.profiles = profiles
		g.players_changed.connect(_on_players_changed)
		g.ended.connect(func(_reason): g.queue_free())
		add_child(g)
		g.join(store, id, f["address"], f["port"])


func _on_players_changed() -> void:
	if panel.mode() == "players":
		panel.show_players(profiles.players, profiles.current_id, profiles.can_add())
	if host:
		host.send_players()
	_tell_my_name()


## id "" means a new player.
func _edit_player(id: String) -> void:
	panel.show_name(id, profiles.name_of(id))
	_update_pause()


func _on_name_entered(id: String, text: String) -> void:
	_new_name = text
	panel.show_pictures(id, profiles.picture_of(id), profiles.taken_pictures(id))


func _on_picture_chosen(id: String, picture: String, photo := "") -> void:
	if id == "":
		profiles.add(_new_name, picture, photo)
	else:
		profiles.change(id, _new_name, picture, photo)
		profiles.choose(id)
	_share_players()
	_close_panel()
	_tell_my_name()


func _share_players() -> void:
	if host:
		host.send_players()
	if guest:
		guest.send_players()


# A photo needs the PIN, so children cannot browse the files on the PC.

func _choose_photo_file() -> void:
	if _file_dialog == null:
		_file_dialog = FileDialog.new()
		_file_dialog.use_native_dialog = true  # the normal Windows window
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.title = "Choose a photo"
		_file_dialog.filters = PackedStringArray(["*.jpg,*.jpeg,*.png,*.webp;Photos"])
		_file_dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
		_file_dialog.file_selected.connect(_on_photo_file)
		add_child(_file_dialog)
	_file_dialog.popup_centered(Vector2i(900, 600))


func _on_photo_file(path: String) -> void:
	if panel.mode() == "photo" and not panel.load_photo(path):
		panel.toast("close", "The game cannot open this file. Save the photo as JPG or PNG first.")


func _on_photo_cropped(id: String, image: Image) -> void:
	var photo := profiles.save_photo(image)
	if photo == "":
		panel.toast("close", "The photo could not be saved.")
		return
	_on_picture_chosen(id, ProfileService.PHOTO, photo)


func _on_photo_removed(id: String) -> void:
	profiles.remove_photo(id)
	_share_players()
	panel.show_pictures(id, profiles.picture_of(id), profiles.taken_pictures(id))


func _on_player_chosen(id: String) -> void:
	profiles.choose(id)
	_close_panel()
	_tell_my_name()


func _tell_my_name() -> void:
	if host:
		host.my_name = profiles.current_name()
	if guest:
		guest.my_name = profiles.current_name()
	_on_roster_changed()


func my_pose() -> Array:
	return [player.position, player.yaw, player.pitch, player.flying]


func _toggle_together() -> void:
	if not _ready_to_play or hud.help_open() or panel.waiting():
		return
	if panel.is_open():
		_close_panel()
	else:
		_show_together()


func _show_together() -> void:
	panel.show_main(store.device_id, host != null, guest.host_id if visiting else "")
	if host:
		host.close_pairing()
	if not visiting:
		finder.start()
		_show_found_islands()
	_update_pause()


func _close_panel() -> void:
	panel.close()
	finder.stop()
	if host:
		host.close_pairing()
	_update_pause()


func _show_found_islands() -> void:
	if panel.mode() == "players":
		_fetch_players()
		return
	var list := []
	for id in finder.found:
		var f: Dictionary = finder.found[id]
		list.append({"id": id, "players": f["players"], "paired": store.islands.has(id),
			"full": f["players"] >= NetProtocol.MAX_PLAYERS, "same_version": f["version"] == NetProtocol.VERSION})
	panel.set_islands(list)


# --- this island's door ---

func _on_door() -> void:
	if host:
		_close_door()
		store.hosting = false
		store.save()
	elif not store.has_pin():
		_ask_pin("door")  # a grown-up switches shared play on the first time
		return
	else:
		_open_door()
	_show_together()


func _open_door() -> bool:
	if host or visiting:
		return host != null
	var h := NetHost.new()
	h.spawn_point = _spawn_point()
	h.host_pose = my_pose
	h.my_name = profiles.current_name()
	h.profiles = profiles
	h.players_changed.connect(_on_players_changed)
	h.last_places = meta.get("guests", {})
	if h.start(world, commands, store, _game_port, _find_port) != OK:
		h.free()
		panel.toast("close", "The game is already open in another window on this PC.")
		return false
	h.roster_changed.connect(_on_roster_changed)
	h.emote_received.connect(_on_emote)
	h.device_paired.connect(_on_paired)
	add_child(h)
	host = h
	if not store.hosting:
		store.hosting = true
		store.save()
	return true


func _close_door() -> void:
	if host == null:
		return
	host.stop()
	meta["guests"] = host.last_places
	host.queue_free()
	host = null
	_on_roster_changed()


# --- pages for grown-ups ---

func _ask_pin(purpose: String) -> void:
	finder.stop()
	_after_pin = purpose
	panel.show_pin(not store.has_pin())


func _on_pin(pin: String) -> void:
	if not store.has_pin():
		store.set_pin(pin)
		panel.toast("yes", "PIN saved. You need it to let another PC in or add a photo.")
	elif not store.check_pin(pin):
		panel.toast("lock", "Too many tries. Wait half a minute." if store.pin_locked() else "That is not the PIN.")
		panel.show_pin(false)
		return
	if _after_pin == "photo":
		panel.show_photo(_photo_for, profiles.photo_of(_photo_for) != "")
		return
	if _after_pin == "door":
		_on_door()
		return
	if _open_door():
		host.open_pairing()
		panel.show_grown_ups(store.device_id, NetProtocol.my_addresses(), store.allowed.size())
	else:
		_show_together()


func _on_paired() -> void:
	panel.toast("yes", "The other PC can now visit whenever this island is open.")
	if panel.mode() == "grown_ups":
		_close_panel()


func _on_address(address: String) -> void:
	if not NetProtocol.is_home_address(address):
		panel.toast("close", "That is not a home network address. It looks like 192.168.1.20.")
		return
	if not store.extra_addresses.has(address):
		store.extra_addresses.append(address)
		store.save()
	_show_together()


# --- visiting another island ---

func _on_island(id: String) -> void:
	var f: Dictionary = finder.found.get(id, {})
	if f.is_empty():
		return
	if f["version"] != NetProtocol.VERSION:
		_on_visit_ended("version")
	elif store.islands.has(id):
		visit(id, f["address"], f["port"])
	else:
		panel.show_code_entry(id)  # the finder keeps running, so the address stays fresh


func _on_code(id: String, code: String) -> void:
	var f: Dictionary = finder.found.get(id, {})
	if f.is_empty():
		_on_visit_ended("unreachable")
		_show_together()
	else:
		visit(id, f["address"], f["port"], code)


func visit(id: String, address: String, port: int, code := "") -> void:
	if guest:
		return
	_close_panel()
	guest = NetGuest.new()
	guest.my_pose = my_pose
	guest.my_name = profiles.current_name()
	guest.profiles = profiles
	guest.players_changed.connect(_on_players_changed)
	guest.entered.connect(_on_entered)
	guest.rejoined.connect(_on_rejoined)
	guest.connection_lost.connect(_on_connection_lost)
	guest.ended.connect(_on_visit_ended)
	guest.roster_changed.connect(_on_roster_changed)
	guest.emote_received.connect(_on_emote)
	add_child(guest)
	panel.show_waiting(true)
	_update_pause()
	guest.join(store, id, address, port, code)


func _on_entered(start: Vector3, yaw: float) -> void:
	save_now()
	_close_door()
	visiting = true
	_ready_to_play = false
	_go_home_reason = ""
	panel.show_waiting(false)
	_update_pause()
	hud.set_loading("Visiting your friend's island...", 0.4)
	await _show_island(guest.world)
	commands.blockers.append(_friend_in_the_way)
	player.setup(world, start)
	player.velocity = Vector3.ZERO
	player.yaw = yaw
	player.flying = false
	player._apply_look()
	guest.finish_loading()
	player.unstick()
	hud.hide_loading()
	_ready_to_play = true
	_on_roster_changed()
	if _go_home_reason != "":
		_on_visit_ended(_go_home_reason)


func _on_connection_lost() -> void:
	panel.close()
	hud.show_help(false)
	panel.show_play_buttons(true)
	panel.show_waiting(true)
	_update_pause()


func _on_rejoined(chunks: Array[Vector2i]) -> void:
	view.refresh(chunks)
	player.unstick()
	panel.show_waiting(false)
	_update_pause()


func _on_stop_waiting() -> void:
	if visiting:
		_go_home()
	elif guest:
		guest.leave()
		_on_visit_ended("")


func _on_visit_ended(reason: String) -> void:
	if visiting and not _ready_to_play:
		_go_home_reason = reason  # finish loading first
		return
	match reason:
		"closed": panel.toast("home", "The other island closed. You are home again.")
		"lost": panel.toast("wifi", "The other PC did not come back. You are home again.")
		"unreachable": panel.toast("wifi", "Could not reach the other PC.")
		"full": panel.toast("full", "That island is full: five players are there.")
		"version": panel.toast("update", "The two PCs have different versions of the game. Update the older one.")
		"wrong_code": panel.toast("lock", "That code was not right.")
		"no_code": panel.toast("lock", "On the other PC, a grown-up needs to show a new code first.")
		"not_paired": panel.toast("lock", "This PC needs a new code from the other PC.")
	if visiting:
		_go_home()
		return
	if guest:
		if reason == "not_paired":
			store.forget_island(guest.host_id)
		guest.queue_free()
		guest = null
		panel.show_waiting(false)
		_update_pause()


func _go_home() -> void:
	if not visiting or not _ready_to_play:
		return
	_ready_to_play = false
	guest.leave()
	guest.queue_free()
	guest = null
	panel.show_waiting(false)
	_update_pause()
	_on_roster_changed()
	await _open_home()
	visiting = false
	_ready_to_play = true
	if store.hosting:
		_open_door()


# --- seeing each other ---

func roster() -> Dictionary:
	if host:
		return host.roster()
	return guest.roster if guest and visiting else {0: true}


## Seat number -> name of everybody on this island.
func player_names() -> Dictionary:
	if host:
		return host.names()
	return guest.names if guest and visiting else {0: profiles.current_name()}


func _on_roster_changed() -> void:
	var who := roster()
	var called := player_names()
	var me: int = guest.my_slot if guest and visiting else 0
	for slot in avatars.keys():
		if not who.has(slot) or slot == me:
			avatars[slot].queue_free()
			avatars.erase(slot)
	for slot in who:
		if slot == me:
			continue
		if not avatars.has(slot):
			var a := Avatar.new()
			a.setup(NetProtocol.COLORS[slot])
			a.visible = false  # until its first position arrives
			add_child(a)
			avatars[slot] = a
		avatars[slot].set_away(not who[slot])
		avatars[slot].set_player_name(called.get(slot, ""))
	panel.set_players(who, me, called)


func _update_friends() -> void:
	for slot in avatars:
		var pose: Array = []
		if host and host.guests.has(slot):
			var g: Dictionary = host.guests[slot]
			pose = [g["position"], g["yaw"], g["pitch"]]
		elif guest and guest.poses.has(slot):
			pose = guest.poses[slot]
		if not pose.is_empty():
			avatars[slot].set_pose(pose[0], pose[1], pose[2])
			avatars[slot].visible = true
	if host:
		hud.net_text = "island open, %d visiting" % host.online_count()
		if panel.mode() == "grown_ups":
			panel.set_code(host.pairing_code, host.pairing_seconds_left())
	else:
		hud.net_text = "visiting, delay %d ms" % guest.ping_ms() if visiting and guest else ""


func _friend_in_the_way(cell: Vector3i) -> bool:
	if guest == null:
		return false
	for slot in guest.poses:
		if slot != guest.my_slot and guest.roster.get(slot, false) and Player.body_overlaps(guest.poses[slot][0], cell):
			return true
	return false


func _emote(index: int) -> void:
	if visiting and guest:
		guest.request_emote(index)
	elif host and not host.guests.is_empty():
		host.send_emote(index)


func _on_emote(slot: int, index: int) -> void:
	if avatars.has(slot):
		avatars[slot].show_emote(TogetherPanel.EMOTE_ICONS[index])
	else:
		panel.show_my_emote(index)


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
	for i in 300:  # let the changed chunks re-mesh
		await get_tree().process_frame
		if view.pending_count() == 0:
			break
		OS.delay_msec(5)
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
