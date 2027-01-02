extends SceneTree
## Plays the real game without a person, so tools/play_together_test.py can run
## several copies together. It reads one-line JSON orders from <data>/order and
## prints answers that start with "BOT ".

var main: Node
var data := ""
var building := false
var driving := false  # steers along the road
var _next := 0.0
var _slowest := 0.0
var _frames := 0
var _slow_frames := 0
var _placed := 0
var _announced := ""
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	Engine.max_fps = 60
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	data = main._arg_value("--data=")
	_rng.seed = hash(data)


func _say(what: String, more := {}) -> void:
	more["what"] = what
	print("BOT ", JSON.stringify(more))


func _process(delta: float) -> bool:
	if main == null or not (main._ready_to_play or main.panel.is_open() or main.panel.waiting()):
		return false
	_frames += 1
	_slowest = maxf(_slowest, delta)
	if delta > 1.0 / 30.0:
		_slow_frames += 1
	var now := "home"
	if main.panel.waiting():
		now = "waiting"
	elif main.visiting:
		now = "visiting"
	elif not main._ready_to_play:
		now = "menu"
	if now != _announced:
		_announced = now
		_say(now, {"slot": main.guest.my_slot if main.visiting else 0})
	if driving:
		Autopilot.press_keys(main.driving.car)
	if building and now != "waiting":
		_build(delta)
	var path := data + "/order"
	if FileAccess.file_exists(path):
		var order = JSON.parse_string(FileAccess.get_file_as_string(path))
		DirAccess.remove_absolute(path)
		if order["do"] == "quit":
			if main.home_open:
				main.save_now()
			main.voice.stop()
			create_timer(0.2).timeout.connect(quit)  # the sound system lets go of the recording first
			main = null
			return false
		_obey(order)
	return false


