extends SceneTree
## Takes the pictures for the labelled guides, in every language, with made-up
## players. tools/screen_guide/render.js then adds the numbers and explanations.
##
##   godot --path game -s res://tests/guide_shots.gd -- --data=<empty folder> --name=Anna --shots=<folder>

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
	for language in Words.NAMES:
		Words.language = language
		main.hud.show_language()
		await _pages()
	quit()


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
	var mine: String = main.store.device_id
	var friend := {"id": FRIEND, "players": 2, "paired": true, "full": false, "same_version": true}
	var stranger := friend.merged({"paired": false}, true)
	main.finder.stop()
	panel.close()
	main.hud.hide_loading()
	main.hud.show_click_card(false)
	panel.set_players({0: true, 1: true, 2: true}, 0, {0: "Papa", 1: "Anna", 2: "Leo"})
	await _shoot("game")
	panel.set_players({0: true}, 0, {0: "Anna"})
	panel.show_name("", "")
	await _shoot("start")
	panel.show_players(main.profiles.players, main.profiles.current_id, true)
	await _shoot("players")
	var leo: Dictionary = main.profiles.players[1]
	panel.show_name(leo["id"], leo["name"])
	await _shoot("edit")
	var islands: Array = main._my_islands()
	var second: Dictionary = islands[0].duplicate()
	second["name"] = "second"
	second["maker"] = main.profiles.players[1]["id"]
	panel.islands.show_picker(islands + [second], main.world_name, true, false)
	panel.set_islands([friend])
	await _shoot("islands")
	panel.show_main(mine, true, "")
	panel.set_islands([friend, stranger.merged({"id": "cd" + FRIEND.substr(2)}, true)])
	await _shoot("friends")
	panel.show_link()
	panel.set_islands([stranger])
	await _shoot("link")
	panel.show_grown_ups(FRIEND, PackedStringArray(["192.168.1.20"]), 2)
	panel.set_code("123456", 90)
	await _shoot("code")
	panel.show_settings(main.profiles.players[1]["id"], true)
	await _shoot("settings")
