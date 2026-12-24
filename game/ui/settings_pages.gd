class_name SettingsPages
extends RefCounted
## Two pages for grown-ups that are about all linked PCs: the settings of the game,
## and one button to stop play everywhere. ParentPages opens them.

const CARD := Vector2(170, 200)

var panel: TogetherPanel
var main: Node
var pages: ParentPages

var _off := {}  # PCs that a grown-up left out
var _answers := {}  # device id -> "wait", "ok", "pin", "pin_wait" or "none"
var _order := ""  # "pause", "end" or "resume"
var _shown := 0


func _init(p_pages: ParentPages) -> void:
	pages = p_pages
	panel = pages.panel
	main = pages.main


# ---------- the settings ----------

func show_settings() -> void:
	panel._new_page("game_settings", Words.t("Settings of the game"), ParentPages.PAGE)
	pages._back(pages.show_menu)
	var rows := [
		["speed", Words.t("Speed of the race cars"), [Words.t("Calm"), Words.t("Fast"), Words.t("Very fast")]],
		["laps", Words.t("Laps in a race"), ["1", "3", "5"]],
		["points", Words.t("Points for a challenge"), [Words.t("By age"), Words.t("The same for all")]],
		["night", Words.t("Night on the islands"), [Words.t("Yes"), Words.t("Always day")]],
	]
	var y := 118
	panel._text(Words.t("Play time a day"), 27, Vector2(60, y + 16), Vector2(430, 44), HORIZONTAL_ALIGNMENT_LEFT)
	var time := panel._text_button(Words.t("Choose for each child"), Vector2(654, 80), show_play_time)
	time.name = "PlayTime"
	time.position = Vector2(500, y)
	panel._page.add_child(time)
	y += 90
	for row in rows:
		var name: String = row[0]
		panel._text(row[1], 27, Vector2(60, y + 16), Vector2(430, 44), HORIZONTAL_ALIGNMENT_LEFT)
		for i in row[2].size():
			var b := panel._text_button(row[2][i], Vector2(210, 80), _choose.bind(name, i))
			b.name = "%s_%d" % [name, i]
			b.position = Vector2(500 + 222 * i, y)
			if i == main.profiles.settings.index(name):
				b.add_theme_stylebox_override("normal", panel._box(Color("ffd93d"), 18, TogetherPanel.INK, 4))
			panel._page.add_child(b)
		y += 90
	panel._text(Words.t("By age: some challenges give the younger child more. The settings also go to the linked PCs, as soon as they meet."), 21,
		Vector2(60, y + 4), Vector2(1080, 60), HORIZONTAL_ALIGNMENT_LEFT)


func _choose(name: String, which: int) -> void:
	main.profiles.settings.choose(name, which)
	main.profiles.save()
	main._share_players()
	main.sharing.spread()
	show_settings()


# ---------- play time ----------

func show_play_time() -> void:
	panel._new_page("play_time", Words.t("Play time a day"), ParentPages.PAGE)
	pages._back(show_settings)
	panel._text(Words.t("Minutes a day for each child, on all linked PCs together. Two minutes before the end they see a clock. With the lock and the PIN you give 15 more."), 21,
		Vector2(60, 100), Vector2(1080, 60))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	pages._scroll(Rect2(40, 172, 1120, 456)).add_child(list)
	for p in main.profiles.players:
		var time: PlayTime = main.profiles.time_of(p["id"])
		var row := Control.new()
		row.custom_minimum_size = Vector2(1090, 88)
		list.add_child(row)
		var face := panel._icon(pages._face(p), 72)
		face.position = Vector2(4, 4)
		row.add_child(face)
		pages._words(row, p["name"], 26, Vector2(90, 4), Vector2(230, 38))
		pages._words(row, Words.t("Today: %d min") % (time.used(PlayTime.today()) / 60), 20, Vector2(90, 42), Vector2(230, 32))
		for i in PlayTime.LIMITS.size():
			var minutes := PlayTime.LIMITS[i]
			var b := panel._text_button(Words.t("Off") if minutes == 0 else str(minutes), Vector2(100, 80), _limit.bind(p["id"], minutes))
			b.name = "%s_%d" % [p["id"], minutes]
			b.position = Vector2(326 + 109 * i, 4)
			if minutes == time.limit:
				b.add_theme_stylebox_override("normal", panel._box(Color("ffd93d"), 18, TogetherPanel.INK, 4))
			row.add_child(b)


func _limit(id: String, minutes: int) -> void:
	main.profiles.set_limit(id, minutes)
	main._share_players()
	main.sharing.spread()
	show_play_time()


# ---------- all PCs at once ----------