func _obey(o: Dictionary) -> void:
	match o["do"]:
		"code":
			_say("code", {"code": main.sharing.listener().open_pairing(), "id": main.store.device_id})
		"share":  # the button for children
			main._on_share()
			main._close_panel()
			_say("share", {"open": main.host != null, "pin": main.store.has_pin()})
		"islands":  # what the islands page shows after a moment
			main._show_islands()
			await create_timer(o.get("wait", 3.0)).timeout
			_say("islands", {"islands": main.sharing.islands().map(func(i): return [i["id"], i["names"], Array(i["colors"]), i["paired"]]),
				"cards": main.panel._islands_box.get_children().filter(func(c): return c is Button).size(), "me": main.store.device_id})
			main._close_panel()
		"click_island":  # on its picture
			main.panel.island_pressed.emit(o["id"])
			main.guest.ended.connect(func(reason): _say("ended", {"reason": reason}))
		"seen":  # does this PC know whether others can see its island?
			_say("seen", {"seen": main.sharing.seen()})
		"linked":
			_say("linked", {"pcs": Array(main.store.linked_pcs())})
		"remove_pc":
			main.sharing.spread()
			while not main.sharing._peeks.has(o["id"]):
				await process_frame
			main.sharing.spread()  # removed in the middle of a greeting, with more news waiting
			main.desk._remove_pc(o["id"])
			_say("remove_pc")
		"setting":  # a grown-up chooses, see SettingsPages
			main.panel.parents.all._choose(o["name"], int(o["which"]))
			main._close_panel()
			_say("setting")
		"phone":  # the phone page on the NAS
			main.phone.link(o["address"], o["code"], func(result): _say("phone", {"result": result}))
		"phone_state":
			_say("phone_state", {"state": main.phone.state})
		"settings":
			_say("settings", {"speed": main.profiles.settings.value("speed"), "laps": main.profiles.settings.value("laps")})
		"limit":  # minutes a day for the player with this name
			for p in main.profiles.players:
				if p["name"] == o["name"]:
					main.panel.parents.all._limit(p["id"], int(o["minutes"]))
			main._close_panel()
			_say("limit")
		"today":  # "open", "closed" or "week" for the player with this name
			for p in main.profiles.players:
				if p["name"] == o["name"]:
					main.panel.parents.all.hours._id = p["id"]
					main.panel.parents.all.hours._decide(o["hours"])
			main._close_panel()
			_say("today")
		"play_until":  # as if this child had played until so many seconds are left
			main.profiles.played(main.profiles.current_id, int(main.desk.time_left()) - int(o["left"]))
			main.desk._last_input = Time.get_ticks_msec()
			_say("play_until")
		"time":
			var limits := {}
			for p in main.profiles.players:
				limits[p["name"]] = main.profiles.time_of(p["id"]).left(PlayTime.today())
			_say("time", {"left": limits, "up": main.desk._time_up, "clock": main.desk.page._clock.visible, "covered": main.desk.page.covers()})
		"more_time":
			main.desk.more_time(int(o["minutes"]))
			_say("more_time")
		"set_pin":
			main.store.set_pin(o["pin"])
			_say("set_pin")
		"stop_all":  # from the page for all PCs, with the PIN of this one
			var all: SettingsPages = main.panel.parents.all
			main.desk.stop_seconds = 4.0
			all.open_all()
			await create_timer(1.5).timeout
			all._ask(o["order"])
			main.panel.pin_entered.emit(o["pin"])
			while all._answers.values().has("wait"):
				await process_frame
			_say("stop_all", {"answers": all._answers})
			main._close_panel()
		"busy":  # still telling other PCs something
			_say("busy", {"telling": main.sharing._to_tell.keys(), "greeting": main.sharing._peeks.keys()})
		"stopped":
			_say("stopped", {"stopping": main.desk.stopping, "frozen": main.desk.is_frozen()})
		"version":  # pretends to be this version of the game, see tools/update_test.py
			main.updates.build = int(o["build"])
			main.updates.public_key = o["key"]
			main.updates.ask_seconds = 1.0
			main.updates._ask = 0.0
			main.updates.look_here()
			_say("version")
		"give_version":  # the button for grown-ups
			main.panel.parents.versions.show_page()
			main.panel._page.find_child("Give", true, false).pressed.emit()
			var asked: bool = main.panel.mode() == "pin"
			main.panel.pin_entered.emit(o["pin"])
			_say("give_version", {"asked": asked, "shared": main.updates.is_shared()})
			main._close_panel()
		"versions":
			var u: Updates = main.updates
			_say("versions", {"can": u.can_share(), "news": main.panel.parents.versions.has_news(), "progress": u.progress, "waiting": u.waiting, "others": u.others,
				"files": Array(DirAccess.get_files_at(u.folder)) if DirAccess.dir_exists_absolute(u.folder) else [], "slowest": _slowest})
			_slowest = 0.0
		"my_color":
			_say("my_color", {"mine": main.profiles.color_of(main.profiles.current_id), "taken": Array(main.profiles.taken_colors(main.profiles.current_id))})
		"color":
			main._on_color_chosen(main.profiles.current_id, int(o["color"]))
			_say("color")
		"visit":
			main.visit(o["id"], o.get("address", "127.0.0.1"), int(o["port"]), o.get("code", ""))
			main.guest.ended.connect(func(reason): _say("ended", {"reason": reason}))
			main.guest.rejoined.connect(func(chunks): _say("rejoined", {"chunks": chunks.size()}))
		"build":
			building = o["on"]
			if building:  # measure the busy part, up to the report
				_slowest = 0.0
				_frames = 0
				_slow_frames = 0
		"report":
			var seen := 0
			for slot in main.avatars:
				seen += 1 if main.avatars[slot].visible else 0
			_say("report", {"sum": main.world.checksum(), "friends": seen, "names": main.player_names().values(), "colors": main.player_colors(), "placed": _placed,
				"ping": main.guest.ping_ms() if main.guest else 0, "frames": _frames, "slow_frames": _slow_frames,
				"slowest_ms": int(_slowest * 1000), "animals": main.animals.views.size(), "time": main.clock.time, "weather": [main.weather.kind], "hearts": _hearts(), "robots": main.robot_views.size(),
				"together": [main.shared.challenge["id"], main.shared.rank, main.shared.players] if main.shared else [], "stars": main.profiles.stars_of(main.profiles.current_id),
				"points": main.profiles.players.reduce(func(all, p): return all.merged({p["name"]: main.profiles.points_of(p["id"])}), {}), "position": var_to_str(main.player.position)})
		"menu":  # as at the start of the game, before an island is open
			main._leave_island()
			main.world_name = ""
			main.hud.show_sky()
			main._show_islands()
		"link":  # a new PC, from its very first page
			main.panel.link_pressed.emit()
			if not main.store.extra_addresses.has("127.0.0.1"):
				main.panel.address_entered.emit("127.0.0.1")
			while main.sharing.linking_pcs().is_empty():
				await process_frame
			main.panel.code_entered.emit(o["code"])
			while main.panel.waiting():
				await process_frame
			_say("link", {"page": main.panel.mode(), "players": main.profiles.players.map(func(p): return p["name"])})
		"pet":  # stand next to the first animal and pet it
			main.player.flying = true
			main.player.position = main.animals.views[0].position + Vector3(0, 1, 2)
			await create_timer(0.5).timeout
			main._on_pet(0)
		"weather":
			main.weather.show(int(o["kind"]))
		"challenge":
			main._on_challenge_chosen(o["id"])
		"stand":  # on the circle of this player
			main.player.flying = true
			main.player.position = main.shared.plate(main.shared.rank)
		"solve":  # does this player's part, until there is nothing left to do
			var mine: ChallengeRun = main.shared if main.shared else main.run
			var id: String = mine.challenge["id"]
			# Nothing can be built where somebody stands, so step aside, upwards.
			while mine.box().has_volume() and mine.box().grow(1.0).has_point(main.player.position):
				main.player.flying = true
				main.player.position.y += 1.0
			await create_timer(0.3).timeout
			while (main.shared if main.shared else main.run) == mine:
				for p in mine.todo().duplicate():
					main.selected = Blocks.PALETTE.find(mine.todo().get(p, Blocks.WHITE))
					if Blocks.is_solid(main.world.get_block(p)):
						main._on_paint(p, false)
					else:
						main._on_place(p)
				await create_timer(0.3).timeout
			_say("solve", {"star": main.profiles.stars_of(main.profiles.current_id).has(id)})
		"robot":
			if o["on"]:
				main._robot_helps()
			else:
				main._close_robot()
		"collect":  # takes a block away, builds with it, and tries once more
			var c: Collecting = main.collecting
			# Each at their own spot in the middle of the track. Where they got out of their cars, two may
			# stand on the same block, and only one can have it.
			main.player.position = Vector3(108.5 + 8.0 * (main.guest.my_slot if main.visiting else 0), 40, 128.5)
			if not c.on:
				c.toggle()
			main.player.flying = true
			await create_timer(0.6).timeout
			var feet := Vector3i(main.player.position.floor())
			var ground := Vector3i(feet.x, main.world.surface_y(feet.x, feet.z), feet.z)
			main.player.position.y = ground.y + 2
			await create_timer(0.3).timeout
			var got: int = Basket.gives(main.world.get_block(ground))[0]
			var counts := [c.basket.count(got)]
			main._on_remove(ground)
			await create_timer(0.5).timeout
			counts.append(c.basket.count(got))
			main.selected = Blocks.PALETTE.find(got)
			for i in 2:
				main._on_place(ground + Vector3i(0, 0, i * 2))
			await create_timer(0.5).timeout
			counts.append(c.basket.count(got))
			main._undo()
			await create_timer(0.5).timeout
			counts.append(c.basket.count(got))
			c.toggle()
			_say("collect", {"counts": counts, "spots": hash(c.field._spots), "took": "%s at %s" % [Blocks.display_name(got), ground]})
		"race":  # the host opens an island with a race track
			await main._open_island("race", Landscapes.RACE_TRACK)
			_say("race")
		"ride":  # walks to this car, gets in and drives until told to stop
			var car: int = o["car"]
			main.player.position = main.driving.cars.cars[car]["pos"] + Vector3(0, 0, 2)
			await create_timer(0.4).timeout
			main.driving.ask(car)
			await create_timer(0.8).timeout
			if main.driving.is_on():
				Input.action_press("move_forward")
				driving = true
			_say("ride", {"on": main.driving.is_on()})
		"cars":
			var d: Driving = main.driving
			_say("cars", {"drivers": d.cars.cars.map(func(c): return c["driver"]), "mine": d._index,
				"at": d._views.map(func(v): return [v.position.x, v.position.z]),
				"seated": main.avatars.keys().filter(func(slot): return main.avatars[slot]._seat != null).size()})
		"start_race":
			main.driving.racing.ask(int(o["kind"]))
		"race_report":
			var r: Racing = main.driving.racing
			_say("race_report", {"kind": r.kind, "waiting": r.is_waiting(), "spot": [main.player.position.x, main.player.position.z]})
		"podium":  # a race takes minutes, so this one is over sooner
			var r: Racing = main.driving.racing
			if o.has("seconds"):
				r._clock = Race.GO_SECONDS + float(o["seconds"])
				r.on_lap(r.laps)
			while r.kind != Race.NONE:
				await process_frame
			await create_timer(0.8).timeout  # the points of the others are on their way
			_say("podium", {"place": r._place, "places": Array(r._places)})
		"get_out":
			driving = false
			Autopilot.press_keys(null)
			Input.action_release("move_forward")
			Input.action_press("jump")
			while main.driving.is_on():
				await process_frame
			Input.action_release("jump")
			_say("get_out")
		"undo":
			main._undo()
		"close":
			main._on_share()
			if main.panel.mode() == "leave":
				main.panel.islands.leave_answered.emit(true)


func _hearts() -> int:
	return main.animals.views.filter(func(v): return v._heart_left > 0.0).size()


## Wanders about and builds or removes a block near the player, like a very
## busy child: eight changes a second.
func _build(delta: float) -> void:
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.125
	main.player.flying = true
	main.player.position += Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))
	main.player.position.y = 40
	var near := Vector3i(main.player.position) + Vector3i(_rng.randi_range(-3, 3), _rng.randi_range(-3, 3), _rng.randi_range(-3, 3))
	main.selected = _rng.randi_range(0, Blocks.PALETTE.size() - 1)
	if _rng.randf() < 0.75:
		main._on_place(near)
	elif _rng.randf() < 0.5:
		main._on_remove(near)
	else:
		main._undo()
	_placed += 1
