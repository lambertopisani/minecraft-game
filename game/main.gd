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
var weather := Weather.new()
var weather_view: WeatherView
var herd: AnimalHerd  # only for this PC's own island
var animals: AnimalField  # what is drawn of them, also during a visit
var player: Player
var collecting: Collecting  # building with only what is in the basket
var driving: Driving  # the race cars, and the one this player drives
var rewards: Rewards  # points for who is playing
var hud: Hud
var saves: SaveService
var meta := {}
var world_name := ""  # this PC's island that is open, or was last
var home_open := false  # world is this PC's own island, not a friend's
var voice := Voice.new()
var selected := 0
var smoke := false
var timings := {}
var _calm := false  # this PC's island has no night, weather or animals
var _tint := Color.WHITE  # what the time of day last coloured everything with
var _ghost: MeshInstance3D
var _highlight: MeshInstance3D
var _autosave := 0.0
var _menu_ready := false
var _ready_to_play := false  # an island is on the screen
var _mouse_before := Input.MOUSE_MODE_VISIBLE
var _paused := false

# Challenges
var run: ChallengeRun  # the one this player is doing, or null
var marks: ChallengeMarks
var shared: ChallengeRun  # one that everybody on the island does together, or null
var shared_marks: ChallengeMarks
var robots: RobotPanel
var robot_views := {}  # seat number -> RobotView of somebody else's robot
var _expected := {}  # blocks this player just asked for: position -> block
var _look_timer := 0.0
var _moved := false  # something happened, so draw it again and see whether it is done
var _overview: Camera3D  # set while looking at a whole model or picture
var _overview_turn := 0.0
var _placed := {}  # blocks that somebody put on this island while it was open
var _figure: Avatar  # this player, as seen from further back

# Shared play
var store: PairingStore
var profiles: ProfileService  # who plays on this PC
var sharing: Sharing  # what the other PCs share, and whether they see this one
var updates: Updates  # newer versions of the game, from and for linked PCs
var panel: TogetherPanel
var phone: PhoneLink  # tells the phone page on the NAS what was played
var host: NetHost  # set while this island is open to visitors
var desk: ParentDesk  # what a parent can do to this PC
var parent_host: ParentHost  # lets a parent's PC do so
var guest: NetGuest  # set while joining or visiting another island
var visiting := false
var _told_twins := false
var _linking := false  # a grown-up is linking this PC with another one
var _link: NetGuest  # set while doing so
var _code := ""  # typed to link this PC
var _code_pcs := []  # PCs that show a code and were not tried yet
var avatars := {}  # seat number -> Avatar
var _new_name := ""  # typed, still choosing a picture
var _settings_for := ""  # whose settings a grown-up is changing
var _photo_for := ""  # whose photo a grown-up is adding, "" for a new player
var _file_dialog: FileDialog
var _after_pin := ""  # what the PIN was asked for
var _go_home_reason := ""  # the visit ended while the island was still loading
var _backed_up := {}  # islands backed up since the game started
var _after_leaving := Callable()  # what to do once friends may be sent home
var _after_staying := Callable()  # or else
var _quitting := false
var _game_port := NetProtocol.GAME_PORT
var _find_port := NetProtocol.FIND_PORT
var _parent_port := NetProtocol.PARENT_PORT
var _parent_find_port := NetProtocol.PARENT_FIND_PORT


func _ready() -> void:
	InputSetup.setup()
	smoke = OS.get_cmdline_user_args().has("--smoke")
	if smoke:
		world_name = SMOKE_WORLD
	get_tree().auto_accept_quit = false
	sky = DaySky.new()
	add_child(sky)
	sky.setup(MARKER_LAYER)
	weather_view = WeatherView.new()
	add_child(weather_view)
	weather_view.setup(MARKER_LAYER)
	hud = Hud.new()
	add_child(hud)
	# "--data=folder", "--port=" and "--find-port=" let tests run several copies
	# of the game on one PC.
	var data := _arg_value("--data=")
	saves = SaveService.new(data if data != "" else "user://")
	store = PairingStore.new(data if data != "" else "user://")
	updates = Updates.new(store, data if data != "" else "user://", int(_arg_value("--port=")) + 4 if _arg_value("--port=") != "" else Updates.PORT,
		int(_arg_value("--find-port=")) if _arg_value("--find-port=") != "" else NetProtocol.FIND_PORT, _arg_value("--setup="))
	print("Block Island, version %d" % updates.build)
	if not smoke and updates.install():
		process_mode = Node.PROCESS_MODE_DISABLED
		get_tree().quit()  # the installer starts the new version
		return
	profiles = ProfileService.new(data if data != "" else "user://")
	voice.on = store.voice
	add_child(voice)
	var baskets := BasketService.new(data if data != "" else "user://")
	baskets.joined = profiles.joined
	collecting = Collecting.new(baskets, hud,
		func(): return profiles.players.map(func(p): return p["id"]))
	add_child(collecting)
	collecting.prompt.connect(voice.say)
	collecting.choose.connect(func(index, quietly): _select(index, 0, quietly))
	driving = Driving.new(self)
	add_child(driving)
	driving.prompt.connect(voice.say)
	driving.racing.prompt.connect(voice.say)
	hud.add_child(driving.view)
	rewards = Rewards.new(self)
	add_child(rewards)
	rewards.prompt.connect(voice.say)
	rewards.view.pressed.connect(_show_points)
	hud.add_child(rewards.view)
	Words.language = store.language
	hud.show_language()
	collecting.view.show_language()
	driving.view.show_language()
	driving.racing.view.show_language()
	rewards.view.show_language()
	saves.empty_old_recycled()
	if _arg_value("--name=") != "" and profiles.players.is_empty():
		profiles.add(_arg_value("--name="), ProfileService.PICTURES[0])
	if _arg_value("--port=") != "":
		_game_port = int(_arg_value("--port="))
		_parent_port = _game_port + 2
	if _arg_value("--find-port=") != "":
		_find_port = int(_arg_value("--find-port="))
		_parent_find_port = _find_port + 2
	_make_together()
	await _start()


func _start() -> void:
	store.identity()  # made the first time, which takes a moment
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
	hud.challenges_pressed.connect(_show_challenges)
	hud.look_pressed.connect(_toggle_overview)
	hud.step_back_pressed.connect(_step_back)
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
func _open_home(landscape: String) -> void:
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
		voice.say(Landscapes.DEFS[landscape]["say"])
		await _generate_new(landscape)
	timings["world_ms"] = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	await _show_island(world, store.device_id)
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
		_resume_challenge()
	_wake_nature(start)
	profiles.set_last_island(profiles.current_id, world_name)
	hud.stats_text = "island %.1f s, meshes %.1f s, %d CPU threads" % [
		timings["world_ms"] / 1000.0, timings["mesh_ms"] / 1000.0, OS.get_processor_count()]
	if saves.picture(world_name) == null:
		_take_picture()
	hud.hide_loading()


## The animals of this island, its time of day and its weather. An island from before there were
## animals gets them now.
func _wake_nature(start: Vector3) -> void:
	var time = meta.get("time")
	clock.time = fposmod(time, 1.0) if time is float and is_finite(time) else DayClock.MORNING
	_calm = Landscapes.is_calm(Landscapes.of(meta))
	if _calm:
		clock.time = DayClock.SUNSET / 2.0  # and there it stays
	weather = Weather.new(Landscapes.of(meta), meta.get("weather"))
	herd = AnimalHerd.new(world, 12345 if smoke else 0)
	herd.player_at = _player_at
	herd.cars_at = driving.moving
	if meta.get("animals") is Array:
		herd.from_list(meta["animals"])
	else:
		herd.populate(start, Landscapes.of(meta))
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
	_resume_challenge()
	return true


