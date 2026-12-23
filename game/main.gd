extends Node3D
## Starts the game and wires the parts together.
##
## Start-up: ask who is playing, then which island. Opening an island loads it
## (after backing it up), or builds a new one; draws it on background threads; puts
## the player on it; and saves it every minute and when it is left.
##
## Shared play: this PC's island can be open to visitors (NetHost), or this
## player can be visiting another PC's island (NetGuest). While visiting, the
## home island is saved and put away, and nothing of the visit is saved here.
##
## Run with "-- --smoke" for a self-check without a window: it builds a fresh
## test island, places/removes/undoes blocks, saves, reloads, compares, prints
## timings and exits with code 0 if everything matched.

const SMOKE_WORLD := "smoke_test"
const PICTURE_SIZE := Vector2i(640, 360)
const WORLD_CHUNKS := 16  # 16 x 16 chunks = a 256 x 256 block island
const AUTOSAVE_SECONDS := 60.0
const MARKER_LAYER := 2  # hidden in the islands' pictures

var world: VoxelWorld
var commands: WorldCommands
var atlas: TextureAtlas
var view: WorldView
var clock := DayClock.new()
var sky: DaySky
var herd: AnimalHerd  # only for this PC's own island
var animals: AnimalField  # what is drawn of them, also during a visit
var player: Player
var hud: Hud
var saves: SaveService
var meta := {}
var world_name := ""  # this PC's island that is open, or was last
var home_open := false  # world is this PC's own island, not a friend's
var voice := Voice.new()
var selected := 0
var smoke := false
var timings := {}
var _tint := Color.WHITE  # what the time of day last coloured everything with
var _ghost: MeshInstance3D
var _highlight: MeshInstance3D
var _autosave := 0.0
var _menu_ready := false
var _ready_to_play := false  # an island is on the screen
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
var _linking := false  # a grown-up is linking this PC with another one
var _link: NetGuest  # set while doing so
var avatars := {}  # seat number -> Avatar
var _new_name := ""  # typed, still choosing a picture
var _settings_for := ""  # whose settings a grown-up is changing
var _photo_for := ""  # whose photo a grown-up is adding, "" for a new player
var _file_dialog: FileDialog
var _asked := {}  # PCs whose list of players was fetched since the page opened
var _after_pin := ""  # what the PIN was asked for
var _go_home_reason := ""  # the visit ended while the island was still loading
var _backed_up := {}  # islands backed up since the game started
var _after_leaving := Callable()  # what to do once friends may be sent home
var _quitting := false
var _game_port := NetProtocol.GAME_PORT
var _find_port := NetProtocol.FIND_PORT


func _ready() -> void:
	InputSetup.setup()
	smoke = OS.get_cmdline_user_args().has("--smoke")
	if smoke:
		world_name = SMOKE_WORLD
	get_tree().auto_accept_quit = false
	sky = DaySky.new()
	add_child(sky)
	sky.setup(MARKER_LAYER)
	hud = Hud.new()
	add_child(hud)
	# "--data=folder", "--port=" and "--find-port=" let tests run several copies
	# of the game on one PC.
	var data := _arg_value("--data=")
	saves = SaveService.new(data if data != "" else "user://")
	store = PairingStore.new(data if data != "" else "user://")
	profiles = ProfileService.new(data if data != "" else "user://")
	voice.on = store.voice
	add_child(voice)
	Words.language = store.language
	hud.show_language()
	saves.empty_old_recycled()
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
	hud.islands_pressed.connect(_show_islands)
	hud.show_click_card(false)
	hud.show_sky()
	panel.show_play_buttons(false)
	_menu_ready = true
	if not smoke and _arg_value("--screenshot=") == "" and _arg_value("--name=") == "":
		_ask_who_plays()
		return
	# Tests and tools skip the menu.
	var mine := _my_islands()
	await _open_island(SMOKE_WORLD if smoke else (mine[0]["name"] if not mine.is_empty() else SaveService.new_name()))
	if smoke:
		_run_smoke_test()
	var shot := _arg_value("--screenshot=")
	if shot != "":
		_take_screenshot(shot)


