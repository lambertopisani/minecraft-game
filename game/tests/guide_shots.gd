extends SceneTree
## Takes the pictures for the labelled guides, in every language, with made-up
## players. tools/screen_guide/render.js then adds the numbers and explanations.
##
##   godot --path game --windowed --resolution 1280x720 -s res://tests/guide_shots.gd -- --data=<empty folder> --name=Anna --shots=<folder>

const FRIEND := "ab12cd34ab12cd34ab12cd34ab12cd34"

var main: Node


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_go()


func _shoot(name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s-%s.png" % [main._arg_value("--shots="), name, Words.language])


func _go() -> void:
	while not main._ready_to_play:
		await process_frame
	await _make_scene()
	main.profiles.add("Leo", "face2")
	main.profiles.choose(main.profiles.players[0]["id"])
	main.profiles.set_color(main.profiles.players[1]["id"], 2)
	main.profiles.set_color(main.profiles.players[0]["id"], 1)
	for language in Words.NAMES:
		Words.language = language
		main.hud.show_language()
		await _pages()
	await main._open_island("race", Landscapes.RACE_TRACK)
	_show_others(false)
	main.animals.visible = true
	main.clock.time = DayClock.MORNING
	main.weather.left = 10000.0
	main.hud.show_click_card(false)
	for language in Words.NAMES:
		Words.language = language
		main.hud.show_language()
		await _race()
	quit()


## Anna looks at a car, and then drives it behind Leo's.
func _race() -> void:
	var d: Driving = main.driving
	var me: Player = main.player
	d.show_island(main.world, true)
	me.position = main._spawn_point()
	me.yaw = -0.98
	me.pitch = -0.2
	me._apply_look()
	for i in 20:
		await process_frame
	await _shoot("car")
	d.ask(0)
	for i in 3:
		await process_frame
	var m := RaceTrack.middle(main.world)
	d.car.pos = Vector3(m.x - 14, RaceTrack.HEIGHT + 1, m.y + RaceTrack.ROAD_Z)
	d.car.yaw = -PI / 2.0
	d.car.laps = 2
	d._camera_yaw = d.car.yaw
	d.cars.move(0, d.car.pos, d.car.yaw, 0.0, 2)
	d._views[0].set_pose(d.car.pos, d.car.yaw, 0.0)
	main.set_process(false)  # or Leo, who is not really here, would lose his car
	d.cars.cars[2].merge({"driver": 2, "pos": d.car.pos + Vector3(9, 0, -2), "yaw": d.car.yaw, "laps": 1}, true)
	var leo := Avatar.new()
	leo.setup(NetProtocol.COLORS[2])
	leo.set_player_name("Leo")
	main.add_child(leo)
	for i in 10:
		d.tick(0.0)
		d.cars.cars[2]["driver"] = 2
		await process_frame
	d._views[2].set_pose(d.cars.cars[2]["pos"], d.car.yaw, 0.0)
	leo.sit_in(d._views[2])
	d.view.show_cars([[Blocks.DEFS[Blocks.RED]["top"][1], Vector2(-14, RaceTrack.ROAD_Z), 2, true],
		[Blocks.DEFS[Blocks.BLUE]["top"][1], Vector2(-5, RaceTrack.ROAD_Z), 1, false]])
	await _shoot("driving")
	d.view.goal = d.racing.laps
	d.view.show_cars([[Blocks.DEFS[Blocks.RED]["top"][1], Vector2(-14, RaceTrack.ROAD_Z), 0, true],
		[Blocks.DEFS[Blocks.BLUE]["top"][1], Vector2(-5, RaceTrack.ROAD_Z), 0, false]])
	d.racing.view.show_start(false)
	d.racing.view.show_lights(true, 3)
	await _shoot("race")
	d.racing.view.show_lights(false)
	d.racing.view.show_start(true)
	d.view.goal = 0
	d.racing.view.show_end(Race.WITH_WINNER, [["Leo", NetProtocol.COLORS[2], 118.4], ["Anna", NetProtocol.COLORS[0], 121.9],
		["Papa", NetProtocol.COLORS[1], 134.2]])
	for i in 60:
		await process_frame
	await _shoot("podium")
	d.racing.view.hide_end()
	leo.queue_free()
	main.set_process(true)


## A brick gate, two friends, a sheep, a chicken and a flat lawn, in the morning.
func _make_scene() -> void:
	var w: VoxelWorld = main.world
	var g := w.surface_y(128, 128)
	for x in range(119, 138):
		for z in range(114, 132):
			for y in range(1, 63):
				w.set_block_raw(x, y, z, Blocks.AIR if y > g else (Blocks.GRASS if y == g else Blocks.DIRT))
	for y in range(1, 7):
		for x in range(122, 127):
			if y > 3 or x < 123 or x > 125:
				w.set_block_raw(x, g + y, 119, Blocks.BRICK)
	await main.view.build_all()
	var me: Player = main.player
	me.position = Vector3(128.5, g + 1, 128.5)
	me.yaw = 0.0
	me.pitch = -0.05
	me._apply_look()
	var herd: AnimalHerd = main.herd
	herd.animals.clear()
	herd.add(Animals.SHEEP, me.position + Vector3(4.6, 0, -6.5), PI - 0.5)
	herd.add(Animals.CHICKEN, me.position + Vector3(0.7, 0, -5.2), PI - 0.4)
	for a in herd.animals:
		a["wait"] = 10000.0  # stand still for the picture
	main.clock.time = DayClock.MORNING
	main.weather.left = 10000.0  # no rain on the pictures
	main.collecting.field._spots = []
	for spot in [[Vector2i(127, 124), 0], [Vector2i(130, 123), 6], [Vector2i(124, 125), 2], [Vector2i(129, 125), 9],
			[Vector2i(125, 122), 8], [Vector2i(133, 121), 4], [Vector2i(121, 122), 5]]:
		main.collecting.field._spots.append(spot)
	main.meta["built"] = [124, g + 3, 120, 0.0]
	main._select(0)
	main._take_picture()
	for f in [["Anna", 1, Vector3(-1.4, 0, -5), 0.25], ["Leo", 2, Vector3(2.4, 0, -6), -0.25]]:
		var a := Avatar.new()
		a.setup(NetProtocol.COLORS[f[1]])
		main.add_child(a)
		a.set_player_name(f[0])
		for i in 60:
			a.set_pose(me.position + f[2], PI + f[3], 0.0)
			await process_frame


func _pages() -> void:
	var panel: TogetherPanel = main.panel
	var picture: Texture2D = main.saves.picture(main.world_name)
	var friend := {"id": FRIEND, "players": 2, "paired": true, "full": false, "same_version": true,
		"names": ["Leo", "Zoe"], "colors": PackedInt32Array([2, 4]), "picture": IslandPages.LANDSCAPES[Landscapes.BEACH]}
	var other := friend.merged({"id": "cd" + FRIEND.substr(2), "players": 1, "names": ["Papa"], "colors": PackedInt32Array([0]),
		"picture": IslandPages.LANDSCAPES[Landscapes.RACE_TRACK]}, true)
	main.sharing.set_process(false)
	main.sharing.finder.stop()
	panel.close()
	main.hud.hide_loading()
	main.hud.show_click_card(false)
	panel.show_language()
	panel.set_players({0: true, 1: true, 2: true}, 0, {0: "Papa", 1: "Anna", 2: "Leo"},
		{0: NetProtocol.COLORS[0], 1: NetProtocol.COLORS[1], 2: NetProtocol.COLORS[2]})
	await _shoot("game")
	main.player.pitch = -0.12
	main.player.stepped_back = true
	main.hud.show_stepped_back(true)
	for i in 60:
		main.player._place_camera(0.1)
	main._update_figure()
	await _shoot("further")
	main.player.stepped_back = false
	main.hud.show_stepped_back(false)
	for i in 60:
		main.player._place_camera(0.1)
	main.player.pitch = -0.05
	main.player._apply_look()
	panel.set_players({0: true}, 0, {0: "Anna"}, {0: NetProtocol.COLORS[1]})
	panel.show_name("", "")
	await _shoot("start")
	panel.show_players(main.profiles.players, main.profiles.current_id, true)
	await _shoot("players")
	var leo: Dictionary = main.profiles.players[1]
	panel.show_name(leo["id"], leo["name"])
	await _shoot("edit")
	panel.show_colors(leo["id"])
	await _shoot("colors")
	var islands: Array = main._my_islands()
	var second: Dictionary = islands[0].duplicate()
	second["name"] = "second"
	second["maker"] = main.profiles.players[1]["id"]
	panel.islands.show_picker(islands + [second], main.world_name, true, false)
	panel.set_islands([friend])
	await _shoot("islands")
	panel.islands.show_landscapes()
	await _shoot("landscapes")
	panel.show_main(true, "", picture)
	panel.set_islands([friend, other])
	panel.set_seen("seen")
	await _shoot("friends")
	panel.show_link()
	panel.set_linking(1)
	await _shoot("link")
	panel.show_trouble(PackedStringArray(["192.168.1.20"]))
	panel.set_seen("blocked")
	await _shoot("trouble")
	panel.show_code_page(PackedStringArray(["192.168.1.20"]))
	panel.set_code("123456", 90)
	await _shoot("code")
	panel.show_settings(main.profiles.players[1]["id"], true)
	await _shoot("settings")
	await _parents()
	panel.close()
	await _challenges()


## The pages for managing PCs, with a made-up PC of a child.
func _parents() -> void:
	var pages: ParentPages = main.panel.parents
	var anna: String = main.profiles.players[0]["id"]
	var leo: String = main.profiles.players[1]["id"]
	main.desk.clock = func(): return 1798822200.0  # a Friday, 16:50
	main.desk.zone = func(): return 0
	for one in [[anna, 45, 25], [leo, 30, 10]]:
		var time := PlayTime.new()
		time.played("aaaaaaaa", one[2] * 60, PlayTime.today())
		time.set_limit(one[1], PlayTime.today())
		main.profiles._times[one[0]] = time
	var school := [[960, 1080]]
	var weekend := [[540, 630], [960, 1110]]
	main.profiles.hours_of(anna).set_week([school, school, school, school, school, weekend, weekend])
	pages.show_menu()
	await _shoot("adults")
	main.phone.set_process(false)
	main.profiles.settings.phone = ["192.168.1.20:24685", "ab".repeat(32), 1]
	main.phone.state = "ok"
	main.phone.answered_at = 1798822200 - PlayHours.ahead()
	pages.phone.show_page()
	await _shoot("phone")
	main.profiles.settings.phone = ["", "", 0]
	pages.phone.show_page()
	await _shoot("phone-link")
	pages.all.show_settings()
	await _shoot("game-settings")
	pages.all.show_play_time()
	await _shoot("play-time")
	pages.all.hours.show_week(anna)
	await _shoot("hours")
	pages.all.hours._change([960, 1080])
	await _shoot("hours-time")
	main.store.family.members[FRIEND] = {"certificate": "", "added": 1}
	main.store.notes[FRIEND] = {"name": "Leo"}
	main.sharing.finder.found[FRIEND] = {"version": NetProtocol.VERSION, "sharing": false, "rev": 0, "address": "192.168.1.20", "port": 1}
	pages.all.open_all()
	await _shoot("all-pcs")
	main.updates._own = main.updates.build
	main.updates.others[FRIEND] = {"build": main.updates.build, "waiting": 0, "seen": Time.get_ticks_msec()}
	main.updates.build += 1  # a newer one than Leo's
	main.updates._own += 1
	pages.versions.show_page()
	await _shoot("versions")
	main.updates.build -= 1
	main.updates._own = 0
	main.updates.others.clear()
	main.store.family.members.erase(FRIEND)
	main.store.notes.erase(FRIEND)
	main.sharing.finder.found.erase(FRIEND)
	pages._open_code()
	main.parent_host.code = "123456"
	await _shoot("parent-code")
	main.panel.close()
	main.store.managed = {FRIEND: {"address": "192.168.1.20", "port": 1}}
	pages.finder.found = {FRIEND: {"version": NetProtocol.VERSION}, "cd" + FRIEND.substr(2): {"version": NetProtocol.VERSION}}
	pages.show_choose()
	pages.finder.stop()
	await _shoot("choose-pc")
	main.store.managed = {}
	pages._id = FRIEND
	pages._state = {"code": "", "code_left": 0, "stopping": "", "left": 0, "frozen": false, "pcs": [
		{"id": "cd" + FRIEND.substr(2), "name": "Leo", "parent": false}, {"id": main.store.device_id, "name": "", "parent": true}]}
	var cards := []
	for i in 6:
		var one: String = main.saves.list_islands()[0]["name"]
		cards.append({"name": str(i), "folder": str(i), "maker": "Leo" if i % 2 else "Anna", "open": i == 0, "days": 29 - i,
			"picture": main.saves.small_picture(main.saves.world_dir(one))})
	pages._islands = {"here": cards, "bin": cards.slice(1, 3)}
	for t in ParentPages.TABS.filter(func(one): return one != "points"):  # see _challenges
		pages.tab = t
		pages._state["code"] = "123456" if t == "pcs" else ""
		pages._state["code_left"] = 90
		pages._show_manage()
		await _shoot("manage-" + t)
	pages._id = ""
	main.panel.close()
	main.desk.stop_seconds = 120.0
	main.desk.stopping = "pause"
	main.desk._left = 83.0
	await _shoot("clock")
	main.desk.frozen = true
	await _shoot("paused")
	main.desk.frozen = false
	main.desk.stopping = ""
	main.desk.clock = func(): return 1798822200.0 + 70 * 60  # 18:00
	for i in 3:
		await process_frame
	main.profiles.hours_of(main.profiles.players[0]["id"]).decide(0, 0)
	main.desk._rules_when = main.desk._rules()
	await _shoot("hours-up")
	main.panel.parents.all.show_more()
	await _shoot("more")
	main.panel.close()
	for p in main.profiles.players:
		main.profiles._times.erase(p["id"])
		main.profiles._hours.erase(p["id"])
	main.desk.clock = PlayHours.now
	main.desk.zone = PlayHours.ahead
	for i in 3:
		await process_frame


## The page with the challenges, a painting, a model and a robot puzzle. Clears
## up afterwards, because the next language starts with the same picture.
func _challenges() -> void:
	var me: Player = main.player
	var before := [me.position, me.yaw, me.pitch]
	_show_others(false)
	main.panel.challenges.show_all("little", ["paint_heart", "paint_fish"], "", true, "", true, 30)
	await _shoot("challenges")
	var anna: Dictionary = main.profiles.player(main.profiles.current_id)
	for p in main.profiles.players:
		p["earned"] = {"paint_heart": 10, "paint_fish": 20, "build_castle": 30}
		p["more"] = {main.profiles.pc: 125 if p == anna else 40}
	PointsView.show_page(main.panel, anna["id"])
	await _shoot("points")
	main.panel.parents._manage_here()
	main.panel.parents.tab = "points"
	main.panel.parents._show_manage()
	await _shoot("manage-points")
	for p in main.profiles.players:
		p["earned"] = {}
		p["more"] = {}
	main.panel.close()
	for id in ["paint_house", "build_plane"]:
		main._on_challenge_chosen(id)
		main.hud.show_click_card(false)
		for i in 34 if id == "paint_house" else 16:
			var p: Vector3i = main.run.todo().keys()[0]
			main.commands.apply(WorldCommands.paint(p, main.run.todo()[p]) if id == "paint_house" else WorldCommands.place(p, main.run.todo()[p]))
			main._challenge_moved()
		main.hud.select(main.selected)
		await _shoot("painting" if id == "paint_house" else "model")
		var box: AABB = main.run.box()
		main.run = null
		main._begin_marks()
		for x in box.size.x:
			for y in box.size.y:
				for z in box.size.z:
					main.world.set_block(Vector3i(box.position) + Vector3i(x, y, z), Blocks.AIR)
	await _pet_challenge()
	main._on_challenge_chosen("robot_turns")
	for card in ["forward", "forward", "turn_right"]:
		main.robots.add(card)
	await _shoot("robot")
	main._close_robot()
	await _basket()
	_show_others(true)
	me.position = before[0]
	me.yaw = before[1]
	me.pitch = before[2]
	me._apply_look()
	main._select(0)
	main.hud.show_click_card(false)


## Three animals in a row, and the challenge to pet them.
func _pet_challenge() -> void:
	var me: Player = main.player
	var herd: AnimalHerd = main.herd
	var before := herd.to_list()
	me.position = Vector3(128.5, main.world.surface_y(128, 128) + 1, 128.5)
	main._on_challenge_chosen("pet_three")
	main.hud.show_click_card(false)
	herd.animals.clear()
	for one in [[Animals.SHEEP, -2.4], [Animals.PIG, 0.0], [Animals.RABBIT, 2.4]]:
		herd.add(one[0], me.position + Vector3(one[1], 0, -4.4), PI)
	for a in herd.animals:
		a["wait"] = 10000.0
	me.yaw = 0.0
	me.pitch = -0.2
	me._apply_look()
	main.animals.visible = true
	await _shoot("animals")
	main.animals.visible = false
	main._stop_challenge()
	main.hud.show_challenge(null, false)
	herd.from_list(before)


## A child who has collected a few things looks at a flower.
func _basket() -> void:
	var c: Collecting = main.collecting
	var me: Player = main.player
	me.position = Vector3(128.5, main.world.surface_y(128, 128) + 1, 128.5)
	me.yaw = 0.24
	me.pitch = -0.215
	me._apply_look()
	c.on = true
	for one in [[Blocks.GRASS, 6], [Blocks.STONE, 12], [Blocks.PLANKS, 16], [Blocks.LEAVES, 3]]:
		c.basket.blocks[one[0]] = one[1]
	main._select(Blocks.PALETTE.find(Blocks.BRICK))
	me._update_target()
	await _shoot("basket")
	c.on = false
	main._select(0)


## The friends and animals of the first picture.
func _show_others(on: bool) -> void:
	main.animals.visible = on
	for c in main.get_children():
		if c is Avatar:
			c.visible = on