func _remember_my_place() -> void:
	meta["player"] = _here()
	if profiles.current_id != "":
		if not (meta.get("players") is Dictionary):
			meta["players"] = {}
		meta["players"][profiles.current_id] = _here()
		if not (meta.get("challenges") is Dictionary):
			meta["challenges"] = {}
		if run:
			meta["challenges"][profiles.current_id] = run.to_dict()
		else:
			meta["challenges"].erase(profiles.current_id)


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
	if not _menu_ready or hud.help_open() or panel.waiting() or robots.is_open() or _overview or (not _ready_to_play and guest):
		return
	if home_open and _ready_to_play and not panel.is_open():
		_take_picture()
		save_now()
	var last := world_name if home_open else profiles.last_island(profiles.current_id)
	panel.islands.show_picker(_my_islands(), last, _ready_to_play, visiting)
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
	var mine := _my_islands()
	if mine.size() >= SaveService.MAX_ISLANDS:
		panel.islands.show_which_goes(mine)
	else:
		panel.islands.show_landscapes()


func _on_landscape_chosen(landscape: String) -> void:
	_unless_friends_mind(func(): _open_island(SaveService.new_name(), landscape))


func _on_island_deleted(island: String) -> void:
	if (home_open and island == world_name) or saves.recycle(island) != OK:
		panel.toast("close", Words.t("The island could not be moved to the recycle bin. Nothing was deleted."))
		_show_islands()
		return
	_on_new_island()


## Leaving an island sends visitors home, so ask first if there are any.
func _unless_friends_mind(action: Callable, otherwise := _show_islands) -> void:
	if host == null or host.online_count() == 0:
		action.call()
		return
	_after_leaving = action
	_after_staying = otherwise
	var here := []
	for slot in host.guests:
		if host.guests[slot]["online"]:
			here.append(slot)
	var worn := {}
	for slot in here:
		worn[slot] = color_of(slot)
	panel.islands.show_leave(here, worn)


func _on_leave_answered(leave: bool) -> void:
	if leave and _after_leaving.is_valid():
		_after_leaving.call()
	else:
		_after_staying.call()


## Leaves whatever is on the screen and opens one of this PC's islands. A new one
## gets this landscape.
func _open_island(island: String, landscape := Landscapes.MEADOW) -> void:
	_leave_island()
	world_name = island
	_hide_panel()
	await _open_home(landscape)
	visiting = false
	_set_playing(true)
	if store.hosting and not smoke:
		_open_door()
	_on_roster_changed()
	_grab_mouse()


func _leave_island() -> void:
	driving.get_out()
	_end_challenges()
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
	if desk.is_frozen():
		return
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
	var figure := _figure != null and _figure.visible
	if figure:
		_figure.visible = false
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
	if figure:
		_figure.visible = true
	box.queue_free()
	if image and not image.is_empty():
		image.convert(Image.FORMAT_RGB8)
		saves.save_picture(world_name, image)


## Replaces whatever island is on screen with this one. owner: the PC it belongs to.
func _show_island(island: VoxelWorld, owner_id: String) -> void:
	world = island
	_placed.clear()
	if view:
		view.queue_free()
	view = WorldView.new()
	add_child(view)
	view.setup(world, atlas)
	if animals:
		animals.queue_free()
	animals = AnimalField.new()
	add_child(animals)
	weather_view.show_island(world)
	collecting.show_island(world, owner_id)
	# A visitor hears from the other PC whether there are cars.
	driving.show_island(world, owner_id == store.device_id and Landscapes.of(meta) == Landscapes.RACE_TRACK)
	_colour_everything(sky.tint)
	view.progress.connect(func(done, total): hud.set_loading(Words.t("Building your island..."), 0.4 + 0.6 * done / max(total, 1)))
	await view.build_all()
	if player == null:
		_make_player()
	commands = WorldCommands.new(world)
	commands.blockers.append(player.occupies)
	commands.blockers.append(driving.cars.in_the_way)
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


func _generate_new(landscape: String) -> void:
	world = VoxelWorld.new(WORLD_CHUNKS, WORLD_CHUNKS)
	var seed_value := 12345 if smoke else randi()
	meta = {"seed": seed_value, "generator": TerrainGen.GENERATOR_VERSION, "landscape": landscape, "made_by": profiles.current_id}
	hud.set_loading(Words.t("Building your island..."), 0.1)
	var task := WorkerThreadPool.add_task(TerrainGen.generate.bind(world, seed_value, landscape), true, "terrain")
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
	player.camera.make_current()  # not the one of the race cars
	player.place_requested.connect(_on_place)
	player.remove_requested.connect(_on_remove)
	player.pet_requested.connect(_on_pet)
	player.pick_requested.connect(func(thing): collecting.pick(thing, selected))
	player.find_thing = collecting.field.aimed_at
	player.ride_requested.connect(driving.ask)
	player.find_car = driving.aimed_at
	player.paint_requested.connect(_on_paint)
	player.find_fill = _find_fill
	player.find_animal = func(eye, direction, reach): return animals.aimed_at(eye, direction, reach)


## Middle of the island, on top of the ground (searching outwards for dry land), or
## the pit lane of a race track.
func _spawn_point() -> Vector3:
	var cx := world.size_x() / 2
	var cz := world.size_z() / 2
	if Landscapes.of(meta) == Landscapes.RACE_TRACK:
		var at := RaceTrack.start(world)
		return Vector3(at.x + 0.5, world.surface_y(at.x, at.y) + 1.0, at.y + 0.5)
	for r in range(0, 64, 2):
		for p in [Vector2i(cx + r, cz), Vector2i(cx - r, cz), Vector2i(cx, cz + r), Vector2i(cx, cz - r)]:
			var y := world.surface_y(p.x, p.y)
			if y >= TerrainGen.SEA_LEVEL and world.get_block_xyz(p.x, y, p.y) in [Blocks.GRASS, Blocks.SAND, Blocks.SNOW, Blocks.STONE]:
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
	if not _ready_to_play or desk.all_stopped():
		return
	_live(delta)
	collecting.tick(delta, profiles.current_id, run != null or shared != null, selected, player.position)
	_update_markers()
	hud.show_flying(player.flying)
	driving.tick(delta)
	rewards.tick(delta)
	_update_friends()
	_update_figure()
	_update_challenges(delta)
	_autosave += delta
	if _autosave >= AUTOSAVE_SECONDS:
		_autosave = 0.0
		save_now()


## Time passes, and the animals of this PC's own island live. During a visit the
## other PC says where they are; the clock only fills in between its messages.
func _live(delta: float) -> void:
	if visiting or not _calm:
		clock.advance(delta)
	if profiles.settings.value("night") == "off":
		clock.time = DayClock.SUNSET / 2.0
	if herd and not _calm:
		weather.advance(delta)
	weather.glide(delta)
	if herd and herd.tick(delta, clock.daylight()):
		animals.show_state(herd.state())
	_show_time()
	weather_view.show_weather(weather, clock, player.eye_position(), sky.tint, delta)