## Loads one of this PC's islands (or builds it) and puts the player on it.
func _open_home() -> void:
	hud.set_loading(Words.t("Building your island..."), 0.0)
	await get_tree().process_frame
	var t := Time.get_ticks_msec()
	world = null
	if not smoke and saves.world_exists(world_name):
		hud.set_loading(Words.t("Opening your island..."), 0.05)
		if not _backed_up.has(world_name):  # once per game, not after every visit
			saves.backup_world(world_name)
			_backed_up[world_name] = true
		var loaded := saves.load_world(world_name)
		if loaded.is_empty():
			loaded = _recover_from_backup()
		if not loaded.is_empty():
			world = loaded["world"]
			meta = loaded["meta"]
	if world == null:
		voice.say("Building a new island!")
		await _generate_new()
	timings["world_ms"] = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	await _show_island(world)
	timings["mesh_ms"] = Time.get_ticks_msec() - t
	var start := _spawn_point()
	player.setup(world, start)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.pitch = -0.2
	player.flying = false
	player._apply_look()
	home_open = true
	# Everybody has their own place. "player" is where whoever played last was.
	if not _go_to_my_place():
		_go_to(meta.get("player", {}))
	_wake_nature(start)
	profiles.set_last_island(profiles.current_id, world_name)
	hud.stats_text = "island %.1f s, meshes %.1f s, %d CPU threads" % [
		timings["world_ms"] / 1000.0, timings["mesh_ms"] / 1000.0, OS.get_processor_count()]
	if saves.picture(world_name) == null:
		_take_picture()
	hud.hide_loading()


## The animals of this island and its time of day. An island from before there were
## animals gets them now.
func _wake_nature(start: Vector3) -> void:
	var time = meta.get("time")
	clock.time = fposmod(time, 1.0) if time is float and is_finite(time) else DayClock.MORNING
	herd = AnimalHerd.new(world, 12345 if smoke else 0)
	herd.player_at = _player_at
	if meta.get("animals") is Array:
		herd.from_list(meta["animals"])
	else:
		herd.populate(start)
	animals.show_state(herd.state())
	_show_time()


## Where the player in this seat is, or null.
func _player_at(slot: int):
	if slot == 0:
		return player.position
	return host.guest_position(slot) if host else null


func _here() -> Dictionary:
	return {
		"x": player.position.x, "y": player.position.y, "z": player.position.z,
		"yaw": player.yaw, "pitch": player.pitch, "flying": player.flying, "block": selected,
	}


func _go_to(place: Dictionary) -> void:
	if place.is_empty():
		return
	player.position = Vector3(place.get("x", 0.0), place.get("y", 0.0), place.get("z", 0.0))
	player.velocity = Vector3.ZERO
	player.yaw = place.get("yaw", 0.0)
	player.pitch = place.get("pitch", -0.2)
	player.flying = place.get("flying", false)
	player._apply_look()
	player.unstick()  # somebody may have built here since
	selected = clampi(int(place.get("block", selected)), 0, Blocks.PALETTE.size() - 1)
	hud.select(selected)


## False if the current player has not been on this island yet.
func _go_to_my_place() -> bool:
	var places = meta.get("players", {})
	if not (places is Dictionary) or not places.has(profiles.current_id):
		return false
	_go_to(places[profiles.current_id])
	return true


func _remember_my_place() -> void:
	meta["player"] = _here()
	if profiles.current_id != "":
		if not (meta.get("players") is Dictionary):
			meta["players"] = {}
		meta["players"][profiles.current_id] = _here()


# ---------- choosing an island ----------

## For the menu: every island on this PC, with its picture.
func _my_islands() -> Array:
	var out := []
	for one in saves.list_islands():
		if one["name"] != SMOKE_WORLD:
			out.append({"name": one["name"], "maker": one["made_by"], "picture": saves.picture(one["name"]),
				"open": home_open and one["name"] == world_name})
	return out


func _show_islands() -> void:
	if not _menu_ready or hud.help_open() or panel.waiting() or (not _ready_to_play and guest):
		return
	if home_open and _ready_to_play and not panel.is_open():
		_take_picture()
		save_now()
	var last := world_name if home_open else profiles.last_island(profiles.current_id)
	panel.islands.show_picker(_my_islands(), last, _ready_to_play, visiting)
	if not visiting:
		finder.start()
		_show_found_islands()
	_update_pause()


