extends SceneTree
## Plays the menus of the real game with mouse clicks only, like a child would:
## new player, new islands up to six, a seventh, switching player, going back.
##
##   godot --headless --path game -s res://tests/menu_bot.gd -- --data=<empty folder>
##
## Plays in Spanish, or in English with "--language=en".
##
## Prints "MENU RESULT: PASS" and exits with 0 if everything worked. Add
## "--shots=<folder>" (without --headless) to save a picture of every page.

var main: Node
var data := ""
var failed := 0
var _shot := 0


func _initialize() -> void:
	Engine.max_fps = 60
	RenderingServer.render_loop_enabled = false  # drawing what nobody sees takes most of the time
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	data = main._arg_value("--data=")
	_play()


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failed += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(done: Callable, what: String, seconds := 60.0) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not done.call():
		if Time.get_ticks_msec() > end:
			_check(false, "waited too long: " + what)
			return
		await process_frame


func _shoot(name: String) -> void:
	var folder: String = main._arg_value("--shots=")
	if folder == "":
		return
	RenderingServer.render_loop_enabled = true  # only for the pictures, see _initialize
	await _frames(4)
	await RenderingServer.frame_post_draw
	_shot += 1
	root.get_texture().get_image().save_png("%s/%02d-%s.png" % [folder, _shot, name])
	RenderingServer.render_loop_enabled = false


func _mouse(at: Vector2, down: bool) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	e.global_position = at
	root.push_input(e)


## Clicks the middle of a control, where it really is on the screen, so a
## button that is covered or outside the window fails the test.
func _click(c: Control, small_ok := false) -> void:
	await _frames(2)
	var r := c.get_global_rect()
	if not small_ok and minf(r.size.x, r.size.y) < 80.0:
		_check(false, "button smaller than 80 pixels: %s %s" % [main.panel.mode(), r.size])
	var at := root.get_final_transform() * r.get_center()
	_mouse(at, true)
	await _frames(2)
	_mouse(at, false)
	await _frames(2)


