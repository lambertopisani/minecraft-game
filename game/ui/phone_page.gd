class_name PhonePage
extends RefCounted
## A page for grown-ups: links the game with the phone page on the NAS, and says whether that works.
## PhoneLink does the work.

var panel: TogetherPanel
var main: Node
var pages: ParentPages
var _status: Label
var _address := ""  # as typed
var _again := false  # typing a new address although there is one


func _init(p_pages: ParentPages) -> void:
	pages = p_pages
	panel = pages.panel
	main = pages.main


## The way to this page, in the menu for grown-ups.
func add_button() -> void:
	var b := panel._text_button(Words.t("Phone page"), Vector2(250, 80), func():
		_again = false
		main._ask_pin("phone"))
	b.name = "Phone"
	b.position = Vector2(820, 24)
	panel._page.add_child(b)


func show_page() -> void:
	panel._new_page("phone", Words.t("Phone page"))
	pages._back(pages.show_menu)
	_status = null
	panel._text(Words.t("The phone page on your NAS shows today's minutes of each child, also when this PC is off."), 24,
		Vector2(70, 120), Vector2(900, 70), HORIZONTAL_ALIGNMENT_LEFT)
	if main.phone.is_linked() and not _again:
		_show_linked()
	else:
		_show_address()


func _show_address() -> void:
	panel._text(Words.t("1.  Open the phone page on your phone. The first time, it shows an address and a code.\n2.  Type the address here, then the code:"), 24,
		Vector2(70, 210), Vector2(900, 110), HORIZONTAL_ALIGNMENT_LEFT)
	panel._add_address_row()
	var row: Array = panel._page.get_children().slice(-2)
	panel._page.remove_child(row[1])
	row[1].queue_free()
	var edit: LineEdit = row[0]
	edit.name = "Address"
	edit.placeholder_text = "192.168.1.20:24685"
	edit.text = _address
	edit.position = Vector2(70, 340)
	edit.size = Vector2(560, 80)
	for c in edit.text_submitted.get_connections():
		edit.text_submitted.disconnect(c["callable"])
	edit.text_submitted.connect(_on_address)
	var next := panel._text_button(Words.t("Next"), Vector2(250, 80), func(): _on_address(edit.text))
	next.name = "Next"
	next.position = Vector2(656, 340)
	panel._page.add_child(next)
	edit.grab_focus.call_deferred()


func _on_address(text: String) -> void:
	_address = text.strip_edges()
	if PhoneLink.read_address(_address).is_empty():
		panel.toast("close", Words.t("That does not look like an address. It is like 192.168.1.20:24685."))
		return
	_ask_code()


func _ask_code() -> void:
	panel._keypad("phone_code", Words.t("Type the code from the phone page"), 6, false,
		func(code): main.phone.link(_address, code, _on_linked))
	pages._back(show_page)


func _on_linked(result: String) -> void:
	match result:
		"ok":
			_again = false
			panel.toast("yes", Words.t("Linked! The linked PCs get it from here by themselves."))
		"code":
			panel.toast("lock", Words.t("That code does not work. Look at the phone page again."))
		_:
			panel.toast("wifi", Words.t("The NAS does not answer. Check the address, and that the phone page is running on the NAS."), 8.0)
	if panel.mode() != "phone_code":
		return
	if result == "code":
		_ask_code()
	else:
		show_page()


func _show_linked() -> void:
	panel._text(Words.t("Linked with %s") % main.profiles.settings.phone[0], 30, Vector2(70, 204), Vector2(900, 44), HORIZONTAL_ALIGNMENT_LEFT)
	_status = panel._text("", 24, Vector2(70, 254), Vector2(900, 70), HORIZONTAL_ALIGNMENT_LEFT)
	panel._text(Words.t("Every PC reports the minutes while the game is open. The linked PCs know the address too, as soon as they meet."), 22,
		Vector2(70, 334), Vector2(900, 66), HORIZONTAL_ALIGNMENT_LEFT)
	var again := panel._text_button(Words.t("Link again"), Vector2(320, 80), func():
		_again = true
		_address = main.profiles.settings.phone[0]
		show_page())
	again.name = "Again"
	again.position = Vector2(70, 430)
	panel._page.add_child(again)
	var stop := panel._text_button(Words.t("Stop the phone page"), Vector2(400, 80), func():
		main.phone.unlink()
		_address = ""
		show_page())
	stop.name = "Stop"
	stop.position = Vector2(410, 430)
	panel._page.add_child(stop)
	look()


## Called all the time while a page for grown-ups is open.
func look() -> void:
	if panel.mode() != "phone" or not is_instance_valid(_status):
		return
	if not main.phone.is_linked():  # stopped on another PC
		show_page()
		return
	match main.phone.state:
		"ok":
			_status.text = Words.t("It works. The NAS answered at %s.") % PlayHours.clock(int(fposmod(main.phone.answered_at + PlayHours.ahead(), 86400.0)) / 60)
		"lost":
			_status.text = Words.t("The NAS does not answer now. The game goes on as always, and this PC keeps trying.")
		"stranger":
			_status.text = Words.t("The NAS does not know this PC any more. Link it again with a new code.")
		_:
			_status.text = Words.t("This PC is looking for the NAS...")