func _on_island_chosen(island: String) -> void:
	if home_open and island == world_name:
		_hide_panel()
		_grab_mouse()
		return
	_unless_friends_mind(_open_island.bind(island))


## A 7th island needs room, so one has to go first.
func _on_new_island() -> void:
	_unless_friends_mind(func():
		var mine := _my_islands()
		if mine.size() >= SaveService.MAX_ISLANDS:
			panel.islands.show_which_goes(mine)
		else:
			_open_island(SaveService.new_name()))


func _on_island_deleted(island: String) -> void:
	if (home_open and island == world_name) or saves.recycle(island) != OK:
		panel.toast("close", Words.t("The island could not be moved to the recycle bin. Nothing was deleted."))
		_show_islands()
		return
	_open_island(SaveService.new_name())


## Leaving an island sends visitors home, so ask first if there are any.
func _unless_friends_mind(action: Callable) -> void:
	if host == null or host.online_count() == 0:
		action.call()
		return
	_after_leaving = action
	var here := []
	for slot in host.guests:
		if host.guests[slot]["online"]:
			here.append(slot)
	panel.islands.show_leave(here)


func _on_leave_answered(leave: bool) -> void:
	if leave and _after_leaving.is_valid():
		_after_leaving.call()
	else:
		_show_islands()


## Leaves whatever is on the screen and opens one of this PC's islands.
func _open_island(island: String) -> void:
	_leave_island()
	world_name = island
	_hide_panel()
	await _open_home()
	visiting = false
	_set_playing(true)
	if store.hosting and not smoke:
		_open_door()
	_on_roster_changed()
	_grab_mouse()


func _leave_island() -> void:
	if home_open:
		if _ready_to_play:
			_take_picture()
			save_now()
		_close_door()
		home_open = false
		herd = null
	if guest:
		guest.leave()
		guest.queue_free()
		guest = null
		_on_roster_changed()
	_set_playing(false)


func _set_playing(on: bool) -> void:
	_ready_to_play = on
	panel.show_play_buttons(on)


## The child just clicked to get here, so the next click can already build.
func _grab_mouse() -> void:
	var focused := get_window().has_focus()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if focused else Input.MOUSE_MODE_VISIBLE
	player.wait_for_release = true
	hud.show_click_card(not focused and not smoke)


## A picture of the island for the menu, from behind and above the place where
## somebody last built, so a child recognises their own work.
func _take_picture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var at := player.position
	var turn := player.yaw
	var place = meta.get("built", null)
	if place is Array and place.size() == 4:
		at = Vector3(place[0], place[1], place[2])
		turn = place[3]
	var back := Vector3(0, 0, 1).rotated(Vector3.UP, turn)
	var eye := at + back * 13.0
	eye.y = at.y + 8.0
	for step in 14:  # stay above hills and trees on the way
		var p := at + back * step
		if world.in_bounds(Vector3i(p.floor())):
			eye.y = maxf(eye.y, minf(world.surface_y(int(p.x), int(p.z)) + 3.0, at.y + 26.0))
	var box := SubViewport.new()
	box.size = PICTURE_SIZE
	box.world_3d = get_viewport().find_world_3d()
	box.render_target_update_mode = SubViewport.UPDATE_ONCE
	var camera := Camera3D.new()
	camera.fov = 60.0
	camera.far = 180.0
	camera.cull_mask &= ~MARKER_LAYER
	box.add_child(camera)
	add_child(box)
	_colour_everything(Color.WHITE)  # pictures are always taken by day
	var now := clock.time
	clock.time = DayClock.SUNSET / 2.0
	sky.show_time(clock)
	camera.look_at_from_position(eye, at)
	camera.force_update_transform()
	RenderingServer.force_draw(false)
	var image := box.get_texture().get_image()
	clock.time = now
	_show_time()
	box.queue_free()
	if image and not image.is_empty():
		image.convert(Image.FORMAT_RGB8)
		saves.save_picture(world_name, image)