func open_all() -> void:
	_off = {main.store.device_id: true}  # a grown-up may want to go on here
	_answers = {}
	_order = ""
	show_all()


func show_all() -> void:
	_shown = _looks()
	panel._new_page("all_pcs", Words.t("Stop play on all PCs"), ParentPages.PAGE)
	pages._back(pages.show_menu)
	panel._text(Words.t("Yellow PCs take part. Click one to leave it out."), 21, Vector2(60, 100), Vector2(1080, 32))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	var scroll := pages._scroll(Rect2(40, 142, 1120, 214))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.add_child(box)
	for id in [main.store.device_id] + main.store.linked_pcs():
		box.add_child(_pc(id))
	var choices := [
		["Pause", "sleep", Words.t("Pause in 2 minutes"), Words.t("The children see a clock. Then the island sleeps until you wake it up."), "pause"],
		["End", "stop", Words.t("End in 2 minutes"), Words.t("The children see a clock. Then the game saves and closes."), "end"],
		["Resume", "yes", Words.t("Go on playing"), Words.t("The children can play again at once."), "resume"],
	]
	for i in choices.size():
		var c: Array = choices[i]
		var b := panel._card_button(Color.WHITE, _ask.bind(c[4]))
		b.name = c[0]
		b.custom_minimum_size = Vector2(360, 250)
		b.position = Vector2(40 + 380 * i, 380)
		panel._page.add_child(b)
		var icon := panel._icon(TogetherPanel.ICONS[c[1]], 92)
		icon.position = Vector2(134, 12)
		b.add_child(icon)
		b.add_child(panel._name_label(c[2], Vector2(8, 110), Vector2(344, 40)))
		pages._words(b, c[3], 20, Vector2(20, 154), Vector2(320, 88)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _pc(id: String) -> Button:
	var me: bool = id == main.store.device_id
	var here := _is_here(id)
	var taking_part: bool = here and not _off.has(id)
	var b := panel._card_button(Color("ffd93d") if taking_part else Color.WHITE, _on_pc.bind(id))
	b.name = "PC_" + id
	b.custom_minimum_size = CARD
	var badge := panel._badge(id, 96)
	badge.position = Vector2(37, 8)
	badge.modulate.a = 1.0 if here else 0.35
	b.add_child(badge)
	b.add_child(panel._name_label(Words.t("This PC") if me else str(main.store.note(id, "name", "")), Vector2(5, 104), Vector2(160, 36)))
	var words: String = {"wait": "...", "ok": Words.t("Done"), "pin": Words.t("Other PIN: click"), "pin_wait": Words.t("Wait half a minute"),
		"none": Words.t("No answer")}.get(_answers.get(id, ""), "" if here else Words.t("Game not open"))
	var l := pages._words(b, words, 18, Vector2(8, 142), Vector2(154, 52))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


func _is_here(id: String) -> bool:
	return id == main.store.device_id or main.sharing.finder.found.has(id)


## Something about the PCs that the page shows has changed.
func look() -> void:
	if panel.mode() == "all_pcs" and _looks() != _shown:
		show_all()


func _looks() -> int:
	var ids: Array = main.store.linked_pcs()
	return hash([ids, ids.map(_is_here), _off, _answers])


func _on_pc(id: String) -> void:
	if _answers.get(id) == "pin":  # this one has a PIN of its own
		panel._keypad("remote_pin", Words.t("Type the PIN of that PC"), 4, true, func(pin): _send([id], pin))
		pages._back(show_all)
		return
	if not _off.erase(id):
		_off[id] = true
	show_all()


func _ask(order: String) -> void:
	_order = order
	main._ask_pin("all_pcs")


## The PIN of this PC was right. Most families have the same one everywhere.
func on_pin(pin: String) -> void:
	_answers = {}
	_send(([main.store.device_id] + main.store.linked_pcs()).filter(func(id): return _is_here(id) and not _off.has(id)), pin)


func _send(ids: Array, pin: String) -> void:
	for id in ids:
		_answers[id] = "wait"
	show_all()
	for id in ids:
		if id == main.store.device_id:
			_on_answer(main.desk.order(_order, pin), id)
		else:
			main.sharing.send_order(id, _order, pin, _on_answer.bind(id))


func _on_answer(answer: String, id: String) -> void:
	_answers[id] = answer
	if _answers.values().has("wait"):
		look()
		return
	look()
	if _answers.values().all(func(a): return a == "ok"):
		panel.toast("yes", Words.t("Done on every PC you chose."))
	else:
		panel.toast("lock" if _answers.values().has("pin") else "wifi", Words.t("Not every PC did it. Look under its picture."), 8.0)