func _show_time() -> void:
	sky.show_time(clock, smoothstep(0.5, 1.0, weather.clouds) * 0.9)
	var at := player.position.floor()
	sky.follow(player.eye_position(), minf(world.surface_y(int(at.x), int(at.z)) + 1.0, player.position.y) if clock.daylight() < 0.2 else 0.0)
	var tint := sky.tint
	for r in [run, shared]:
		if r and r.goal["type"] in ["paint", "build"]:
			tint = sky.tint.lerp(Color.WHITE, 0.6)  # a night light, or red and orange look the same
	if not tint.is_equal_approx(_tint):
		_colour_everything(tint)


func _colour_everything(tint: Color) -> void:
	_tint = tint
	view.set_tint(tint)
	animals.material.albedo_color = tint
	collecting.field.material.albedo_color = tint
	driving.material.albedo_color = tint
	if driving._me:
		driving._me.set_tint(tint)
	if _figure:
		_figure.set_tint(tint)
	for slot in avatars:
		avatars[slot].set_tint(tint)


func _on_pet(animal: int) -> void:
	if run:
		run.on_pet(animals.views[animal].kind)
		_challenge_moved()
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
	hud.show_aim(player.animal >= 0, player.car >= 0, not driving.is_on())
	collecting.view.show_aim(player.thing >= 0)
	var t := player.target if player.animal < 0 and player.thing < 0 and player.car < 0 else {}
	_highlight.visible = not t.is_empty()
	_ghost.visible = false
	if player.animal < 0 and not player.fill.is_empty():
		_highlight.visible = player.fill["paint"]
		_highlight.position = Vector3(player.fill["pos"]) + Vector3.ONE * 0.5
		_ghost.visible = not player.fill["paint"]
		_ghost.position = _highlight.position
		(_ghost.mesh as BoxMesh).material.albedo_color = Color(ChallengePicture.colour(Blocks.PALETTE[selected]), 0.75)
		return
	if t.is_empty():
		return
	_highlight.position = Vector3(t["pos"]) + Vector3.ONE * 0.5
	var place_at: Vector3i = t["pos"] + t["normal"]
	var block := Blocks.PALETTE[selected]
	if collecting.can_place(block) and commands.check(WorldCommands.place(place_at, block)) == "":
		_ghost.visible = true
		_ghost.position = Vector3(place_at) + Vector3.ONE * 0.5
		var c: Color = Blocks.DEFS[block]["top"][1]
		(_ghost.mesh as BoxMesh).material.albedo_color = Color(c, 0.45)


func _unhandled_input(event: InputEvent) -> void:
	if not _menu_ready or panel.waiting() or desk.page.covers():
		return
	if panel.is_open():
		if panel.mode() == "islands" and not _ready_to_play:
			if event.is_action_pressed("release_mouse"):
				_show_players()
			return  # there is no game to go back to
		if event.is_action_pressed("challenges") and panel.mode() == "challenges":
			_close_panel()
		elif event.is_action_pressed("together") and panel.mode() == "players" and not _ready_to_play:
			_show_link()
		elif event.is_action_pressed("together") or event.is_action_pressed("release_mouse"):
			_close_panel()
		return
	if not _ready_to_play:
		return
	if robots.is_open():
		if event.is_action_pressed("release_mouse") or event.is_action_pressed("challenges"):
			_close_robot()
		return
	if _overview:
		if event.is_action_pressed("release_mouse") or event.is_action_pressed("look_at_all") \
				or (event is InputEventMouseButton and event.pressed):
			_toggle_overview()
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
		if driving.is_on():
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_select(selected - 1, -1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_select(selected + 1, 1)
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.show_click_card(true)
	elif event.is_action_pressed("together"):
		_toggle_together()
	elif event.is_action_pressed("challenges"):
		_show_challenges()
	elif event.is_action_pressed("toggle_fps"):
		hud.toggle_fps()
	elif event is InputEventKey and event.pressed and not event.echo and _emote_key(event):
		pass
	elif driving.is_on():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_1, KEY_2]:
			driving.racing.ask(Race.FOR_FUN if event.keycode == KEY_1 else Race.WITH_WINNER)
		return  # there is nothing to build with in a car
	elif event.is_action_pressed("look_at_all"):
		_toggle_overview()
	elif event.is_action_pressed("step_back"):
		_step_back()
	elif event.is_action_pressed("basket"):
		collecting.toggle()
	elif event.is_action_pressed("undo"):
		_undo()
	elif event is InputEventKey and event.pressed and not event.echo:
		var group := Blocks.group_of(selected)
		if event.keycode >= KEY_1 and event.keycode <= KEY_9:
			var index: int = Blocks.GROUPS[group] + event.keycode - KEY_1
			if index < Blocks.group_end(group):
				_select(index)
			return
		if event.keycode == KEY_0:
			_select(Blocks.GROUPS[(group + 1) % Blocks.GROUPS.size()])


func _emote_key(event: InputEvent) -> bool:
	for i in NetProtocol.EMOTES.size():
		if event.is_action_pressed("emote_%d" % i):
			_emote(i)
			return true
	return false


## The block bar makes room for the map and the keys of the car.
func show_driving(on: bool) -> void:
	hud.show_building(not on)
	collecting.view.visible = not on
	driving.view.visible = on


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
	collecting.save()
	if home_open and _ready_to_play and not smoke:
		_take_picture()
		save_now()
	get_tree().quit()


## Opens or closes the help picture.
func _toggle_help() -> void:
	if not _ready_to_play or panel.is_open() or panel.waiting() or robots.is_open() or _overview:
		return
	hud.show_help(not hud.help_open())
	panel.show_play_buttons(not hud.help_open())
	_update_pause()


## The player stands still while a picture or window covers the game, and
## afterwards the mouse goes back to what it was doing before.
func _update_pause() -> void:
	var pause := hud.help_open() or panel.is_open() or panel.waiting() or robots.is_open() or _overview != null or desk.is_frozen()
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


## A grown-up paused play: everything is saved and stands still.
func freeze() -> void:
	if home_open and _ready_to_play:
		_take_picture()
		save_now()
	if _ready_to_play:
		_close_robot()
		_end_overview()
		hud.show_help(false)
		_hide_panel()
		panel.show_play_buttons(true)
	_update_pause()


## step: which way to go on when a block is never in a basket (0 = do not choose it).
func _select(index: int, step := 0, quietly := false) -> void:
	index = collecting.allowed(index, step)
	if index < 0:
		return
	selected = index
	hud.select(selected)
	if not quietly and profiles.age_of(profiles.current_id) == "little":
		voice.say(Blocks.display_name(Blocks.PALETTE[selected]))


func _on_place(pos: Vector3i) -> void:
	var fits := commands.check(WorldCommands.place(pos, Blocks.PALETTE[selected])) == ""
	if not collecting.place(pos, Blocks.PALETTE[selected], fits):
		return
	_expect(pos, Blocks.PALETTE[selected])
	if visiting:
		guest.request_place(pos, Blocks.PALETTE[selected])
	else:
		commands.apply(WorldCommands.place(pos, Blocks.PALETTE[selected]))


func _on_paint(pos: Vector3i, white: bool) -> void:
	var color := Blocks.WHITE if white else Blocks.PALETTE[selected]
	if not Challenges.is_paint(color):
		return
	_expect(pos, color)
	if visiting:
		guest.request_paint(pos, color)
	else:
		commands.apply(WorldCommands.paint(pos, color))


func _on_remove(pos: Vector3i) -> void:
	collecting.remove(pos)
	if visiting:
		guest.request_remove(pos)
	else:
		commands.apply(WorldCommands.remove(pos))