## Replaces whatever island is on screen with this one.
func _show_island(island: VoxelWorld) -> void:
	world = island
	if view:
		view.queue_free()
	view = WorldView.new()
	add_child(view)
	view.setup(world, atlas)
	if animals:
		animals.queue_free()
	animals = AnimalField.new()
	add_child(animals)
	_colour_everything(sky.tint)
	view.progress.connect(func(done, total): hud.set_loading(Words.t("Building your island..."), 0.4 + 0.6 * done / max(total, 1)))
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
	meta = {"seed": seed_value, "generator": TerrainGen.GENERATOR_VERSION, "made_by": profiles.current_id}
	hud.set_loading(Words.t("Building your island..."), 0.1)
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
	push_warning("World could not be loaded; keeping it in the recycle bin and making a new one.")
	saves.recycle(world_name)
	return {}


func _make_player() -> void:
	player = Player.new()
	add_child(player)
	player.place_requested.connect(_on_place)
	player.remove_requested.connect(_on_remove)
	player.pet_requested.connect(_on_pet)
	player.find_animal = func(eye, direction, reach): return animals.aimed_at(eye, direction, reach)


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
	m.layers = MARKER_LAYER
	add_child(m)
	return m


func _process(delta: float) -> void:
	if not _ready_to_play:
		return
	_live(delta)
	_update_markers()
	hud.show_flying(player.flying)
	_update_friends()
	_autosave += delta
	if _autosave >= AUTOSAVE_SECONDS:
		_autosave = 0.0
		save_now()


## Time passes, and the animals of this PC's own island live. During a visit the
## other PC says where they are; the clock only fills in between its messages.
func _live(delta: float) -> void:
	clock.advance(delta)
	if herd and herd.tick(delta, clock.daylight()):
		animals.show_state(herd.state())
	_show_time()


func _show_time() -> void:
	sky.show_time(clock)
	var at := player.position.floor()
	sky.follow(player.eye_position(), minf(world.surface_y(int(at.x), int(at.z)) + 1.0, player.position.y) if clock.daylight() < 0.2 else 0.0)
	if not sky.tint.is_equal_approx(_tint):
		_colour_everything(sky.tint)


func _colour_everything(tint: Color) -> void:
	_tint = tint
	view.set_tint(tint)
	animals.material.albedo_color = tint
	for slot in avatars:
		avatars[slot].set_tint(tint)


func _on_pet(animal: int) -> void:
	if profiles.age_of(profiles.current_id) == "little":
		voice.say(Animals.display_name(animals.views[animal].kind))
	if visiting:
		guest.request_pet(animal)
	else:
		_pet(0, animal)


## The host decides, because visitors may be too far away.
func _pet(slot: int, animal: int) -> void:
	if herd == null or animal < 0 or animal >= herd.animals.size() \
			or not NetHost.near_enough(_player_at(slot), herd.animals[animal]["pos"]):
		return
	herd.pet(animal, slot)
	animals.show_heart(animal)
	if host:
		host.send_petted(animal)


func _update_markers() -> void:
	hud.show_pet(player.animal >= 0)
	var t := player.target if player.animal < 0 else {}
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
	if not _menu_ready or panel.waiting():
		return
	if panel.is_open():
		if panel.mode() == "islands" and not _ready_to_play:
			if event.is_action_pressed("release_mouse"):
				_show_players()
			return  # there is no game to go back to
		if event.is_action_pressed("together") and panel.mode() == "players" and not _ready_to_play:
			_show_link()
		elif event.is_action_pressed("together") or event.is_action_pressed("release_mouse"):
			_close_panel()
		return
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
	elif event.is_action_pressed("together"):
		_toggle_together()
	elif event.is_action_pressed("undo"):
		_undo()
	elif event.is_action_pressed("toggle_fps"):
		hud.toggle_fps()
	elif event is InputEventKey and event.pressed and not event.echo:
		var group := Blocks.group_of(selected)
		if event.keycode >= KEY_1 and event.keycode <= KEY_9:
			var index: int = Blocks.GROUPS[group] + event.keycode - KEY_1
			if index < Blocks.group_end(group):
				_select(index)
			return
		if event.keycode == KEY_0:
			_select(Blocks.GROUPS[(group + 1) % Blocks.GROUPS.size()])
			return
		for i in NetProtocol.EMOTES.size():
			if event.is_action_pressed("emote_%d" % i):
				_emote(i)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_and_quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and _ready_to_play and not _paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.show_click_card(true)


