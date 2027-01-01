class_name SettingsPages
extends RefCounted
## Two pages for grown-ups that are about all linked PCs: the settings of the game,
## and one button to stop play everywhere. ParentPages opens them.

const CARD := Vector2(170, 200)
const MOST_TODAY := 7  # children in one line
const ASK_EVERY := 10000  # milliseconds, for the minutes on the other PCs

var panel: TogetherPanel
var main: Node
var pages: ParentPages
var hours: HoursPages

var _off := {}  # PCs that a grown-up left out
var _answers := {}  # device id -> "wait", "ok", "pin", "pin_wait" or "none"
var _order := ""  # "pause", "end" or "resume"
var _shown := 0
var _today := {}  # player -> the words with today's minutes
var _list: ScrollContainer
var _next_ask := 0  # milliseconds


func _init(p_pages: ParentPages) -> void:
	pages = p_pages
	panel = pages.panel
	main = pages.main
	hours = HoursPages.new(self)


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
	var again := panel.mode() == "play_time"  # stay where the list was
	var at := _list.scroll_vertical if again else 0
	if not again:
		_next_ask = 0
	_shown = _limits()
	_today.clear()
	panel._new_page("play_time", Words.t("Play time a day"), ParentPages.PAGE)
	pages._back(show_settings)
	panel._text(Words.t("Minutes a day for each child, on all linked PCs together. Two minutes before the end they see a clock. Hours: at what times of the day they may play."), 21,
		Vector2(60, 100), Vector2(1080, 60))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	_list = pages._scroll(Rect2(40, 172, 1120, 456))
	_list.add_child(list)
	var twins: Array = main.profiles.twins()
	if not twins.is_empty():
		list.add_child(_twins_row(twins))
	for p in main.profiles.players:
		var time: PlayTime = main.profiles.time_of(p["id"])
		var row := Control.new()
		row.custom_minimum_size = Vector2(1090, 88)
		list.add_child(row)
		var face := panel._icon(pages._face(p), 72)
		face.position = Vector2(4, 4)
		row.add_child(face)
		pages._words(row, p["name"], 26, Vector2(90, 4), Vector2(230, 38))
		_today[p["id"]] = pages._words(row, "", 18, Vector2(90, 38), Vector2(230, 50))
		for i in PlayTime.LIMITS.size():
			var minutes := PlayTime.LIMITS[i]
			var b := panel._text_button(Words.t("Off") if minutes == 0 else str(minutes), Vector2(84, 80), _limit.bind(p["id"], minutes))
			b.name = "%s_%d" % [p["id"], minutes]
			b.position = Vector2(326 + 90 * i, 4)
			if minutes == time.limit:
				b.add_theme_stylebox_override("normal", panel._box(Color("ffd93d"), 18, TogetherPanel.INK, 4))
			row.add_child(b)
		var when := panel._text_button(hours.short(p["id"]), Vector2(130, 80), hours.show_week.bind(p["id"]))
		when.name = "Hours_" + p["id"]
		when.position = Vector2(960, 4)
		when.add_theme_font_size_override("font_size", 20)
		if hours.short(p["id"]) != Words.t("Hours:\noff"):
			when.add_theme_stylebox_override("normal", panel._box(Color("ffd93d"), 18, TogetherPanel.INK, 4))
		row.add_child(when)
	_show_minutes()
	if at > 0:
		_list.set_deferred("scroll_vertical", at)


func _show_minutes() -> void:
	for id in _today:
		_today[id].text = minutes_of(id) if panel.mode() == "play_time" else short_minutes_of(id)


func minutes_of(id: String) -> String:
	var time: PlayTime = main.profiles.time_of(id)
	var played := time.used(PlayTime.today()) / 60
	var left := time.left(PlayTime.today())
	if left < 0:
		return Words.t("Played today: %d min") % played
	return Words.t("Played today: %d min\nStill left: %d min") % [played, ceili(left / 60.0)]


## What needs another page when it changes. The minutes only need other words.
func _limits() -> int:
	return hash(main.profiles.players.map(func(p): return [p["id"], p["name"], p["picture"], p["photo"], main.profiles.time_of(p["id"]).limit, hours.short(p["id"])]))


func _twins_row(twins: Array) -> Control:
	var row := Panel.new()
	row.custom_minimum_size = Vector2(1090, 96)
	row.add_theme_stylebox_override("panel", panel._box(Color("fff3c4"), 18, TogetherPanel.INK, 3))
	pages._words(row, Words.t("%s is on the list twice, each with their own minutes and limit. Is it the same child?") % main.profiles.name_of(twins[0]), 23,
		Vector2(24, 8), Vector2(760, 80)).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var b := panel._text_button(Words.t("Make it one"), Vector2(270, 80), _ask_join.bind(twins))
	b.name = "Twins"
	b.position = Vector2(808, 8)
	row.add_child(b)
	return row


