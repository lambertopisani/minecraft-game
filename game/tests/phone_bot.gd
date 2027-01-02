extends SceneTree
## One copy of the game for tools/phone_test.py: links the phone page through the pages for grown-ups, plays,
## and goes on when the NAS is gone.
##
##   godot --headless --path game -s res://tests/phone_bot.gd -- --data=<folder> --name=Anna --nas=127.0.0.1:24685 --code=123456
##
## It waits for files in the data folder, which the test makes: "off" once the NAS is off, "on" once it is back.

var main: Node
var failed := 0


func _initialize() -> void:
	Engine.max_fps = 60
	RenderingServer.render_loop_enabled = false
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_go()


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failed += 1


func _until(done: Callable, what: String, seconds := 30.0) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not done.call():
		if Time.get_ticks_msec() > end:
			_check(false, "waited too long: " + what)
			return
		await process_frame
	_check(true, what)


func _press(name: String) -> void:
	var b: Button = main.panel._page.find_child(name, true, false)
	_check(b != null, "there is a button " + name)
	if b:
		b.pressed.emit()
	await process_frame


func _type(digits: String) -> void:
	for d in digits:
		main.panel._press_digit(d)


func _there(file: String) -> bool:
	return FileAccess.file_exists(main._arg_value("--data=") + "/" + file)


func _go() -> void:
	while not main._ready_to_play:
		await process_frame
	var phone: PhoneLink = main.phone
	phone.every = 0.3
	phone.every_lost = 0.3
	var me: String = main.profiles.current_id
	main.profiles.set_limit(me, 45)
	main.profiles.played(me, 25 * 60)
	_check(not phone.is_linked() and phone._ask.is_empty(), "nothing is sent before it is linked")
	main.panel.parents.show_menu()
	await _press("Phone")
	_type("4821")  # the PIN is chosen now
	_check(main.panel.mode() == "phone", "the PIN opens the page")
	var address: LineEdit = main.panel._page.find_child("Address", true, false)
	address.text = "what is this?"
	await _press("Next")
	_check(main.panel.mode() == "phone", "that is no address")
	address.text = "http://" + main._arg_value("--nas=") + "/"
	await _press("Next")
	var code: String = main._arg_value("--code=")
	_type("000000" if code != "000000" else "000001")
	await _until(func(): return phone._ask.is_empty(), "a wrong code is answered")
	_check(main.panel.mode() == "phone_code" and not phone.is_linked(), "and changes nothing")
	_type(code)
	await _until(func(): return phone.state == "ok", "the right code links it, and the NAS answers a report")
	_check(main.panel.mode() == "phone" and main.panel._page.find_child("Stop", true, false) != null, "the page says so")
	var again := ProfileService.new(main._arg_value("--data="))
	_check(again.settings.phone == main.profiles.settings.phone and again.settings.phone[1].length() == 64, "it is kept")
	main._close_panel()
	main.desk._last_input = Time.get_ticks_msec()
	_check(main.desk.doing() == "playing", "Anna plays")
	await _until(func(): return _there("off"), "the test has seen it")
	await _until(func(): return phone.state == "lost", "the NAS is off")
	main.desk._last_input = Time.get_ticks_msec()
	var before: int = main.desk.uncounted() + main.profiles.time_of(me).used(PlayTime.today())
	await create_timer(3.0).timeout
	_check(main.desk.uncounted() + main.profiles.time_of(me).used(PlayTime.today()) > before and main._ready_to_play, "the game goes on, and counts")
	print("LOST")
	await _until(func(): return _there("on"), "the NAS is back")
	await _until(func(): return phone.state == "ok", "and hears from this PC again, by itself")
	main.desk.more_time(5)
	main.desk.resume()
	main.desk._finish_stop("pause")
	_check(main.desk.doing() == "paused", "a pause is told too")
	var at := phone.answered_at
	await _until(func(): return phone.answered_at > at + 1, "in the next report")
	print("PHONE RESULT: " + ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)