func _save_and_quit() -> void:
	if _quitting:
		return
	_quitting = true
	voice.stop()
	if home_open and _ready_to_play and not smoke:
		_take_picture()
		save_now()
	get_tree().quit()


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
	if player:
		player.process_mode = Node.PROCESS_MODE_DISABLED if pause else Node.PROCESS_MODE_INHERIT
	if pause:
		_mouse_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _mouse_before
		if player:
			player.wait_for_release = true


func _select(index: int) -> void:
	selected = posmod(index, Blocks.PALETTE.size())
	hud.select(selected)
	if profiles.age_of(profiles.current_id) == "little":
		voice.say(Blocks.display_name(Blocks.PALETTE[selected]))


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
	if home_open and new_id != Blocks.AIR:
		meta["built"] = [pos.x, pos.y, pos.z, player.yaw]
	if Blocks.is_solid(new_id) and player.occupies(pos):
		player.unstick()


## Saves this PC's own island. During a visit there is nothing to save here:
## the island belongs to the other PC.
func save_now() -> Error:
	if not home_open:
		return OK
	_remember_my_place()
	if host:
		for slot in host.guests:
			host._remember_place(host.guests[slot])
		meta["guests"] = host.last_places
	if herd:
		meta["animals"] = herd.to_list()
		meta["time"] = clock.time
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
	panel.prompt.connect(voice.say)
	panel.speaker_pressed.connect(_on_speaker)
	panel.islands.island_chosen.connect(_on_island_chosen)
	panel.islands.new_pressed.connect(_on_new_island)
	panel.islands.back_pressed.connect(_show_islands)
	panel.islands.island_deleted.connect(_on_island_deleted)
	panel.islands.leave_answered.connect(_on_leave_answered)
	panel.islands.stop_pressed.connect(func(): _unless_friends_mind(_save_and_quit))
	panel.settings_pressed.connect(func(id):
		_settings_for = id
		_ask_pin("settings"))
	panel.remove_pressed.connect(func(id):
		_settings_for = id
		_ask_pin("remove"))
	panel.age_chosen.connect(func(id, age):
		profiles.set_age(id, age)
		_share_players()
		panel.show_settings(id, voice.on))
	panel.voice_switched.connect(func():
		voice.stop()
		voice.on = not voice.on
		store.voice = voice.on
		store.save()
		panel.show_settings(_settings_for, voice.on))
	panel.language_pressed.connect(_switch_language)
	panel.player_removed.connect(_on_player_removed)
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
		_hide_panel()
		_go_home())
	panel.stop_waiting_pressed.connect(_on_stop_waiting)
	panel.emote_pressed.connect(_emote)
	panel.grown_ups_pressed.connect(_ask_pin.bind("grown_ups"))
	panel.pin_entered.connect(_on_pin)
	panel.code_entered.connect(_on_code)
	panel.new_code_pressed.connect(func(): if host: host.open_pairing())
	panel.address_entered.connect(_on_address)
	panel.link_pressed.connect(_show_link)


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
	if not _menu_ready or hud.help_open() or panel.waiting():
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
		_change_player(func(): profiles.add(_new_name, picture, photo))
	else:
		_change_player(func():
			profiles.change(id, _new_name, picture, photo)
			profiles.choose(id))
	_share_players()


func _share_players() -> void:
	if host:
		host.send_players()
	if guest:
		guest.send_players()


## Says it again, or explains why nothing can be heard.
func _on_speaker(text: String) -> void:
	voice.say(text)
	if not voice.on:
		panel.toast("speaker", Words.t("The voice is off. To switch it on: pencil, green tick, lock."), 10.0)


## The next language, for everybody on this PC. The page is drawn and read again.
func _switch_language() -> void:
	Words.language = Words.next()
	store.language = Words.language
	store.save()
	hud.show_language()
	panel.draw_again()


# A photo needs the PIN, so children cannot browse the files on the PC.

