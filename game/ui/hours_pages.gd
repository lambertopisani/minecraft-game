class_name HoursPages
extends RefCounted
## Two pages for grown-ups: at what times one child may play, as a week with a column for each
## day, and one time of that week. SettingsPages opens them from the page about play time.

const COLUMN := 160
const CHIP := Vector2(152, 52)

var all: SettingsPages
var panel: TogetherPanel
var main: Node
var pages: ParentPages

var _id := ""
var _shown := 0
var _status: Label
var _old := []  # [from, to] of the time that is being changed, [] for a new one
var _old_days := []
var _from := 0
var _to := 0
var _days := []


func _init(p_all: SettingsPages) -> void:
	all = p_all
	panel = all.panel
	main = all.main
	pages = all.pages


static func day_name(day: int, in_a_sentence := false) -> String:
	var name: String = [Words.t("Monday"), Words.t("Tuesday"), Words.t("Wednesday"), Words.t("Thursday"), Words.t("Friday"),
		Words.t("Saturday"), Words.t("Sunday")][day]
	return name.to_lower() if in_a_sentence and Words.language == "es" else name


func _hours() -> PlayHours:
	return main.profiles.hours_of(_id)


## What the button on the page about play time says.
func short(id: String) -> String:
	var h: PlayHours = main.profiles.hours_of(id)
	match _today_choice(h):
		"open": return Words.t("All day\ntoday")
		"closed": return Words.t("Not\ntoday")
	return Words.t("Hours:\non") if h.on else Words.t("Hours:\noff")


func _today_choice(h: PlayHours) -> String:
	var at: float = main.desk.clock.call()
	if h.open_until >= PlayHours.midnight(at, main.desk.zone.call()):
		return "open"
	return "closed" if h.closed_until > at else "week"


# ---------- the week ----------

func show_week(id: String) -> void:
	_id = id
	_shown = _looks()
	var h := _hours()
	panel._new_page("hours", "", ParentPages.PAGE)
	pages._back(all.show_play_time)
	var face := panel._icon(pages._face(main.profiles.player(id)), 72)
	face.position = Vector2(130, 28)
	panel._page.add_child(face)
	panel._text(Words.t("When %s may play") % main.profiles.name_of(id), 34, Vector2(216, 40), Vector2(830, 50), HORIZONTAL_ALIGNMENT_LEFT)
	_row(116, Words.t("Every week"), [
		["Any", Words.t("At any time"), not h.on, _switch.bind(false)],
		["Times", Words.t("Only at these times"), h.on, _switch.bind(true)]], 270)
	var today := _today_choice(h)
	_row(202, Words.t("Only today"), [
		["Week", Words.t("Like every week"), today == "week", _decide.bind("week")],
		["Open", Words.t("All day"), today == "open", _decide.bind("open")],
		["Closed", Words.t("Not today"), today == "closed", _decide.bind("closed")]], 202)
	_status = panel._text("", 20, Vector2(812, 202), Vector2(350, 80), HORIZONTAL_ALIGNMENT_LEFT)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel._text(Words.t("The minutes a day still count."), 20, Vector2(812, 116), Vector2(350, 80), HORIZONTAL_ALIGNMENT_LEFT).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var now := PlayHours.weekday(main.desk.clock.call(), main.desk.zone.call())
	for d in 7:
		var x := 44 + COLUMN * d
		if d == now:
			var mark := Panel.new()
			mark.add_theme_stylebox_override("panel", panel._box(Color("fff3c4"), 14))
			mark.position = Vector2(x - 4, 294)
			mark.size = Vector2(CHIP.x + 8, 346)
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel._page.add_child(mark)
		panel._page.add_child(panel._name_label(day_name(d), Vector2(x, 298), Vector2(CHIP.x, 34)))
		var y := 338
		for one in h.week[d]:
			var chip := panel._text_button("%s–%s" % [PlayHours.clock(one[0]), PlayHours.clock(one[1])], CHIP, _change.bind(one))
			chip.name = "Time_%d_%d" % [d, one[0]]
			chip.position = Vector2(x, y)
			chip.add_theme_font_size_override("font_size", 20)
			chip.add_theme_stylebox_override("normal", panel._box(Color("bfe8c8") if h.on else Color("e3e6ec"), 14, TogetherPanel.INK, 3))
			panel._page.add_child(chip)
			y += 58
		if h.on and h.week[d].is_empty():
			panel._text(Words.t("No playing"), 19, Vector2(x, y), Vector2(CHIP.x, 40))
			y += 46
		if h.week[d].size() < PlayHours.MAX_A_DAY:
			var plus := panel._text_button("+", CHIP, _add.bind(d))
			plus.name = "Add_%d" % d
			plus.position = Vector2(x, y)
			plus.add_theme_font_size_override("font_size", 30)
			panel._page.add_child(plus)
	_show_status()


func _row(y: float, title: String, choices: Array, wide: float) -> void:
	panel._text(title, 24, Vector2(44, y), Vector2(140, 80), HORIZONTAL_ALIGNMENT_LEFT).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for i in choices.size():
		var c: Array = choices[i]
		var b := panel._text_button(c[1], Vector2(wide, 80), c[3])
		b.name = c[0]
		b.position = Vector2(186 + (wide + 8) * i, y)
		b.add_theme_font_size_override("font_size", 22)
		if c[2]:
			b.add_theme_stylebox_override("normal", panel._box(Color("ffd93d"), 18, TogetherPanel.INK, 4))
		panel._page.add_child(b)