func _undo() -> void:
	collecting.undo()
	if visiting:
		guest.request_undo()
	else:
		commands.undo()


func _on_block_changed(pos: Vector3i, old: int, new_id: int) -> void:
	collecting.on_block(pos, old, new_id, selected)
	if new_id == Blocks.AIR:
		_placed.erase(pos)
	else:
		_placed[pos] = true
	if home_open and new_id != Blocks.AIR:
		meta["built"] = [pos.x, pos.y, pos.z, player.yaw]
	if Blocks.is_solid(new_id) and player.occupies(pos):
		player.unstick()
	var mine: bool = _expected.get(pos, -1) == new_id
	_expected.erase(pos)
	for r in [run, shared]:
		if r:
			r.on_block(pos, new_id, mine)
			_moved = true


## Saves this PC's own island. During a visit there is nothing to save here:
## the island belongs to the other PC.
func save_now() -> Error:
	collecting.save()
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
		meta["weather"] = weather.to_list()
	return saves.save_world(world, world_name, meta)


# ---------- playing together ----------

func _make_together() -> void:
	sharing = Sharing.new(self, _game_port, _find_port)
	sharing.changed.connect(_show_found_islands)
	sharing.island_shared.connect(_on_island_shared)
	sharing.players_changed.connect(_on_players_changed)
	sharing.device_paired.connect(_on_paired)
	add_child(sharing)
	add_child(updates)
	panel = TogetherPanel.new()
	panel.profiles = profiles
	add_child(panel)
	panel.closed.connect(_close_panel)
	panel.me_pressed.connect(_show_players)
	panel.prompt.connect(voice.say)
	panel.speaker_pressed.connect(_on_speaker)
	panel.islands.island_chosen.connect(_on_island_chosen)
	panel.islands.new_pressed.connect(_on_new_island)
	panel.islands.landscape_chosen.connect(_on_landscape_chosen)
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
	panel.colours_chosen.connect(func(id, colours):
		profiles.set_colours(id, colours)
		_share_players()
		if run and id == profiles.current_id:
			_begin_marks()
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
	panel.other_child_pressed.connect(func(): panel.show_pictures("", "", profiles.taken_pictures("")))
	panel.picture_chosen.connect(_on_picture_chosen)
	panel.color_chosen.connect(_on_color_chosen)
	panel.add_photo_pressed.connect(func(id):
		_photo_for = id
		_ask_pin("photo"))
	panel.photo_file_wanted.connect(_choose_photo_file)
	panel.photo_cropped.connect(_on_photo_cropped)
	panel.photo_removed.connect(_on_photo_removed)
	panel.share_pressed.connect(_on_share)
	panel.island_pressed.connect(_on_island)
	panel.go_home_pressed.connect(func():
		_hide_panel()
		_go_home())
	panel.stop_waiting_pressed.connect(_on_stop_waiting)
	panel.emote_pressed.connect(_emote)
	panel.grown_ups_pressed.connect(panel.parents.show_menu)
	panel.update_pressed.connect(func(): _unless_friends_mind(_start_newer))
	panel.pin_entered.connect(_on_pin)
	panel.code_entered.connect(_on_code)
	panel.new_code_pressed.connect(_new_code)
	panel.address_entered.connect(_on_address)
	panel.link_pressed.connect(_show_link)
	panel.show_code_pressed.connect(func(): _ask_pin("show_code"))
	panel.trouble_pressed.connect(_show_trouble)
	panel.challenges.challenge_chosen.connect(_on_challenge_chosen)
	panel.challenges.put_away_pressed.connect(_put_challenge_away)
	panel.challenges.robot_pressed.connect(_robot_helps)
	panel.challenges.keep_answered.connect(_on_keep_answered)
	robots = RobotPanel.new(panel)
	add_child(robots)
	robots.closed.connect(_close_robot)
	robots.solved.connect(_on_robot_solved)
	robots.moved.connect(_on_robot_moved)
	desk = ParentDesk.new(self)
	add_child(desk)
	phone = PhoneLink.new(self)
	add_child(phone)
	parent_host = ParentHost.new()
	parent_host.setup(store, desk, _parent_port, _parent_find_port)
	add_child(parent_host)
	panel.parents.setup(self, _parent_find_port)
	add_child(panel.parents)
	updates.changed.connect(_on_versions)
	parent_host.parent_linked.connect(panel.parents.on_parent_linked)


# --- who is playing ---

## At every start each child picks their own picture. Somebody new types a name
## and chooses a face. If this PC is paired, players made on the other PCs
## appear here by themselves.
func _ask_who_plays() -> void:
	if profiles.players.is_empty() and store.linked_pcs().is_empty():
		_edit_player("")
	else:
		_show_players()


func _show_players() -> void:
	if not _menu_ready or hud.help_open() or panel.waiting() or robots.is_open() or _overview:
		return
	_look_at_versions()
	panel.show_players(profiles.players, profiles.current_id, profiles.can_add())
	_tell_about_twins()
	_update_pause()


func _look_at_versions() -> void:
	panel.update_ready = updates.waiting > 0 and not updates.gave_up()
	panel.grown_ups_news = panel.parents.versions.has_news()


## A newer version is ready, or there is one here to give to the other PCs.
func _on_versions() -> void:
	var before := [panel.update_ready, panel.grown_ups_news]
	_look_at_versions()
	if panel.mode() == "players" and before != [panel.update_ready, panel.grown_ups_news]:
		panel.show_players(profiles.players, profiles.current_id, profiles.can_add())
	if panel.grown_ups_news and updates.can_share() and store.seen_build != updates.build:
		store.seen_build = updates.build  # say it once
		store.save()
		panel.toast("update", Words.t("This PC has a new version. Click Grown-ups to give it to the other PCs."), 12.0)


## Saves, and lets the installer open the newer version once this one has closed.
func _start_newer() -> void:
	if updates.install():
		_save_and_quit()
	else:
		_look_at_versions()
		_ask_who_plays()


func _on_players_changed() -> void:
	if panel.mode() == "players":
		panel.show_players(profiles.players, profiles.current_id, profiles.can_add())
		_tell_about_twins()
	if host:
		host.send_players()
	_tell_my_name()


func _tell_about_twins() -> void:
	var twins := profiles.twins()
	if twins.is_empty() or _told_twins:
		return
	_told_twins = true  # once each time the game starts
	panel.toast("friends", Words.t("%s is on the list twice. See Grown-ups, Settings of the game.") % profiles.name_of(twins[0]), 12.0)


## id "" means a new player.
func _edit_player(id: String) -> void:
	panel.show_name(id, profiles.name_of(id))
	_update_pause()


func _on_name_entered(id: String, text: String) -> void:
	_new_name = text
	var same := profiles.with_name(text) if id == "" else []
	if not same.is_empty():
		panel.show_same_name(same.slice(0, 4), text)
		return
	panel.show_pictures(id, profiles.picture_of(id), profiles.taken_pictures(id))


func _on_picture_chosen(id: String, picture: String, photo := "") -> void:
	if id == "":
		_change_player(func(): profiles.add(_new_name, picture, photo), true)
	else:
		_change_player(func():
			profiles.change(id, _new_name, picture, photo)
			profiles.choose(id), true)
	_share_players()


func _on_color_chosen(id: String, color: int) -> void:
	profiles.set_color(id, color)
	_share_players()
	_tell_my_name()
	_close_panel()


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
	collecting.view.show_language()
	driving.view.show_language()
	driving.racing.view.show_language()
	rewards.view.show_language()
	panel.show_language()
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
## Then they pick their colour, if they have not done so or are changing their picture.
func _change_player(change: Callable, pick_color := false) -> void:
	driving.get_out()
	if player and player.stepped_back:
		_step_back()
	if home_open and _ready_to_play:
		_remember_my_place()
	change.call()
	_tell_my_name()
	if home_open and _ready_to_play:
		_go_to_my_place()
		profiles.set_last_island(profiles.current_id, world_name)
	if pick_color or not profiles.picked_color(profiles.current_id):
		panel.show_colors(profiles.current_id)
		_update_pause()
		return
	_close_panel()


func _on_player_removed(id: String) -> void:
	profiles.remove(id)
	_share_players()
	_tell_my_name()
	_show_players()


func _tell_my_name() -> void:
	for one in [host, guest]:
		if one:
			one.my_color = profiles.color_of(profiles.current_id)
			one.my_name = profiles.current_name()
	_on_roster_changed()


func my_pose() -> Array:
	if player == null:
		return [Vector3.ZERO, 0.0, 0.0, false]
	return [player.position, player.yaw, player.pitch, player.flying]


func _toggle_together() -> void:
	if not _ready_to_play or hud.help_open() or panel.waiting() or robots.is_open() or _overview:
		return
	if panel.is_open():
		_close_panel()
	else:
		_show_together()


func _show_together() -> void:
	_end_code()
	if host:
		_take_picture()
		host.card_changed()
	panel.show_main(host != null, guest.host_id if visiting else "", saves.picture(world_name) if home_open else null)
	_show_found_islands()
	_update_pause()


## Back to the game, or to the islands if none is open yet.
func _close_panel() -> void:
	if _linking and _ready_to_play:
		_linking = false
		_show_together()
		return
	if _linking or (panel.parents.is_open() and not _ready_to_play):
		_linking = false
		_ask_who_plays()
		return
	_hide_panel()
	if not _ready_to_play:
		_show_islands()


func _hide_panel() -> void:
	_linking = false
	_end_code()
	panel.close()
	_update_pause()


## A code on the screen ends with its page. One that a parent's PC asked for goes on.
func _end_code() -> void:
	if panel.mode() == "grown_ups" and sharing.listener():
		sharing.listener().close_pairing()


## Something about the other PCs is different: draw what the open page shows of it.
func _show_found_islands() -> void:
	panel.set_islands(sharing.islands())
	panel.set_seen(sharing.seen())
	panel.set_linking(sharing.linking_pcs().size())


## Another child shares an island: tell who is playing here, unless they see it anyway.
func _on_island_shared(id: String) -> void:
	if not _ready_to_play or visiting or panel.is_open() or panel.waiting() or not sharing.cards.has(id):
		return
	var card: Dictionary = sharing.cards[id]
	panel.toast("friends", Words.t("%s is sharing an island. Press P to visit!") % card["names"][0] if card["names"][0] != "" \
		else Words.t("There is a new island to visit. Press P!"), 8.0)
	voice.say("A friend is sharing an island!")


# --- sharing this island ---

## The button for children: no PIN, because only linked PCs can come.
func _on_share() -> void:
	if host:
		_unless_friends_mind(func():
			_close_door()
			store.hosting = false
			store.save()
			_show_together(), _show_together)
		return
	if _open_door():
		voice.say("Now your friends can visit you!")
	_show_together()


## The pixels of the picture of this island, for the other PCs.
func _card_picture() -> PackedByteArray:
	var picture := saves.picture(world_name)
	if picture == null:
		return PackedByteArray()
	var image := picture.get_image()
	image.clear_mipmaps()
	image.resize(NetProtocol.CARD_SIZE.x, NetProtocol.CARD_SIZE.y, Image.INTERPOLATE_BILINEAR)
	image.convert(Image.FORMAT_RGB8)
	return image.get_data()


func _open_door() -> bool:
	if host or visiting:
		return host != null
	sharing.dismiss_doorman()
	var h := NetHost.new()
	h.spawn_point = _spawn_point()
	h.host_pose = my_pose
	h.my_name = profiles.current_name()
	h.my_color = profiles.color_of(profiles.current_id)
	h.picture = _card_picture
	h.nature = func(): return [clock.time, herd.state() if herd else PackedFloat32Array(), weather.kind]
	h.pet_wanted.connect(_pet)
	h.challenge_wanted.connect(_share_challenge)
	h.race_wanted.connect(driving.racing.start)
	h.race_finished.connect(func(slot, seconds): driving.racing.race.finish(slot, seconds))
	h.cars = driving.cars if not driving.cars.cars.is_empty() else null
	h.profiles = profiles
	h.updates = updates
	h.players_changed.connect(_on_players_changed)
	h.last_places = meta.get("guests", {})
	if h.start(world, commands, store, _game_port, _find_port) != OK:
		h.free()
		panel.toast("close", Words.t("The game is already open in another window on this PC."))
		return false
	h.roster_changed.connect(_on_roster_changed)
	h.on_order = desk.order
	h.emote_received.connect(_on_emote)
	h.device_paired.connect(_on_paired)
	h.family_changed.connect(_show_found_islands)
	add_child(h)
	host = h
	desk.tell(host)
	if not store.hosting:
		store.hosting = true
		store.save()
	return true


func _close_door() -> void:
	if host == null:
		return
	host.stop()
	_end_shared()
	_show_robots(PackedFloat32Array())
	meta["guests"] = host.last_places
	host.queue_free()
	host = null
	_on_roster_changed()


# --- pages for grown-ups ---

func _ask_pin(purpose: String) -> void:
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
	if _after_pin == "resume":
		desk.resume()
		return
	if panel.parents.on_pin(_after_pin, pin):
		return
	_show_code()


## The code that lets a new PC join. It needs no island.
func _show_code() -> void:
	var listener := sharing.listener()
	if listener == null:
		panel.toast("close", Words.t("The game is already open in another window on this PC."))
		panel.parents.show_menu()
		return
	listener.open_pairing()
	panel.show_code_page(NetProtocol.my_addresses())
	_update_pause()


func _new_code() -> void:
	if sharing.listener():
		sharing.listener().open_pairing()


## One more PC is in. The next one gets a new code, without another PIN.
func _on_paired() -> void:
	panel.toast("yes", Words.t("Linked! Both PCs can now visit each other. A new code is ready for the next PC."), 8.0)
	if panel.mode() == "grown_ups":
		_new_code.call_deferred()


func _on_address(address: String) -> void:
	if not NetProtocol.is_home_address(address):
		panel.toast("close", Words.t("That is not a home network address. It looks like 192.168.1.20."))
		return
	if not store.extra_addresses.has(address):
		store.extra_addresses.append(address)
		store.save()
	sharing.finder.hurry()
	if panel.mode() == "choose_pc":
		panel.parents.show_choose()
	else:
		panel.toast("wifi", Words.t("Looking there too. Go back and try again."))


# --- linking a new PC ---

## On the new PC: a grown-up types the code that one of the other PCs shows. From then
## on it knows all of them, and their players appear here.
func _show_link() -> void:
	_linking = true
	panel.show_link()
	_show_found_islands()
	_update_pause()


func _on_code(code: String) -> void:
	_code = code
	_code_pcs = sharing.linking_pcs()
	if _code_pcs.is_empty():
		var old: bool = sharing.finder.found.values().any(func(f): return f["version"] != NetProtocol.VERSION)
		_say_why("version" if old else "no_code")
		_show_link()
		return
	_try_code()


func _try_code() -> void:
	var f: Dictionary = _code_pcs.pop_front()
	_link = NetGuest.new()
	_link.list_only = true
	_link.profiles = profiles
	_link.ended.connect(_on_link_ended.bind(f["id"]))
	add_child(_link)
	panel.show_waiting(true)
	_link.join(store, f["id"], f["address"], f["port"], _code)


func _on_link_ended(reason: String, id: String) -> void:
	_link.queue_free()
	_link = null
	# Once the code was right the PCs are linked, even if the Wi-Fi drops right after.
	if reason == "done" or (reason != "wrong_code" and store.family.has(id)):
		panel.show_waiting(false)
		panel.toast("yes", Words.t("Linked! From now on all your PCs know each other. No more codes."), 8.0)
		_on_players_changed()
		_linking = false
		if _ready_to_play:
			_show_together()
		else:
			_show_players()
	elif reason == "wrong_code" and not _code_pcs.is_empty():
		_try_code()  # two PCs show a code at the same time
	else:
		panel.show_waiting(false)
		_say_why(reason)
		_show_link()


## Why do the others not see this PC, or this PC not the others?
func _show_trouble() -> void:
	panel.show_trouble(NetProtocol.my_addresses())
	_show_found_islands()
	_update_pause()


# --- visiting another island ---

func _on_island(id: String) -> void:
	var f: Dictionary = sharing.finder.found.get(id, {})
	if f.is_empty():
		return
	if f["version"] != NetProtocol.VERSION:
		_say_why("version")
	elif store.is_linked(id):
		visit(id, f["address"], f["port"])
	else:
		_show_link()


func visit(id: String, address: String, port: int, code := "") -> void:
	if guest:
		return
	_hide_panel()
	guest = NetGuest.new()
	guest.my_pose = my_pose
	guest.my_color = profiles.color_of(profiles.current_id)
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
	guest.robots_received.connect(_show_robots)
	guest.cars_received.connect(driving.on_cars)
	guest.race_received.connect(driving.racing.on_race)
	guest.places_received.connect(driving.racing.on_places)
	guest.challenge_received.connect(_on_shared_challenge)
	guest.challenge_done.connect(func(id): if shared and shared.challenge["id"] == id: _shared_done())
	guest.stop_received.connect(desk.on_host_stop)
	guest.petted.connect(func(animal): animals.show_heart(animal))
	add_child(guest)
	panel.show_waiting(true)
	_update_pause()
	guest.join(store, id, address, port, code)


func _on_entered(start: Vector3, yaw: float) -> void:
	if home_open and _ready_to_play:
		_take_picture()
		save_now()
	_end_challenges()
	driving.get_out()
	_close_door()
	home_open = false
	herd = null
	weather = Weather.new()  # the other PC will say what it is like there
	visiting = true
	_set_playing(false)
	_go_home_reason = ""
	panel.show_waiting(false)
	_update_pause()
	hud.set_loading(Words.t("Visiting your friend's island..."), 0.4)
	await _show_island(guest.world, guest.host_id)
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


func _on_nature(time: float, state: PackedFloat32Array, weather_there: int) -> void:
	if visiting and _ready_to_play:
		clock.time = time
		weather.show(weather_there)
		animals.show_state(state)


func _on_connection_lost() -> void:
	_close_robot()
	_end_overview()
	panel.close()
	hud.show_help(false)
	panel.show_play_buttons(true)
	panel.show_waiting(true)
	_update_pause()


func _on_rejoined(chunks: Array[Vector2i]) -> void:
	driving.get_out()  # the other PC gave the car back
	view.refresh(chunks)
	weather_view.refresh(chunks)
	for r in [run, shared]:
		if r:
			r.check()
	_challenge_moved()
	player.unstick()
	panel.show_waiting(false)
	_update_pause()


func _on_stop_waiting() -> void:
	if _link:
		_link.leave()
		_code_pcs.clear()
		_on_link_ended("", _link.host_id)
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
			store.forget_pc(guest.host_id)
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
		"not_shared": panel.toast("home", Words.t("That island is not shared any more."))
		"wrong_code": panel.toast("lock", Words.t("That code was not right."))
		"no_code": panel.toast("lock", Words.t("No PC shows a code right now. First open that page on the other PC."))
		"not_paired": panel.toast("lock", Words.t("These two PCs are not linked. Link this PC once more."))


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


## Seat number -> place in NetProtocol.COLORS.
func player_colors() -> Dictionary:
	if host:
		return host.colors()
	return guest.colors if guest and visiting else {0: profiles.color_of(profiles.current_id)}


func color_of(slot: int) -> Color:
	return NetProtocol.COLORS[player_colors().get(slot, slot)]


func _on_roster_changed() -> void:
	var who := roster()
	var called := player_names()
	var me: int = guest.my_slot if guest and visiting else 0
	for slot in avatars.keys():
		if not who.has(slot) or slot == me or avatars[slot].color != color_of(slot):
			avatars[slot].queue_free()
			avatars.erase(slot)
	for slot in who:
		if slot == me:
			continue
		if not avatars.has(slot):
			var a := Avatar.new()
			a.setup(color_of(slot))
			a.set_tint(_tint)
			a.process_priority = 1  # after the car it may sit in
			a.visible = false  # until its first position arrives
			add_child(a)
			avatars[slot] = a
		avatars[slot].set_away(not who[slot])
		avatars[slot].set_player_name(called.get(slot, ""))
	var worn := {}
	for slot in who:
		worn[slot] = color_of(slot)
	panel.set_players(who, me, called, worn)

	_share_parts()


func _update_friends() -> void:
	for slot in avatars:
		var pose: Array = []
		if host and host.guests.has(slot):
			var g: Dictionary = host.guests[slot]
			pose = [g["position"], g["yaw"], g["pitch"]]
		elif guest and guest.poses.has(slot):
			pose = guest.poses[slot]
		avatars[slot].sit_in(driving.view_of(slot))
		if not pose.is_empty():
			avatars[slot].set_pose(pose[0], pose[1], pose[2])
			avatars[slot].visible = true
	if host:
		hud.net_text = "island open, %d visiting" % host.online_count()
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


# ---------- challenges ----------

func _expect(pos: Vector3i, block: int) -> void:
	if _expected.size() > 200:
		_expected.clear()  # requests that the host never granted
	_expected[pos] = block


## The page with the points and cups of who is playing.
func _show_points() -> void:
	if not _ready_to_play or hud.help_open() or panel.waiting() or panel.is_open() or robots.is_open() or _overview:
		return
	PointsView.show_page(panel, profiles.current_id)
	_update_pause()


func _show_challenges() -> void:
	if not _ready_to_play or hud.help_open() or panel.waiting() or robots.is_open() or _overview:
		return
	if panel.is_open() and panel.mode() != "keep":
		return
	var open := shared if shared else run
	panel.challenges.show_all(profiles.age_of(profiles.current_id), profiles.stars_of(profiles.current_id),
		open.challenge["id"] if open else "", _others_here(), "", not _animal_list().is_empty(), profiles.points_of(profiles.current_id),
		profiles.scale_of(profiles.current_id))
	_update_pause()


func _others_here() -> bool:
	return roster().values().count(true) > 1


func _on_challenge_chosen(id: String) -> void:
	var c := Challenges.get_one(id)
	var open := shared if shared else run
	if open and open.challenge["id"] == id:
		_hide_panel()
		_grab_mouse()
		voice.say(c["say"]["en"])
		return
	if Challenges.is_together(c):
		if not _others_here():
			voice.say("This one needs two players.")
			panel.toast("friends", Words.t("This one needs two players."))
			return
		var place := ChallengeRun.new(c, world)
		place.choose_place(player.position, [])
		_hide_panel()
		_grab_mouse()
		if visiting:
			guest.request_challenge(id, place.anchor)
		else:
			_share_challenge(id, place.anchor)
		return
	_stop_challenge()
	_hide_panel()
	driving.get_out()
	if c["goal"]["type"] == "robot":
		_open_puzzle(c)
		return
	run = ChallengeRun.new(c, world)
	run.choose_place(player.position, _animal_list())
	if c["goal"]["type"] == "paint":
		_canvas(true)
	if run.box().has_volume():
		_stand_in_front(run)
	_begin_marks()
	_grab_mouse()
	voice.say(c["say"]["en"])


## Puts the player where the whole model or picture is in view.
func _stand_in_front(r: ChallengeRun) -> void:
	var view_point := r.view_point()
	player.position = view_point[0]
	player.velocity = Vector3.ZERO
	player.flying = false
	player.yaw = view_point[1]
	player.pitch = view_point[2]
	player._apply_look()
	player.unstick()
	if r.goal["type"] == "paint" and not Challenges.is_paint(Blocks.PALETTE[selected]):
		selected = Blocks.GROUPS[1]
		hud.select(selected)


func _canvas(up: bool) -> void:
	var size := Challenges.canvas_size(run.goal)
	if visiting:
		guest.request_canvas(run.anchor, size, up)
	elif up:
		commands.put_canvas(run.anchor, size)
	else:
		commands.take_canvas(run.anchor, size)


func _begin_marks() -> void:
	if marks:
		marks.queue_free()
		marks = null
	if run:
		run.free = run.goal.get("own_colours", false) or not profiles.copies_colours(profiles.current_id)
		run.check()
		marks = ChallengeMarks.new(run)
		add_child(marks)
	_challenge_moved()


## The challenge goes away without a star. What was built stays; only a wall
## that nobody painted on is taken away again.
func _stop_challenge() -> void:
	if run and run.goal["type"] == "paint" and not run.canvas_touched():
		_canvas(false)
	run = null
	_begin_marks()


func _put_challenge_away() -> void:
	if shared:
		if visiting:
			guest.request_challenge("", Vector3i.ZERO)
		else:
			_share_challenge("", Vector3i.ZERO)
	elif run and run.goal["type"] == "paint" and run.canvas_touched():
		panel.challenges.show_keep()
		return
	else:
		_stop_challenge()
	_show_challenges_again()


func _show_challenges_again() -> void:
	panel.close()
	_show_challenges()


func _on_keep_answered(keep: bool) -> void:
	if run == null:
		_close_panel()
		return
	if not keep:
		_canvas(false)
	elif run.is_free_canvas():
		_hide_panel()
		_grab_mouse()
		_won()
		return
	run = null
	_begin_marks()
	_show_challenges_again()


## Goes on with the challenge this player had open on this island.
func _resume_challenge() -> void:
	run = null
	var all = meta.get("challenges")
	if all is Dictionary and all.has(profiles.current_id):
		run = ChallengeRun.from_dict(all[profiles.current_id], world)
	_begin_marks()


func _end_challenges() -> void:
	_close_robot()
	_end_overview()
	run = null
	_begin_marks()
	_end_shared()
	_show_robots(PackedFloat32Array())
	_expected.clear()


func _animal_list() -> Array:
	return animals.views.map(func(v): return [v.kind, v.position]) if animals else []


## Where everybody stands.
func _people() -> Array:
	var out := [player.position]
	if host:
		for slot in host.guests:
			if host.guests[slot]["online"]:
				out.append(host.guests[slot]["position"])
	elif visiting and guest:
		for slot in guest.poses:
			if slot != guest.my_slot and guest.roster.get(slot, false):
				out.append(guest.poses[slot][0])
	return out


func _find_fill(eye: Vector3, direction: Vector3) -> Dictionary:
	for r in [shared, run]:
		if r:
			var found: Dictionary = r.aim(eye, direction)
			if not found.is_empty():
				return found
	return {}


func _update_challenges(delta: float) -> void:
	if _overview:
		_turn_overview(delta)
	if _moved:
		_challenge_moved()
	_look_timer -= delta
	if _look_timer > 0.0:
		return
	_look_timer = 0.2
	if host:
		_show_robots(host.robots_state())
	if run == null and shared == null:
		return
	var there := _animal_list()
	var people := _people()
	for pair in [[run, marks], [shared, shared_marks]]:
		if pair[0]:
			var before: int = pair[0].progress
			pair[0].look(there, people)
			pair[1].follow(there, people, player.position)
			if pair[0].progress != before:
				_moved = true


## Something may have changed: draw it again, and see whether a challenge is done.
func _challenge_moved() -> void:
	_moved = false
	for m in [marks, shared_marks]:
		if m:
			m.refresh()
	hud.show_challenge(shared if shared else run, profiles.age_of(profiles.current_id) == "big")
	if run and run.done():
		_won()
	if shared and shared.done() and not visiting:
		if host:
			host.finish_challenge()
		_shared_done()


## A star for this player. The marks stay a little, to look at.
func _won() -> void:
	_celebrate(run.challenge, marks)
	marks = null
	run = null
	hud.show_challenge(shared, false)


func _celebrate(c: Dictionary, last_marks: ChallengeMarks) -> void:
	var points := rewards.challenge_done(c["id"])
	Hud.celebrate(robots if robots.is_open() else hud, Hud.STAR, ChallengePicture.new(c), points)
	voice.say("You did it!")
	if last_marks:
		last_marks.celebrate()
		get_tree().create_timer(8.0).timeout.connect(func():
			if is_instance_valid(last_marks):
				last_marks.queue_free())


# --- together ---

## On the PC that owns the island: starts it for everybody. id "" stops it.
func _share_challenge(id: String, anchor: Vector3i) -> void:
	if host == null or (id != "" and (not Challenges.is_together(Challenges.get_one(id)) or not world.in_bounds(anchor))):
		return
	host.share_challenge(id, anchor)
	_on_shared_challenge(id, anchor)


func _on_shared_challenge(id: String, anchor: Vector3i) -> void:
	_end_shared()
	var c := Challenges.get_one(id)
	if c.is_empty() or not Challenges.is_together(c):
		_challenge_moved()
		return
	shared = ChallengeRun.new(c, world)
	shared.anchor = anchor
	shared_marks = ChallengeMarks.new(shared)
	_share_parts()
	add_child(shared_marks)
	_challenge_moved()
	voice.say(c["say"]["en"])


## Who builds and who paints: everybody on the island in the order of their seats.
func _share_parts() -> void:
	if shared == null:
		return
	var here := roster().keys().filter(func(slot): return roster()[slot])
	here.sort()
	shared.players = here.size()
	shared.rank = maxi(0, here.find(guest.my_slot if visiting and guest else 0))
	shared.check()
	_moved = true


func _shared_done() -> void:
	_celebrate(shared.challenge, shared_marks)
	shared = null
	shared_marks = null
	hud.show_challenge(run, profiles.age_of(profiles.current_id) == "big")


func _end_shared() -> void:
	shared = null
	if shared_marks:
		shared_marks.queue_free()
		shared_marks = null


# --- seeing all of it ---

func _toggle_overview() -> void:
	if _overview:
		_end_overview()
		_update_pause()
		return
	var r := shared if shared else run
	if not _ready_to_play or _overview or robots.is_open() or driving.is_on() or panel.is_open() or panel.waiting() or hud.help_open():
		return
	_overview = Camera3D.new()
	_overview.far = 180.0
	add_child(_overview)
	var of_challenge := r != null and r.box().has_volume()
	var box := r.box() if of_challenge else BuiltThings.around(world, player.position, _placed)
	_overview.set_meta("box", box)
	_overview.set_meta("turns", not of_challenge or r.goal["type"] == "build")
	_overview_turn = 0.0
	if _overview.get_meta("turns"):
		_find_clear_view(box)
	_turn_overview(0.0)
	_overview.make_current()
	_update_pause()


## The camera goes behind the child, or back into their eyes.
func _step_back() -> void:
	if _overview or not _ready_to_play or driving.is_on() or robots.is_open():
		return
	player.stepped_back = not player.stepped_back
	hud.show_stepped_back(player.stepped_back)


## The figure of this player, which only shows from further back.
func _update_figure() -> void:
	var wanted := (player.sees_self() or _overview != null) and not driving.is_on() and not robots.is_open()
	var colour := color_of(guest.my_slot if visiting and guest else 0)
	if _figure and _figure.color != colour:
		_figure.queue_free()
		_figure = null
	if wanted and _figure == null:
		_figure = Avatar.new()
		_figure.setup(colour)
		_figure.hide_marker()
		_figure.set_tint(_tint)
		_figure.glide = 60.0  # it is here, not on another PC
		add_child(_figure)
	if _figure:
		_figure.visible = wanted
		_figure.set_pose(player.position, player.yaw, player.pitch)


## A model slowly turns around, so a child sees the back too. A painting stays still.
func _turn_overview(delta: float) -> void:
	var box: AABB = _overview.get_meta("box")
	if _overview.get_meta("turns"):
		_overview_turn += delta * 0.35
	var middle := box.get_center()
	var eye := _overview_eye(box, _overview_turn, _overview.get_meta("up", 0.1))
	if world.in_bounds_xyz(floori(eye.x), 0, floori(eye.z)):
		var ground := world.surface_y(floori(eye.x), floori(eye.z)) + 2.0
		eye.y = maxf(eye.y, minf(ground, middle.y + box.size.length()))
	_overview.look_at_from_position(eye, middle)


## `up`: how steep it looks down.
func _overview_eye(box: AABB, turn: float, up: float) -> Vector3:
	var away := box.size.length() * 0.75 + 4.0
	return box.get_center() + (Vector3(0, up, 1).normalized() * away * 1.15).rotated(Vector3.UP, turn)


## Trees and hills may stand in front of a model. Looks down only as steep as
## needed to see it from nearly all sides, and starts on the clearest side.
func _find_clear_view(box: AABB) -> void:
	const SIDES := 12
	var small := box.grow(-0.4)
	for up in [0.55, 0.9, 1.4, 2.2]:
		var hidden := 0
		var best := 1000
		for i in SIDES:
			var turn := 0.6 + TAU * i / SIDES
			var eye := _overview_eye(box, turn, up)
			var here := 0
			for corner in 8:
				here += int(_something_between(eye, small.get_endpoint(corner), box))
			hidden += here
			if here < best:
				best = here
				_overview_turn = turn
		_overview.set_meta("up", up)
		if hidden <= SIDES:
			return


## A solid block between two points, not counting what is in the box.
func _something_between(from: Vector3, to: Vector3, box: AABB) -> bool:
	var steps := ceili(from.distance_to(to) * 2.0)
	for i in steps:
		var at := from.lerp(to, float(i) / steps)
		if Blocks.is_solid(world.get_block(Vector3i(at.floor()))) and not box.has_point(at):
			return true
	return false


func _end_overview() -> void:
	if _overview:
		_overview.queue_free()
		_overview = null
		player.camera.make_current()


# --- the robot ---

## A puzzle floats a little above the land, where no hill or tree is in the way.
func _open_puzzle(c: Dictionary) -> void:
	var at := Vector3i(player.position.floor())
	var top := at.y
	for x in range(-12, 13, 3):
		for z in range(-12, 13, 3):
			top = maxi(top, world.surface_y(at.x + x, at.z + z))
	_open_robot(func(): robots.open_puzzle(c, Vector3(at.x, top + 4, at.z)))


## The robot builds on the island, with the block the player has chosen.
func _robot_helps() -> void:
	driving.get_out()
	_hide_panel()
	var at := Vector3i(player.position.floor())
	var side := posmod(-roundi(player.yaw / (PI / 2.0)), 4)
	var ground := RobotIsland.new(world, at, _robot_places)
	var start := at
	for far in [3, 2, 1]:  # in front of the player, unless there is a wall
		var p: Vector3i = at + Robot.STEPS[side] * far
		var y := ground.floor_at(p.x, p.z, at.y + 2)
		if y != Robot.WALL:
			start = Vector3i(p.x, y, p.z)
			break
	_open_robot(func(): robots.open_free(ground, start, side, profiles.age_of(profiles.current_id), atlas.icon(_robot_block())))


func _open_robot(open: Callable) -> void:
	hud.visible = false
	panel.show_play_buttons(false)
	open.call()
	_update_pause()


func _close_robot() -> void:
	if not robots.is_open():
		return
	robots.close()
	if visiting and guest:
		guest.hide_robot()
	elif host:
		host.robots.erase(0)
	player.camera.make_current()
	hud.visible = true
	panel.show_play_buttons(_ready_to_play)
	_update_pause()


func _robot_block() -> int:
	return Blocks.PALETTE[selected] if Blocks.is_solid(Blocks.PALETTE[selected]) else Blocks.PLANKS


## The robot puts blocks down like its player would.
func _robot_places(pos: Vector3i) -> bool:
	var command := WorldCommands.place(pos, _robot_block())
	if commands.check(command) != "":
		return false
	_expect(pos, _robot_block())
	if visiting:
		guest.request_place(pos, _robot_block())
	else:
		commands.apply(command)
	return true


func _on_robot_solved(id: String) -> void:
	_celebrate(Challenges.get_one(id), null)
	get_tree().create_timer(3.4).timeout.connect(func():
		if robots.is_open() and robots.finished():
			_close_robot()
			_grab_mouse())


func _on_robot_moved(at: Vector3, yaw: float) -> void:
	if visiting and guest:
		guest.send_robot(at, yaw)
	elif host:
		host.show_robot(0, at, yaw)


## Draws the robots that help the others.
func _show_robots(state: PackedFloat32Array) -> void:
	var me: int = guest.my_slot if visiting and guest else 0
	var here := {}
	for i in range(0, state.size() - 4, 5):
		var slot := int(state[i])
		if slot == me:
			continue
		here[slot] = true
		if not robot_views.has(slot):
			robot_views[slot] = RobotView.new()
			add_child(robot_views[slot])
		robot_views[slot].set_pose(Vector3(state[i + 1], state[i + 2], state[i + 3]), state[i + 4])
	for slot in robot_views.keys():
		if not here.has(slot):
			robot_views[slot].queue_free()
			robot_views.erase(slot)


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