func _choose_photo_file() -> void:
	if _file_dialog == null:
		_file_dialog = FileDialog.new()
		_file_dialog.use_native_dialog = true  # the normal Windows window
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.filters = PackedStringArray(["*.jpg,*.jpeg,*.png,*.webp;Photos"])
		_file_dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
		_file_dialog.file_selected.connect(_on_photo_file)
		add_child(_file_dialog)
	_file_dialog.title = Words.t("Choose a photo")
	_file_dialog.popup_centered(Vector2i(900, 600))


func _on_photo_file(path: String) -> void:
	if panel.mode() == "photo" and not panel.load_photo(path):
		panel.toast("close", Words.t("The game cannot open this file. Save the photo as JPG or PNG first."))


func _on_photo_cropped(id: String, image: Image) -> void:
	var photo := profiles.save_photo(image)
	if photo == "":
		panel.toast("close", Words.t("The photo could not be saved."))
		return
	_on_picture_chosen(id, ProfileService.PHOTO, photo)


func _on_photo_removed(id: String) -> void:
	profiles.remove_photo(id)
	_share_players()
	panel.show_pictures(id, profiles.picture_of(id), profiles.taken_pictures(id))


func _on_player_chosen(id: String) -> void:
	_change_player(profiles.choose.bind(id))


## Somebody else may take over the keyboard: they go on where they were, with
## the block they had. At the start of the game, picking an island comes next.
func _change_player(change: Callable) -> void:
	if home_open and _ready_to_play:
		_remember_my_place()
	change.call()
	_tell_my_name()
	if home_open and _ready_to_play:
		_go_to_my_place()
		profiles.set_last_island(profiles.current_id, world_name)
	_close_panel()


func _on_player_removed(id: String) -> void:
	profiles.remove(id)
	_share_players()
	_tell_my_name()
	_show_players()


func _tell_my_name() -> void:
	if host:
		host.my_name = profiles.current_name()
	if guest:
		guest.my_name = profiles.current_name()
	_on_roster_changed()


func my_pose() -> Array:
	if player == null:
		return [Vector3.ZERO, 0.0, 0.0, false]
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


## Back to the game, or to the islands if none is open yet.
func _close_panel() -> void:
	if _linking:
		_linking = false
		_ask_who_plays()
		return
	_hide_panel()
	if not _ready_to_play:
		_show_islands()


func _hide_panel() -> void:
	_linking = false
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
	h.nature = func(): return [clock.time, herd.state() if herd else PackedFloat32Array()]
	h.pet_wanted.connect(_pet)
	h.profiles = profiles
	h.players_changed.connect(_on_players_changed)
	h.last_places = meta.get("guests", {})
	if h.start(world, commands, store, _game_port, _find_port) != OK:
		h.free()
		panel.toast("close", Words.t("The game is already open in another window on this PC."))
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
		panel.toast("yes", Words.t("PIN saved. You need it to let another PC in or add a photo."))
	elif not store.check_pin(pin):
		panel.toast("lock", Words.t("Too many tries. Wait half a minute.") if store.pin_locked() else Words.t("That is not the PIN."))
		panel.show_pin(false)
		return
	if _after_pin == "photo":
		panel.show_photo(_photo_for, profiles.photo_of(_photo_for) != "")
		return
	if _after_pin == "remove":
		panel.show_remove(_settings_for)
		return
	if _after_pin == "settings":
		panel.show_settings(_settings_for, voice.on)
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
	panel.toast("yes", Words.t("The other PC can now visit whenever this island is open."))
	if panel.mode() == "grown_ups":
		_close_panel()


func _on_address(address: String) -> void:
	if not NetProtocol.is_home_address(address):
		panel.toast("close", Words.t("That is not a home network address. It looks like 192.168.1.20."))
		return
	if not store.extra_addresses.has(address):
		store.extra_addresses.append(address)
		store.save()
	if _linking:
		_show_link()
	else:
		_show_together()


# --- linking a new PC ---

## From "who is playing", before anybody plays here: with the code of another PC,
## its players appear on this one, and nobody has to be added twice.
func _show_link() -> void:
	_linking = true
	panel.show_link()
	finder.start()
	_show_found_islands()
	_update_pause()