func _press_key(key: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.unicode = char(key).to_lower().unicode_at(0) if key < 128 else 0
		e.pressed = down
		root.push_input(e)
	await _frames(1)


## The button on the page that shows this picture.
func _with_picture(texture: Texture2D, from: Node = null) -> Control:
	var top: Node = from if from else main.panel._page
	for b in top.find_children("*", "TextureButton", true, false):
		if b.texture_normal == texture and not b.is_queued_for_deletion():
			return b
	return null


func _icon(name: String) -> Control:
	return _with_picture(TogetherPanel.ICONS[name])


func _cards() -> Array:
	return main.panel._page.find_children("*", "GridContainer", true, false)[0].get_children().filter(
		func(c): return c is Button)


func _language_button() -> Control:
	for b in main.panel._page.find_children("*", "Button", true, false):
		if b.text in Words.NAMES.values():
			return b
	return null


func _button_named(text: String) -> Control:
	for b in main.panel._page.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null


func _playing() -> bool:
	return main._ready_to_play and not main.panel.is_open()


func _to_islands() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _click(_with_picture(Hud.ISLAND, main.hud))
	_check(main.panel.mode() == "islands", "the island button opens the islands")


func _new_player(name: String, face: int) -> void:
	for ch in name:
		await _press_key(OS.find_keycode_from_string(ch))
	await _click(_icon("yes"))
	await _click(_cards()[face])
	_check(main.panel.mode() == "colors", "then the player picks a colour")
	await _shoot("colours-to-pick")
	await _click(_named("Color_%d" % (face + 5)))
	_check(main.profiles.color_of(main.profiles.current_id) == face + 5, "and keeps it")


func _new_island(landscape: String) -> void:
	await _click(_icon("plus"))
	await _click(_named(landscape))


func _named(name: String, from: Node = null) -> Control:
	return (from if from else main.panel._page).find_child(name, true, false)


## Into the blue car, a lap, both kinds of races, and out again.
func _race() -> void:
	var d: Driving = main.driving
	_check(d._views.size() == 6, "six cars wait in the pit lane")
	await _look_at(d._views[2].position + Vector3(0, 0.5, 0))
	_check(main.player.car == 2 and main.hud._wheel.visible, "the aiming dot becomes a steering wheel on a car")
	await _shoot("car")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_hold(KEY_E, true)
	await _until(func(): return d.is_on(), "getting in", 5.0)
	_hold(KEY_E, false)
	_check(d.view.visible and not main.hud._bar.visible and d.camera.current, "the map and the keys take the place of the blocks")
	var before: Vector3 = main.player.position
	_hold(KEY_UP, true)
	for i in 240:
		Autopilot.press_keys(d.car)
		await process_frame
	Autopilot.press_keys(null)
	_check(main.player.position.distance_to(before) > 15.0, "the arrow key drives")
	await _shoot("driving")
	await _press_key(KEY_H)
	_check(main.hud.help_open(), "help works in the car")
	before = main.player.position
	await _frames(20)
	_check(main.player.position == before, "and the car waits meanwhile")
	await _press_key(KEY_H)
	await _drive_until(func(): return d.car.laps == 1, "a whole lap with the keys")
	await create_timer(0.6).timeout
	await _shoot("lap")
	_hold(KEY_UP, false)
	var points: int = main.profiles.points_of(main.profiles.current_id)
	await _start_race(KEY_1, Race.FOR_FUN)
	await _drive_until(func(): return d.racing.kind == Race.NONE, "three laps for fun")
	await _until(func(): return d.racing.view.end_shown(), "the end of the race for fun", 10.0)
	await create_timer(0.6).timeout
	await _shoot("race-for-fun")
	_check(main.profiles.points_of(main.profiles.current_id) == points + Points.RACE, "finishing a race gives points")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _start_race(KEY_2, Race.WITH_WINNER)
	_check(not d.racing.view.end_shown() and not d.racing.view._start[0].visible, "a new race clears the screen")
	await _drive_until(func(): return d.racing.goal_reached, "three laps with a winner")
	await _until(func(): return d.racing.view.end_shown(), "the podium", 10.0)
	await create_timer(0.6).timeout
	await _shoot("podium")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _click(d.view._out)
	await _until(func(): return not d.is_on(), "getting out", 5.0)
	_check(main.player.camera.current and main.hud._bar.visible and main.player.fits(main.player.position), "back on foot next to the car")
	await _shoot("out-of-the-car")


func _start_race(key: Key, kind: int) -> void:
	var d: Driving = main.driving
	_check(d.racing.view._start[kind - 1].visible, "a button to start a race")
	await _press_key(key)
	await _frames(3)
	_check(d.racing.kind == kind and d.racing.view._lights.visible and d.car.laps == 0, "key %d starts the lights" % kind)
	_hold(KEY_UP, true)
	var before: Vector3 = d.car.pos
	await create_timer(2.2).timeout
	await _shoot("lights")
	_check(d.car.pos == before, "nobody drives off too early")
	_hold(KEY_UP, false)


## Steers like a child who knows the way, six times as fast as usual.
func _drive_until(done: Callable, what: String) -> void:
	_hold(KEY_UP, true)
	Engine.time_scale = 6.0
	Engine.physics_ticks_per_second = 360
	Engine.max_physics_steps_per_frame = 16
	await _until(func():
		Autopilot.press_keys(main.driving.car)
		return done.call(), what, 60.0)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
	Autopilot.press_keys(null)
	_hold(KEY_UP, false)


func _hold(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = down
	Input.parse_input_event(e)


func _star_page() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _click(main.hud._challenges_button)


## A painting, a model and a robot puzzle, from the star button to the star.
func _play_challenges() -> void:
	var points: int = main.profiles.points_of(main.profiles.current_id)
	await _star_page()
	_check(main.panel.mode() == "challenges", "the star button opens the challenges")
	_check(_named("paint_heart") != null, "a younger child sees the paintings first")
	await _shoot("challenges-paint")
	await _click(_named("Tab_build"))
	_check(_named("build_castle") != null, "and can open every model")
	await _shoot("challenges-build")
	await _click(_named("build_plane"))
	_check(main.run != null and main.run.challenge["id"] == "build_plane" and _playing(), "one click starts a model")
	_check(main.run.box().has_volume() and not main.run.todo().is_empty(), "with see-through blocks for the first layer")
	await _shoot("model")
	await _press_key(KEY_G)
	_check(main._overview != null, "G shows all of it")
	await _shoot("see-it-all")
	await _press_key(KEY_G)
	_check(main._overview == null and main.player.camera.current, "and G goes back")
	await _further_back()
	await _star_page()
	await _click(_named("PutAway"))
	_check(main.run == null, "a model can be put away")
	await _click(_named("Tab_paint"))
	await _click(_named("paint_heart"))
	_check(main.run != null and Challenges.is_paint(Blocks.PALETTE[main.selected]), "a painting starts with a colour in hand")
	main._on_paint(main.run.todo().keys()[0], false)
	await _shoot("painting")
	await _star_page()
	await _click(_named("PutAway"))
	_check(main.panel.mode() == "keep", "a painting may stay on the island")
	await _shoot("keep")
	await _click(_named("Keep"))
	_check(main.run == null and main.panel.mode() == "challenges", "it stays")
	await _click(_named("Tab_more"))
	await _shoot("challenges-more")
	await _click(_named("robot_straight"))
	_check(main.robots.is_open(), "a robot puzzle opens")
	await _click(_with_picture(RobotPanel.CARDS["right"], main.robots))
	await _shoot("robot")
	main.robots.step_seconds = 0.1
	await _click(_named("Go", main.robots))
	await _until(func(): return not main.robots.running(), "the robot")
	_check(main.robots.is_open() and not main.robots.finished(), "one step is too few, so try again")
	for i in 2:
		await _click(_with_picture(RobotPanel.CARDS["right"], main.robots))
	await _click(_named("Go", main.robots))
	await _until(func(): return main.robots.finished(), "the flower")
	var me: String = main.profiles.current_id
	_check(main.profiles.stars_of(me).has("robot_straight"), "three steps bring a star")
	_check(main.profiles.points_of(me) == points + 10, "and 10 points")
	await _shoot("robot-star")
	await _until(func(): return not main.robots.is_open(), "the end of the puzzle")
	_check(Points.cups(points) == 0 and Points.cups(points + 10) == 0, "not enough for a cup yet")
	main.profiles.earn(me, Points.CUP_POINTS[0] - Points.WINNER - main.profiles.points_of(me))
	main.rewards.race_done(true)
	_check(main.profiles.points_of(me) == Points.CUP_POINTS[0] + Points.RACE, "winning a race gives a little more")
	await _frames(20)
	await _shoot("points-gained")
	await _until(func(): return main.voice.last_said == Words.t("You won a cup!"), "the first cup", 6.0)
	await create_timer(0.8).timeout
	await _shoot("cup-won")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _click(main.rewards.view.button)
	_check(main.panel.mode() == "points", "the button with the cup shows all points and cups")
	await _shoot("points")
	await _click(_icon("close"))
	_check(_playing(), "and back to the game")
	await _star_page()
	await _click(_named("Robot"))
	_check(main.robots.is_open(), "the robot helps on the island too")
	await _click(_named("Close", main.robots))
	_check(not main.robots.is_open() and _playing(), "back to the game after the robot")


func _pin() -> void:
	for d in "1234":
		await _press_key(OS.find_keycode_from_string(d))


## A child shares the island and stops again, and nobody asks for a PIN.
func _share() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _press_key(KEY_P)
	_check(main.panel.mode() == "main" and main.host == null, "P opens the page for playing together")
	await _shoot("together")
	await _click(_named("Share"))
	_check(main.host != null and main.panel.mode() == "main", "one click shares the island")
	_check(main.voice.last_said == Words.t("Now your friends can visit you!"), "and the game says so")
	await _until(func(): return main.sharing.seen() == "alone", "looking for other PCs", 12.0)
	await _frames(3)
	_check(_named("Trouble").visible, "with no other PC there, it offers help")
	var worn := PackedInt32Array([0, 3])
	main.panel.set_islands([
		{"id": "ab".repeat(16), "players": 2, "paired": true, "full": false, "same_version": true, "names": ["Leo", "Zoe"], "colors": worn, "picture": main.saves.picture(main.world_name)},
		{"id": "cd".repeat(16), "players": 1, "paired": true, "full": false, "same_version": true, "names": ["Papa"], "colors": PackedInt32Array([10]), "picture": null},
		{"id": "ef".repeat(16), "players": 1, "paired": false, "full": false, "same_version": true, "names": [], "colors": PackedInt32Array(), "picture": null}])
	await _shoot("shared")
	await _click(_named("Share"))
	_check(main.host == null and not main.store.hosting, "one more click and it is private again")
	await _click(_named("LinkPC"))
	_check(main.panel.mode() == "pin", "only linking a PC needs the PIN")
	await _pin()
	await _frames(3)
	_check(main.panel.mode() == "grown_ups" and main.sharing.answering().pairing_code.length() == 6, "then the code shows, although no island is shared")
	await _shoot("code")
	await _click(_icon("close"))
	await _frames(3)
	_check(main.sharing.answering() == null, "closing the page ends it")


## Tab looks from behind the child, and G works without a challenge too.
func _further_back() -> void:
	var open: ChallengeRun = main.run
	main.run = null
	await _press_key(KEY_TAB)
	await _until(func(): return main.player.sees_self() or main.player.camera.position.z > 1.0, "the camera to step back", 5.0)
	await _frames(30)
	_check(main._figure != null and main._figure.visible == main.player.sees_self(), "Tab looks from behind the child")
	await _shoot("further-back")
	await _press_key(KEY_G)
	_check(main._overview != null, "G shows what was built, also without a challenge")
	await _shoot("see-it-all-anywhere")
	await _press_key(KEY_G)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _click(main.hud._step_back_button)
	await _until(func(): return not main.player.sees_self(), "the camera to go back", 5.0)
	await _frames(2)
	_check(not main.player.stepped_back and not main._figure.visible, "the button goes back into the eyes")
	main.run = open


## At what times a child may play: the first time for the whole week, a second one, and today.
func _hours(child: String) -> void:
	var h: PlayHours = main.profiles.hours_of(child)
	await _click(_named("Hours_" + child))
	_check(main.panel.mode() == "hours" and not h.on, "a page with the week of one child")
	await _click(_named("Times"))
	_check(main.panel.mode() == "hours_time", "the first time comes first")
	await _click(_named("From_60"))
	await _click(_named("To_15"))
	await _shoot("hours-time")
	await _click(_named("Save"))
	_check(h.on and h.week.all(func(day): return day == [[1020, 1155]]), "the first time is for every day")
	await _click(_named("Add_5"), true)
	for i in 6:
		await _click(_named("From_-60"))
	await _click(_named("Day_6"))
	await _click(_named("Save"))
	_check(h.week[5].size() == 2 and h.week[5] == h.week[6] and h.week[0].size() == 1, "a second time at the weekend")
	await _shoot("hours")
	await _click(_named("Time_0_1020"), true)
	for d in [1, 2, 3, 4, 5, 6]:
		await _click(_named("Day_%d" % d))
	await _click(_named("Remove"))
	_check(h.week[0].is_empty() and h.week[1].size() == 1, "one day without a time")
	await _click(_named("Closed"))
	_check(h.closed_until > PlayHours.now() and h.left(PlayHours.now(), PlayHours.ahead()) <= PlayTime.WARNING and main.panel.mode() == "hours", "not today")
	await _shoot("hours-not-today")
	await _click(_named("Open"))
	_check(h.left(PlayHours.now(), PlayHours.ahead()) > 0.0 and h.closed_until == 0, "or all day")
	await _click(_named("Week"))
	await _click(_named("Any"))
	_check(h.left(PlayHours.now(), PlayHours.ahead()) == -1.0 and h.week[1].size() == 1, "and at any time again, with the week kept")
	await _click(_named("Back"))
	_check(main.panel.mode() == "play_time", "back to the minutes")


## The pages for grown-ups about this PC and others, up to a pause.
func _play_parents() -> void:
	await _share()
	main.store.link_old("ab12cd34".repeat(4), PackedByteArray([1]))
	main.store.saw("ab12cd34".repeat(4), "Leo")
	main._show_players()
	await _click(_button_named(Words.t("Grown-ups")))
	_check(main.panel.mode() == "adults", "the first page leads to the pages for grown-ups")
	await _shoot("adults")
	await _click(_named("Today"), true)
	await _pin()
	_check(main.panel.mode() == "play_time", "today's minutes lead to the page about them")
	main.panel.parents.show_menu()
	await _click(_named("Settings"))
	_check(main.panel.mode() == "pin", "the settings need the PIN")
	await _pin()
	_check(main.panel.mode() == "game_settings", "then they open")
	await _click(_named("speed_2"))
	await _click(_named("points_1"))
	_check(main.profiles.settings.value("speed") == 2.0 and main.profiles.scale_of("") == "", "one click changes a setting")
	await _shoot("game-settings")
	var child: String = main.profiles.current_id
	await _click(_named("PlayTime"))
	await _click(_named(child + "_30"))
	_check(main.profiles.time_of(child).limit == 30 and main.panel.mode() == "play_time", "30 minutes a day for one child")
	await _shoot("play-time")
	main.profiles.played(child, 60 * 7)
	await _frames(2)
	_check(main.panel._page.find_children("*", "Label", true, false).any(func(l): return l.text == main.panel.parents.all.minutes_of(child)),
		"the minutes on the open page follow the game")
	await _hours(child)
	await _click(_named(child + "_0"))
	_check(main.profiles.time_of(child).limit == 0, "and no limit again")
	var other := ProfileService.new(data.path_join("other_account"))  # the same child typed the name again there
	other.add(main.profiles.name_of(child), "face9")
	other.played(other.current_id, 120)
	var before: int = main.profiles.players.size()
	main.profiles.merge(other.to_message())
	await _frames(3)
	_check(_named("Twins") != null, "the open page shows that a child is on the list twice")
	await _shoot("twins")
	await _click(_named("Twins"))
	await _shoot("twins-sure")
	await _click(_named("Yes"))
	_check(main.panel.mode() == "play_time" and _named("Twins") == null and main.profiles.players.size() == before, "and makes them one")
	_check(main.profiles.current_id == child and main.profiles.time_of(child).used(PlayTime.today()) >= 60 * 9, "with the minutes of both")
	await _click(_named("Back"))
	await _click(_named("Back"))
	await _click(_named("All"))
	_check(main.panel.mode() == "all_pcs", "one page for all PCs")
	await _click(_named("PC_" + main.store.device_id))
	await _shoot("all-pcs")
	await _click(_named("Pause"))
	await _pin()
	_check(main.desk.stopping == "pause" and main.panel.mode() == "all_pcs", "the clock runs on the PCs that take part")
	await _click(_named("Resume"))
	await _pin()
	_check(main.desk.stopping == "", "and play goes on")
	main._close_panel()
	main.profiles.set_limit(child, 15)
	await _frames(2)
	main.profiles.played(child, int(main.desk.time_left()) + 1)
	await _frames(5)
	_check(main.desk.page.covers() and main.desk._time_up, "when the time of a child is up, the island sleeps")
	await _shoot("time-up")
	await _click(main.desk.page._players)
	_check(main.panel.mode() == "players" and not main.desk.page.covers(), "somebody else can play")
	main._close_panel()
	await _frames(3)
	_check(main.desk.page.covers(), "but not the same child")
	await _click(main.desk.page._lock)
	await _pin()
	_check(main.panel.mode() == "more", "with the PIN a grown-up chooses how many minutes more")
	await _shoot("more-minutes")
	await _click(_named("More_10"))
	await _frames(3)
	_check(not main.desk.page.covers() and absf(main.desk.time_left() - 600) < 5, "ten of them")
	main.profiles.set_limit(child, 0)
	main.profiles.hours_of(child).decide(0, PlayHours.midnight(PlayHours.now(), PlayHours.ahead()))
	await _frames(3)
	_check(main.desk._warned, "hours that end now give the warning too")
	main.desk._grace = 0.0  # as if the two minutes were over
	await _frames(3)
	_check(main.desk.page.covers() and main.desk.page._again.text != "", "then the island sleeps, and says until when")
	await _shoot("hours-up")
	main.profiles.hours_of(child).decide(0, 0)
	await _frames(3)
	_check(not main.desk.page.covers(), "and wakes up by itself")
	main.profiles.set_limit(child, 0)
	main.panel.parents.show_menu()
	main._update_pause()
	await _click(_named("Here"))
	await _shoot("this-pc")
	await _click(_named("Remove_" + "ab12cd34".repeat(4)))
	_check(main.panel.mode() == "sure", "removing a PC asks first")
	await _shoot("remove-pc")
	await _click(_named("Yes"))
	await _pin()
	_check(main.store.linked_pcs().is_empty() and main.panel.mode() == "manage", "and then for the PIN")
	var me: String = main.profiles.current_id
	await _click(_named("Tab_points"))
	await _shoot("parent-points")
	await _click(_named("Zero_" + me))
	_check(main.panel.mode() == "sure" and main.profiles.points_of(me) > 0, "back to zero asks first")
	await _shoot("back-to-zero")
	await _click(_button_named(Words.t("Keep")))
	_check(main.panel.mode() == "manage" and main.profiles.points_of(me) > 0, "Keep changes nothing")
	await _click(_named("ZeroAll"))
	await _click(_named("Yes"))
	_check(main.panel.mode() == "pin" and main.profiles.points_of(me) > 0, "then for the PIN")
	await _pin()
	_check(main.panel.mode() == "manage" and main.profiles.points_of(me) == 0 and main.profiles.stars_of(me).is_empty(), "and then all start again")
	await _click(_named("Tab_bin"))
	await _shoot("deleted-islands")
	var bin: Array = main.saves.list_recycled()
	await _click(_cards()[0])
	_check(main.panel.mode() == "swap", "with six islands, one has to go for one that comes back")
	await _shoot("swap")
	await _click(_cards()[-1] if not _cards()[-1].disabled else _cards()[0])
	await _pin()
	_check(main.saves.list_islands().size() == 6 and main.saves.list_recycled().size() == bin.size() \
		and main.saves.list_recycled() != bin, "the deleted island is back")
	await _click(_named("Back"))
	await _click(_named("Manage"))
	_check(main.panel.mode() == "choose_pc", "another PC can be chosen")
	await _shoot("choose-pc")
	await _click(_named("Back"))
	await _click(_named("Allow"))
	await _pin()
	_check(main.panel.mode() == "show_code" and main.parent_host.code != "", "this PC shows a code for a parent's PC")
	await _shoot("parent-code")
	await _click(_icon("close"))
	await _frames(3)
	_check(main.parent_host.code == "" and not main.parent_host.is_listening(), "which ends with the page")
	_check(_playing(), "back to the game")
	main.desk.stop_seconds = 1.0
	main.desk._begin_stop("pause")
	await _shoot("clock")
	await _until(func(): return main.desk.is_frozen(), "the pause")
	await _shoot("paused")
	await _press_key(KEY_P)
	_check(main.desk.page.covers() and not main.panel.is_open(), "keys do nothing during a pause")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _click(main.desk.page._lock)
	_check(main.panel.mode() == "pin" and not main.desk.page.covers(), "the lock asks for the PIN")
	await _click(_icon("close"))
	await _frames(2)
	_check(main.desk.page.covers(), "without it, the pause goes on")
	await _click(main.desk.page._lock)
	await _pin()
	_check(_playing() and not main.desk.is_frozen() and not main.store.paused, "with it, the game goes on")


## Turns the player until something is in the middle of the screen.
func _look_at(at: Vector3) -> void:
	var way: Vector3 = at - main.player.eye_position()
	main.player.yaw = atan2(-way.x, -way.z)
	main.player.pitch = atan2(way.y, Vector2(way.x, way.z).length())
	main.player._apply_look()
	await _until(func(): return Engine.get_physics_frames() > 0, "the game")
	for i in 3:
		await physics_frame
	await _frames(2)


## No hill or tree between something on the ground and a child who stands south of it.
## The flowers grow in other places on every PC, so some are hidden.
func _in_the_open(at: Vector3i) -> bool:
	for z in 4:
		for y in 4:
			for x in range(-1, 2):
				if (y > 0 or x == 0) and main.world.get_block(at + Vector3i(x, y, z)) != Blocks.AIR:
					return false
	for y in range(4, 8):  # and room to build above that child
		for x in 6:
			if main.world.get_block(at + Vector3i(x, y, 2)) != Blocks.AIR:
				return false
	return true


## Collecting: picks a flower, chops a trunk, and builds until the basket is empty.
func _play_basket() -> void:
	var c: Collecting = main.collecting
	var me: Player = main.player
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_check(not c.active and main.hud._slots[Blocks.PALETTE.find(Blocks.LOG)].get_child(0).modulate.a == 1.0, "at first there are all blocks")
	main._select(Blocks.PALETTE.find(Blocks.LOG))
	await _click(c.view._button)
	await _frames(5)
	_check(c.active and main.voice.last_said == Words.t("Fill your basket! Pick flowers, chop trees and dig for stone."), "the basket button starts collecting, and says so")
	_check(Blocks.PALETTE[main.selected] == Blocks.LEAVES, "a trunk is never in the basket, so the next block is chosen")
	await _press_key(KEY_6)
	_check(Blocks.PALETTE[main.selected] == Blocks.LEAVES, "and its key does nothing")
	await _press_key(KEY_1)
	_check(c.view._card.visible, "with an empty hand, a picture shows where to look")
	await _until(func(): return not c.field.shown.is_empty(), "flowers around the player")
	await _shoot("basket-empty")
	var flower: Dictionary
	me.flying = true
	for one in c.field.shown.filter(func(f): return Finds.is_flower(f["kind"]) and _in_the_open(f["pos"])):
		flower = one
		me.position = Vector3(flower["pos"]) + Vector3(0.5, 1.0, 2.5)
		me.unstick()
		await _look_at(Vector3(flower["pos"]) + Vector3(0.5, 0.45, 0.5))
		if me.animal < 0:
			break  # else an animal stands on this one, and a click would pet it
	var block: int = Finds.KINDS[flower["kind"]]
	_check(me.thing >= 0 and c.view._aim.visible, "the aiming dot becomes a basket on a flower")
	await _shoot("basket-flower")
	me.pick_requested.emit(me.thing)
	await _frames(12)
	_check(c.basket.count(block) == 4 and Blocks.PALETTE[main.selected] == block, "a flower gives four blocks of its colour, ready to use")
	await _shoot("basket-picked")
	var at := Vector3i(me.position.floor()) + Vector3i(0, 4, 0)
	while range(6).any(func(i): return range(3).any(func(up): return main.world.get_block(at + Vector3i(i, up, 0)) != Blocks.AIR)):
		at.y += 1  # above the trees
	for i in 6:
		main._on_place(at + Vector3i(i, 0, 0))
	_check(c.basket.count(block) == 0 and main.world.get_block(at + Vector3i(3, 0, 0)) == block
		and main.world.get_block(at + Vector3i(4, 0, 0)) == Blocks.AIR, "with four blocks a child can build four")
	_check(main.voice.last_said == Words.t("Those are used up. Go and find more!"), "then the game says to find more")
	main._undo()
	_check(c.basket.count(block) == 1, "Undo puts one back in the basket")
	main.commands.apply(WorldCommands.place(at + Vector3i(0, 1, 0), Blocks.LOG))
	main._on_remove(at + Vector3i(0, 1, 0))
	_check(c.basket.count(Blocks.PLANKS) == 4, "a trunk gives four planks")
	await _shoot("basket-used-up")
	await _star_page()
	await _click(_named("Tab_build"))
	await _click(_named("build_plane"))
	await _frames(3)
	_check(not c.active and not c.view._button.visible, "a model has all blocks, so the basket rests")
	await _star_page()
	await _click(_named("PutAway"))
	await _click(_icon("close"))
	await _frames(3)
	_check(c.active and c.basket.count(Blocks.PLANKS) == 4, "and is back afterwards, with the same things")
	main.save_now()
	var kept := BasketService.new(data)
	_check(kept.is_on(main.profiles.current_id) and kept.basket_of(main.profiles.current_id).count(block) == 1, "the basket is saved")
	main._select(0)
	await _press_key(KEY_T)
	await _frames(3)
	_check(not c.active and main.voice.last_said == Words.t("Now you have all the blocks!"), "T goes back to all blocks")
	await _shoot("basket-off")
	_check(range(Blocks.group_end(0)).all(func(i): return main.hud._slots[i].visible), "the bar shows every block again")
	main._on_place(at + Vector3i(0, 2, 0))
	_check(main.world.get_block(at + Vector3i(0, 2, 0)) == Blocks.PALETTE[main.selected]
		and c.basket.count(block) == 1, "building freely leaves the basket alone")


## The island only for building: no animals and no challenges with them, and it stays day.
func _calm_island() -> void:
	var time: float = main.clock.time
	main.weather.left = 0.0
	await _frames(30)
	_check(main.clock.time == time and main.clock.daylight() == 1.0, "it stays day")
	_check(main.weather.kind == Weather.CLEAR, "and no clouds come")
	_check(main.animals.views.is_empty(), "nobody lives there")
	await _star_page()
	await _click(_named("Tab_more"))
	_check(_named("pet_three") == null and _named("robot_straight") != null, "no challenges with animals")
	await _click(_icon("close"))


func _play() -> void:
	await _until(func(): return main._menu_ready, "the menu")
	var said: Voice = main.voice
	_check(main.panel.mode() == "name", "the first start asks for a name")
	_check(said.last_said == "¡Escribe tu nombre!", "in Spanish")
	await _shoot("name")
	await _click(_language_button())
	_check(said.last_said == "Type your name!" and main.panel.mode() == "name", "one click changes it to English")
	await _shoot("name-english")
	if main._arg_value("--language=") != "en":
		await _click(_language_button())
	_check(PairingStore.new(data).language == Words.language, "and the choice is kept")
	await _click(_icon("speaker"))
	_check(said.playing and not main.panel._toast.visible, "the speaker says it again")
	await _click(_button_named(Words.t("Link\nPC")))
	_check(main.panel.mode() == "link", "a new PC can be linked from its first page")
	await _shoot("link")
	for d in "123456":
		await _press_key(OS.find_keycode_from_string(d))
	_check(main.panel.mode() == "link" and main.panel._toast.visible, "a code that no PC shows changes nothing")
	await _click(_named("trouble"))
	_check(main.panel.mode() == "trouble", "help for grown-ups when it does not work")
	await _shoot("trouble")
	await _press_key(KEY_ESCAPE)
	_check(main.panel.mode() == "name", "and back")
	await _click(_button_named(Words.t("Link\nPC")))
	await _press_key(KEY_ESCAPE)
	_check(main.panel.mode() == "name", "and back")
	await _new_player("ANNA", 0)
	_check(main.profiles.current_name() == "Anna" and main.panel.mode() == "islands", "then for an island")
	_check(said.last_said == Words.t("Pick an island!"), "and says so")
	_check(_cards().is_empty(), "there is none yet")
	await _click(main.panel._page.get_node("Me"))
	_check(main.panel.mode() == "players", "the arrow with the face goes back to the players")
	await _click(_cards()[0])
	_check(main.panel.mode() == "islands", "and choosing one comes back here")
	await _press_key(KEY_ESCAPE)
	_check(main.panel.mode() == "players", "so does Esc")
	await _press_key(KEY_P)
	_check(main.panel.mode() == "link", "P links this PC with another one")
	await _press_key(KEY_ESCAPE)
	await _click(_cards()[0])
	await _press_key(KEY_P)
	_check(main.panel.mode() == "islands", "P does not close the menu when no island is open")
	await _shoot("no-islands")

	await _click(_icon("plus"))
	_check(main.panel.mode() == "landscapes", "the plus asks what the new island will be like")
	_check(said.last_said == Words.t("What will your new island be like?"), "and says so")
	await _shoot("landscapes")
	await _click(_icon("close"))
	_check(main.panel.mode() == "islands" and main.saves.list_islands().is_empty(), "the red cross makes nothing")
	await _new_island(Landscapes.MEADOW)
	await _until(_playing, "the first island")
	_check(said.last_said == Words.t("Let's make a green island!"), "and the game says what it makes")
	var first: String = main.world_name
	_check(main.home_open and first.begins_with("island_"), "one click makes an island")
	await _shoot("playing")
	main._select(1)
	_check(said.stream == Voice.recording("Dirt") and said.last_said == Words.t("Dirt"), "a little player hears the block's name")
	await _press_key(KEY_0)
	_check(main.selected == Blocks.GROUPS[1], "0 shows the colours")
	await _press_key(KEY_3)
	_check(Blocks.PALETTE[main.selected] == Blocks.YELLOW, "3 is the third colour")
	await _press_key(KEY_9)
	_check(Blocks.PALETTE[main.selected] == Blocks.BLACK, "9 is the last colour")
	await _shoot("colours")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _click(main.hud._group_tabs[0])
	_check(main.selected == 0, "clicking the tree shows nature blocks")
	await _click(main.hud._group_tabs[2])
	_check(Blocks.PALETTE[main.selected] == Blocks.SNOW, "clicking the cactus shows snow, ice and plants")
	await _shoot("snow-blocks")
	await _click(main.hud._group_tabs[1])
	await _click(main.hud._slots[Blocks.PALETTE.find(Blocks.YELLOW)])

	# Something to recognise in the picture: a yellow tower.
	var ahead: Vector3 = main.player.position + Vector3(0, 0, -6)
	for y in 5:
		for x in 3:
			main._on_place(Vector3i(int(ahead.x) + x, main.world.surface_y(int(ahead.x) + x, int(ahead.z)) + 1, int(ahead.z)))
	var built: String = main.world.checksum()
	main.player.position.y += 3
	main.player.flying = true
	var anna_at: Vector3 = main.player.position

	await _to_islands()
	_check(_cards().size() == 1, "one island in the menu")
	if DisplayServer.get_name() != "headless":
		_check(main.saves.picture(first) != null, "with a picture")
	await _click(_cards()[0])
	_check(_playing() and main.world_name == first, "clicking the open island goes back to it")

	# Another child takes over, and gets a place of their own.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _to_islands()
	main.panel.me_pressed.emit()
	await _shoot("players-one")
	await _click(_icon("plus") if _icon("plus") else _cards()[-1])
	await _new_player("LEO", 1)
	_check(_playing() and main.profiles.current_name() == "Leo", "Leo plays now")
	main._select(3)
	main.player.position += Vector3(5, 6, 5)
	var anna: String = main.profiles.players[0]["id"]
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main.panel.me_pressed.emit()
	await _shoot("players")
	await _click(_cards()[0])
	_check(main.profiles.current_id == anna and main.player.position.distance_to(anna_at) < 0.6, "Anna is back in her place")
	_check(Blocks.PALETTE[main.selected] == Blocks.YELLOW, "with her block")

	# Five more islands, then a seventh.
	for i in 5:
		await _to_islands()
		var landscape: String = Landscapes.ALL[(i + 1) % Landscapes.ALL.size()]
		await _new_island(landscape)
		await _until(func(): return _playing() and main.home_open, "island %d" % (i + 2))
		_check(main.meta["landscape"] == landscape, "island %d: %s" % [i + 2, landscape])
		await _shoot("island-" + landscape)
		if landscape == Landscapes.PLAIN:
			await _calm_island()
		elif landscape == Landscapes.RACE_TRACK:
			await _race()
	_check(main.saves.list_islands().size() == 6, "six islands")
	var open_now: String = main.world_name
	await _to_islands()
	await _shoot("six-islands")
	await _click(_icon("plus"))
	_check(main.panel.mode() == "which_goes", "the seventh asks which one goes")
	_check(said.last_said == Words.t("Which island should go away to make room?"), "and says so")
	await _shoot("which-goes")
	await _click(_cards()[5])
	_check(main.panel.mode() == "which_goes", "the open island cannot be chosen")
	await _click(_cards()[0])
	_check(main.panel.mode() == "really", "the chosen one is shown large")
	await _shoot("really")
	var tick: HoldButton = main.panel._page.find_children("*", "HoldButton", true, false)[0]
	await _click(tick)
	await _frames(30)
	_check(main.panel.mode() == "really" and main.saves.world_exists(first), "a quick click deletes nothing")
	await _click(_icon("close"))
	_check(main.panel.mode() == "islands" and main.saves.list_islands().size() == 6, "the red cross goes back")
	await _click(_icon("plus"))
	await _click(_cards()[0])
	tick = main.panel._page.find_children("*", "HoldButton", true, false)[0]
	_mouse(root.get_final_transform() * tick.get_global_rect().get_center(), true)
	await create_timer(1.2).timeout
	await _shoot("holding")
	_check(main.saves.world_exists(first), "not yet after one second")
	await _until(func(): return main.panel.mode() == "landscapes", "the choice of the seventh island")
	_mouse(Vector2.ZERO, false)
	await _click(_named(Landscapes.SNOW))
	await _until(func(): return _playing() and main.world_name != open_now, "the seventh island")
	_check(not main.saves.world_exists(first) and main.saves.list_islands().size() == 6, "holding lets it go")
	var bin: Array = main.saves.list_recycled()
	_check(bin.size() == 1 and bin[0]["name"] == first, "it is in the recycle bin")
	main.saves.recycle(main.saves.list_islands()[0]["name"])
	_check(main.saves.restore_recycled(bin[0]["folder"]) == OK, "and can come back")
	await _to_islands()
	await _click(_cards()[0])
	await _until(func(): return _playing() and main.world_name == first, "the restored island")
	_check(main.world.checksum() == built, "with everything that was built")
	_check(main.player.position.distance_to(anna_at) < 0.6, "and Anna where she was")

	# Pages for grown-ups.
	main.store.set_pin("1234")
	main.panel.me_pressed.emit()
	await _click(_with_picture(TogetherPanel.ICONS["pencil"], _cards()[1]))
	await _shoot("name-edit")
	await _click(_icon("bin"))
	_check(main.panel.mode() == "pin", "the bin next to a name asks for the PIN")
	for d in "1234":
		await _press_key(OS.find_keycode_from_string(d))
	_check(main.panel.mode() == "remove", "and then whether to remove the player")
	await _click(_button_named(Words.t("Keep")))
	_check(main.panel.mode() == "players" and main.profiles.players.size() == 2, "Keep keeps the player")
	await _click(_with_picture(TogetherPanel.ICONS["pencil"], _cards()[1]))
	await _click(_icon("yes"))
	await _shoot("faces")
	await _click(_icon("lock"))
	for d in "1234":
		await _press_key(OS.find_keycode_from_string(d))
	_check(main.panel.mode() == "settings", "the PIN opens a player's settings")
	var leo: String = main.profiles.players[1]["id"]
	main.panel.age_chosen.emit(leo, "big")
	_check(main.profiles.age_of(leo) == "big", "older child")
	_check(not main.profiles.copies_colours(leo), "colours are free at first")
	await _click(_button_named(Words.t("Follow the leader")))
	_check(main.profiles.copies_colours(leo), "a grown-up can ask to copy the colours")
	await _shoot("settings")
	main.panel.show_remove(leo)
	await _shoot("remove")
	await _click(_button_named(Words.t("Remove")))
	_check(main.profiles.players.size() == 1 and main.panel.mode() == "players", "Leo is off the list")
	await _click(_icon("close"))
	_check(_playing(), "back to the game")
	await _play_challenges()
	await _play_basket()
	main.panel.islands.show_leave([1, 2], {1: main.color_of(1), 2: main.color_of(2)})
	await _shoot("leave")
	main._hide_panel()
	await _play_parents()
	main.panel.show_code_page(PackedStringArray(["192.168.1.20"]))
	main.panel.set_code("123456", 90)
	await _shoot("grown-ups")
	main.panel.show_photo("", true)
	main.panel.toast("close", Words.t("The two PCs have different versions of the game. Update the older one."))
	await _shoot("photo")
	main.panel.show_pin(true)
	await _shoot("pin")
	main._hide_panel()
	main._toggle_help()
	await _shoot("help")
	main._toggle_help()
	main._show_islands()
	print("MENU RESULT: ", "FAIL" if failed else "PASS")
	if failed:
		quit(1)
	else:
		await _click(_icon("stop"))  # the last button: it saves and closes the game