func _show_status() -> void:
	var at: float = main.desk.clock.call()
	var zone: int = main.desk.zone.call()
	var left := _hours().left(at, zone)
	if left < 0.0:
		_status.text = Words.t("Now: may play")
	elif left > 0.0:
		_status.text = Words.t("Now: may play until %s") % _moment(at + left, at, zone)
	else:
		var start := _hours().next_start(at, zone)
		_status.text = Words.t("Now: may not play") if start < 0.0 else Words.t("Now: may not play until %s") % _moment(start, at, zone)


## A time of today, or with the day.
func _moment(t: float, at: float, zone: int) -> String:
	var clock := PlayHours.clock(int(fposmod(t + zone, 86400.0)) / 60)
	if t == PlayHours.midnight(at, zone):
		return "24:00"
	return clock if t < PlayHours.midnight(at, zone) else "%s %s" % [day_name(PlayHours.weekday(t, zone), true), clock]


func look() -> void:
	if panel.mode() != "hours":
		return
	if main.profiles.player(_id).is_empty():
		all.show_play_time()
	elif _looks() != _shown:
		show_week(_id)  # another PC, or the next day
	else:
		_show_status()


func _looks() -> int:
	return hash([_hours().to_array(), _today_choice(_hours()), main.profiles.name_of(_id),
		PlayHours.weekday(main.desk.clock.call(), main.desk.zone.call())])


func _keep() -> void:
	main.profiles.save()
	all.tell_all()
	show_week(_id)


func _switch(on: bool) -> void:
	if on and _hours().week.all(func(day): return day.is_empty()):
		_add(PlayHours.weekday(main.desk.clock.call(), main.desk.zone.call()))
		return
	_hours().switch(on)
	_keep()


func _decide(what: String) -> void:
	var midnight := PlayHours.midnight(main.desk.clock.call(), main.desk.zone.call())
	_hours().decide(midnight if what == "open" else 0, midnight if what == "closed" else 0)
	_keep()


# ---------- one time ----------

func _add(day: int) -> void:
	var week := _hours().week
	_old = []
	_old_days = []
	# The first time is for the whole week, or the other days would be without any at once.
	_days = range(7) if week.all(func(d): return d.is_empty()) else [day]
	_from = 16 * 60
	_to = 18 * 60
	if not week[day].is_empty():
		_from = mini(week[day][-1][1] + 60, PlayHours.DAY - 60)
		_to = _from + 60
	_show_time()


func _change(one: Array) -> void:
	_old = one.duplicate()
	_old_days = PlayHours.days_with(_hours().week, one[0], one[1])
	_days = _old_days.duplicate()
	_from = one[0]
	_to = one[1]
	_show_time()


func _show_time() -> void:
	panel._new_page("hours_time", Words.t("Add a time") if _old.is_empty() else Words.t("Change this time"), ParentPages.PAGE)
	pages._back(show_week.bind(_id))
	for row in [["From", Words.t("From"), _from, 130], ["To", Words.t("Until"), _to, 236]]:
		panel._text(row[1], 28, Vector2(150, row[3]), Vector2(170, 86), HORIZONTAL_ALIGNMENT_LEFT).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		for step in [[-60, "-1 h", 330], [-PlayHours.STEP, "-15", 460], [PlayHours.STEP, "+15", 790], [60, "+1 h", 920]]:
			var b := panel._text_button(step[1], Vector2(120, 86), _move.bind(row[0], step[0]))
			b.name = "%s_%d" % [row[0], step[0]]
			b.position = Vector2(step[2], row[3])
			panel._page.add_child(b)
		panel._text(PlayHours.clock(row[2]), 50, Vector2(590, row[3]), Vector2(190, 86)).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel._text(Words.t("On the yellow days. Click a day to add it or leave it out."), 22, Vector2(60, 346), Vector2(1080, 34))
	for d in 7:
		var b := panel._text_button(day_name(d), Vector2(152, 84), _on_day.bind(d))
		b.name = "Day_%d" % d
		b.position = Vector2(44 + COLUMN * d, 390)
		b.add_theme_font_size_override("font_size", 22)
		if d in _days:
			b.add_theme_stylebox_override("normal", panel._box(Color("ffd93d"), 18, TogetherPanel.INK, 4))
		panel._page.add_child(b)
	if not _old.is_empty():
		var remove := panel._text_button(Words.t("Remove this time"), Vector2(330, 96), _remove)
		remove.name = "Remove"
		remove.position = Vector2(190, 516)
		panel._page.add_child(remove)
	var save := panel._text_button(Words.t("Save"), Vector2(330, 96), _save)
	save.name = "Save"
	save.position = Vector2(680 if not _old.is_empty() else 435, 516)
	save.add_theme_stylebox_override("normal", panel._box(Color("bfe8c8"), 18, TogetherPanel.INK, 4))
	panel._page.add_child(save)


## The end moves along with the beginning, so the time stays as long as it is.
func _move(which: String, step: int) -> void:
	if which == "From":
		var long := _to - _from
		_from = clampi(_from + step, 0, PlayHours.DAY - long)
		_to = _from + long
	else:
		_to = clampi(_to + step, PlayHours.STEP, PlayHours.DAY)
		_from = mini(_from, _to - PlayHours.STEP)
	_show_time()


func _on_day(day: int) -> void:
	if day in _days:
		_days.erase(day)
	else:
		_days.append(day)
	_show_time()


func _save() -> void:
	if _days.is_empty():
		panel.toast("close", Words.t("Choose at least one day."))
		return
	var week := _hours().week
	if not _old.is_empty():
		week = PlayHours.without_time(week, _old_days, _old[0], _old[1])
	var changed = PlayHours.with_time(week, _days, _from, _to)
	if changed == null:
		panel.toast("close", Words.t("A day can have four times at most."))
		return
	_hours().set_week(changed)
	_keep()


func _remove() -> void:
	_hours().set_week(PlayHours.without_time(_hours().week, _days, _old[0], _old[1]))
	_keep()