## Without a code, for a PC that was linked before.
func _link_with(id: String, address: String, port: int, code := "") -> void:
	if _link:
		return
	_link = NetGuest.new()
	_link.list_only = true
	_link.profiles = profiles
	_link.ended.connect(_on_link_ended.bind(id, code != ""))
	add_child(_link)
	panel.show_waiting(true)
	_link.join(store, id, address, port, code)


func _on_link_ended(reason: String, id: String, by_code: bool) -> void:
	_link.queue_free()
	_link = null
	panel.show_waiting(false)
	if reason == "not_paired":
		store.forget_island(id)
	# Once the code was right the PCs are linked, even if the Wi-Fi drops right after.
	if reason == "done" or (by_code and store.islands.has(id)):
		_linking = false
		panel.toast("yes", Words.t("Linked! The players of the other PC are here now."))
		_on_players_changed()
		_show_players()
	else:
		_say_why(reason)
		_show_link()


# --- visiting another island ---

func _on_island(id: String) -> void:
	var f: Dictionary = finder.found.get(id, {})
	if f.is_empty():
		return
	if f["version"] != NetProtocol.VERSION:
		_say_why("version")
	elif _linking and store.islands.has(id):
		_link_with(id, f["address"], f["port"])
	elif store.islands.has(id):
		visit(id, f["address"], f["port"])
	else:
		panel.show_code_entry(id)  # the finder keeps running, so the address stays fresh


func _on_code(id: String, code: String) -> void:
	var f: Dictionary = finder.found.get(id, {})
	if f.is_empty():
		_say_why("unreachable")
		_close_panel()
	elif _linking:
		_link_with(id, f["address"], f["port"], code)
	else:
		visit(id, f["address"], f["port"], code)


func visit(id: String, address: String, port: int, code := "") -> void:
	if guest:
		return
	_hide_panel()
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
	guest.nature_received.connect(_on_nature)
	guest.petted.connect(func(animal): animals.show_heart(animal))
	add_child(guest)
	panel.show_waiting(true)
	_update_pause()
	guest.join(store, id, address, port, code)


func _on_entered(start: Vector3, yaw: float) -> void:
	if home_open and _ready_to_play:
		_take_picture()
		save_now()
	_close_door()
	home_open = false
	herd = null
	visiting = true
	_set_playing(false)
	_go_home_reason = ""
	panel.show_waiting(false)
	_update_pause()
	hud.set_loading(Words.t("Visiting your friend's island..."), 0.4)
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
	_set_playing(true)
	_on_roster_changed()
	_grab_mouse()
	if _go_home_reason != "":
		_on_visit_ended(_go_home_reason)


func _on_nature(time: float, state: PackedFloat32Array) -> void:
	if visiting and _ready_to_play:
		clock.time = time
		animals.show_state(state)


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
	if _link:
		_link.leave()
		_on_link_ended("", _link.host_id, false)
	elif visiting:
		_go_home()
	elif guest:
		guest.leave()
		_on_visit_ended("")


func _on_visit_ended(reason: String) -> void:
	if visiting and not _ready_to_play:
		_go_home_reason = reason  # finish loading first
		return
	_say_why(reason)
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
		if not _ready_to_play:
			_show_islands()


func _say_why(reason: String) -> void:
	match reason:
		"closed": panel.toast("home", Words.t("The other island closed. You are home again."))
		"lost": panel.toast("wifi", Words.t("The other PC did not come back. You are home again."))
		"unreachable": panel.toast("wifi", Words.t("Could not reach the other PC."))
		"full": panel.toast("full", Words.t("That island is full: five players are there."))
		"version": panel.toast("update", Words.t("The two PCs have different versions of the game. Update the older one."))
		"wrong_code": panel.toast("lock", Words.t("That code was not right."))
		"no_code": panel.toast("lock", Words.t("On the other PC, a grown-up needs to show a new code first."))
		"not_paired": panel.toast("lock", Words.t("This PC needs a new code from the other PC."))


## Back to the island this PC was on before the visit, or to the menu if the
## visit started there.
func _go_home() -> void:
	if not visiting or not _ready_to_play:
		return
	panel.show_waiting(false)
	if world_name != "" and saves.world_exists(world_name):
		await _open_island(world_name)
		return
	_leave_island()
	visiting = false
	hud.show_sky()
	_show_islands()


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
			a.set_tint(_tint)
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