func _ask_join(twins: Array) -> void:
	panel._new_page("join", Words.t("Make one player of these two?"))
	for i in 2:
		var x := TogetherPanel.PAGE.x / 2 - 220 + 240 * i
		var p: Dictionary = main.profiles.player(twins[i])
		if p.is_empty():
			show_play_time()  # another PC was faster
			return
		var face := panel._icon(pages._face(p), 130)
		face.position = Vector2(x + 35, 100)
		panel._page.add_child(face)
		panel._page.add_child(panel._name_label(p["name"], Vector2(x, 236), Vector2(200, 40)))
	panel._text(Words.t("Points and today's minutes are added up, and the lower limit stays. Also on the linked PCs, when they next meet. This cannot be undone."), 22,
		Vector2(120, 290), Vector2(800, 90))
	var no := panel._text_button(Words.t("Keep both"), Vector2(240, 90), show_play_time)
	no.position = Vector2(260, 400)
	panel._page.add_child(no)
	var yes := panel._text_button(Words.t("Make it one"), Vector2(270, 90), _join.bind(twins))
	yes.name = "Yes"
	yes.position = Vector2(525, 400)
	panel._page.add_child(yes)


func _join(twins: Array) -> void:
	main.profiles.join(twins[0], twins[1])
	main._on_players_changed()
	main._share_players()
	main.sharing.spread()
	show_play_time()


func _limit(id: String, minutes: int) -> void:
	main.profiles.set_limit(id, minutes)
	tell_all()
	show_play_time()


func tell_all() -> void:
	main._share_players()
	main.sharing.spread()


## The time of the child here is up, and a grown-up typed the PIN.
func show_more() -> void:
	panel._new_page("more", Words.t("How many more minutes?"))
	var me: Dictionary = main.profiles.player(main.profiles.current_id)
	var face := panel._icon(pages._face(me), 110)
	face.position = Vector2(200, 110)
	panel._page.add_child(face)
	panel._text(me["name"] + "\n" + minutes_of(me["id"]), 24, Vector2(330, 108), Vector2(560, 116), HORIZONTAL_ALIGNMENT_LEFT)
	for i in PlayTime.MORE.size():
		var b := panel._text_button(str(PlayTime.MORE[i]), Vector2(160, 130), main.desk.more_time.bind(PlayTime.MORE[i]))
		b.name = "More_%d" % PlayTime.MORE[i]
		b.add_theme_font_size_override("font_size", 44)
		b.position = Vector2(84 + 178 * i, 260)
		panel._page.add_child(b)
	panel._text(Words.t("They count from now, also after the hours of today. Two minutes before the end the clock comes again."), 22,
		Vector2(120, 424), Vector2(800, 70))


# ---------- today's minutes in the menu for grown-ups ----------

## A line with what each child played today. Clicking it opens the page about play time.
func add_today(area: Rect2) -> void:
	_today.clear()
	_next_ask = 0
	var all: Array = main.profiles.players.duplicate()
	if all.is_empty():
		return
	var line := panel._card_button(Color.WHITE, func(): main._ask_pin("play_time"))
	line.name = "Today"
	line.custom_minimum_size = area.size
	line.position = area.position
	panel._page.add_child(line)
	if all.size() > MOST_TODAY:  # those who played
		all.sort_custom(func(a, b): return main.profiles.time_of(a["id"]).used(PlayTime.today()) > main.profiles.time_of(b["id"]).used(PlayTime.today()))
		all = all.slice(0, MOST_TODAY)
	var wide := area.size.x / maxi(all.size(), 4)
	for i in all.size():
		var face := panel._icon(pages._face(all[i]), 48)
		face.position = Vector2(wide * i + 12, 8)
		line.add_child(face)
		pages._words(line, all[i]["name"], 18, Vector2(wide * i + 68, 5), Vector2(wide - 70, 26))
		_today[all[i]["id"]] = pages._words(line, "", 19, Vector2(wide * i + 68, 30), Vector2(wide - 70, 28))
	_show_minutes()


## Like "25 of 45 min".
func short_minutes_of(id: String) -> String:
	var time: PlayTime = main.profiles.time_of(id)
	var used := time.used(PlayTime.today())
	var left := time.left(PlayTime.today())
	return Words.t("%d min today") % (used / 60) if left < 0 else Words.t("%d of %d min") % [used / 60, ceili((used + left) / 60.0)]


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
	hours.look()
	if panel.mode() in ["play_time", "adults"]:
		if panel.mode() == "play_time" and _limits() != _shown:
			show_play_time()
		_show_minutes()
		if Time.get_ticks_msec() >= _next_ask:
			_next_ask = Time.get_ticks_msec() + ASK_EVERY
			main.sharing.spread()  # a visit there also brings their minutes here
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
