class_name TogetherPanel
extends CanvasLayer
## The "play together" window, opened with the P key or the friends button.
##
## Children only need pictures: the door opens or closes their own island, and
## every other open island is a big coloured badge to click. Words appear only
## on the pages for grown-ups (PIN, pairing code, address).

signal closed
signal door_pressed
signal island_pressed(id: String)
signal go_home_pressed
signal emote_pressed(index: int)
signal pin_entered(pin: String)
signal code_entered(id: String, code: String)
signal grown_ups_pressed
signal new_code_pressed
signal address_entered(address: String)
signal stop_waiting_pressed

const ICONS := {
	"friends": preload("res://ui/together/friends.svg"), "home": preload("res://ui/together/home.svg"),
	"lock": preload("res://ui/together/lock.svg"), "door_open": preload("res://ui/together/door_open.svg"),
	"door_closed": preload("res://ui/together/door_closed.svg"), "wifi": preload("res://ui/together/wifi.svg"),
	"full": preload("res://ui/together/full.svg"), "update": preload("res://ui/together/update.svg"),
	"yes": preload("res://ui/together/yes.svg"), "close": preload("res://ui/together/close.svg"),
	"back": preload("res://ui/together/back.svg"), "sleep": preload("res://ui/together/sleep.svg"),
}
const EMOTE_ICONS: Array[Texture2D] = [
	preload("res://ui/together/wave.svg"), preload("res://ui/together/heart.svg"),
	preload("res://ui/together/come.svg"), preload("res://ui/together/look.svg"),
	preload("res://ui/together/thumb.svg"),
]
const EMOTE_KEYS: Array[String] = ["X", "C", "V", "B", "N"]
const BADGE_SHAPES: Array[Texture2D] = [
	preload("res://ui/together/badge_star.svg"), preload("res://ui/together/badge_heart.svg"),
	preload("res://ui/together/badge_moon.svg"), preload("res://ui/together/badge_fish.svg"),
	preload("res://ui/together/badge_tree.svg"), preload("res://ui/together/badge_boat.svg"),
]
const BADGE_COLORS: Array[Color] = [
	Color("ef4b4b"), Color("ff9a3c"), Color("ffd93d"), Color("4cd08a"),
	Color("35c4c4"), Color("4c8dff"), Color("a06bf0"), Color("ff8fc8"),
]
const INK := Color("1d3557")
const PAGE := Vector2(1040, 560)

var _shade: ColorRect
var _page: Panel
var _emotes: VBoxContainer
var _seats: HBoxContainer
var _toast: PanelContainer
var _toast_icon: TextureRect
var _toast_label: Label
var _toast_left := 0.0
var _waiting: ColorRect
var _waiting_icon: TextureRect
## What the keypad on screen is for: "" or a function that takes the digits.
var _keypad_done := Callable()
var _keypad_length := 0
var _digits := ""
var _digits_label: Label
var _islands_box: HFlowContainer
var _code_label: Label
var _code_note: Label
var _mode := ""


func _ready() -> void:
	layer = 2
	_shade = ColorRect.new()
	_shade.color = Color(0.05, 0.14, 0.26, 0.55)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	add_child(_shade)
	_build_emotes()
	_build_seats()
	_build_toast()
	_build_waiting()


## The same island always gets the same badge, on every PC.
static func badge_shape(id: String) -> Texture2D:
	return BADGE_SHAPES[id.substr(0, 4).hex_to_int() % BADGE_SHAPES.size()]


static func badge_color(id: String) -> Color:
	return BADGE_COLORS[id.substr(4, 4).hex_to_int() % BADGE_COLORS.size()]


func is_open() -> bool:
	return _shade.visible


func mode() -> String:
	return _mode


func close() -> void:
	_shade.visible = false
	_mode = ""
	_keypad_done = Callable()


# ---------- pages ----------

func _new_page(p_mode: String, title := "") -> void:
	if _page:
		_page.queue_free()
	_mode = p_mode
	_keypad_done = Callable()
	_islands_box = null
	_code_label = null
	_shade.visible = true
	_page = Panel.new()
	_page.add_theme_stylebox_override("panel", _box(Color("f4faff"), 36, INK, 6))
	_page.set_anchors_preset(Control.PRESET_CENTER)
	_page.offset_left = -PAGE.x / 2
	_page.offset_right = PAGE.x / 2
	_page.offset_top = -PAGE.y / 2
	_page.offset_bottom = PAGE.y / 2
	_shade.add_child(_page)
	var x := _picture_button(ICONS["close"], Vector2(84, 84), func(): closed.emit())
	x.position = Vector2(PAGE.x - 108, 24)
	_page.add_child(x)
	if title != "":
		_text(title, 34, Vector2(130, 36), Vector2(PAGE.x - 260, 50))


## The children's page. `visiting` is the island being visited, or "".
func show_main(my_id: String, open: bool, visiting: String) -> void:
	_new_page("main")
	if visiting != "":
		var here := _badge(visiting, 220)
		here.position = Vector2(160, 150)
		_page.add_child(here)
		var home := _picture_button(ICONS["home"], Vector2(280, 280), func(): go_home_pressed.emit())
		home.position = Vector2(590, 130)
		_page.add_child(home)
		var arrow := _icon(ICONS["back"], 110)
		arrow.position = Vector2(430, 210)
		arrow.pivot_offset = Vector2(55, 55)
		arrow.rotation = PI
		_page.add_child(arrow)
		return
	# Left: my island and its door.
	var side := Panel.new()
	side.add_theme_stylebox_override("panel", _box(Color("d9f2e0") if open else Color("e3e6ec"), 28))
	side.position = Vector2(30, 30)
	side.size = Vector2(350, 500)
	_page.add_child(side)
	var mine := _badge(my_id, 170)
	mine.position = Vector2(90, 24)
	side.add_child(mine)
	var door := _picture_button(ICONS["door_open" if open else "door_closed"], Vector2(250, 250),
		func(): door_pressed.emit())
	door.position = Vector2(50, 222)
	side.add_child(door)
	# Right: islands to visit.
	_islands_box = HFlowContainer.new()
	_islands_box.position = Vector2(420, 130)
	_islands_box.size = Vector2(590, 300)
	_islands_box.add_theme_constant_override("h_separation", 24)
	_islands_box.add_theme_constant_override("v_separation", 24)
	_page.add_child(_islands_box)
	var grown_ups := _picture_button(ICONS["lock"], Vector2(84, 84), func(): grown_ups_pressed.emit())
	grown_ups.position = Vector2(PAGE.x - 108, PAGE.y - 108)
	_page.add_child(grown_ups)
	_text("Grown-ups", 20, Vector2(PAGE.x - 330, PAGE.y - 80), Vector2(210, 30), HORIZONTAL_ALIGNMENT_RIGHT)


## islands: [{"id", "players", "paired", "full", "same_version"}]
func set_islands(islands: Array) -> void:
	if _mode != "main" or _islands_box == null:
		return
	for c in _islands_box.get_children():
		c.queue_free()
	if islands.is_empty():
		var looking := _icon(ICONS["wifi"], 180)
		looking.modulate.a = 0.6
		_islands_box.add_child(looking)
		return
	for island in islands:
		var id: String = island["id"]
		var b := Button.new()
		b.custom_minimum_size = Vector2(170, 200)
		b.focus_mode = Control.FOCUS_NONE
		_style_button(b, Color.WHITE)
		var badge := _badge(id, 130)
		badge.position = Vector2(20, 12)
		b.add_child(badge)
		for i in island["players"]:
			var friend := _figure(NetProtocol.COLORS[i % NetProtocol.COLORS.size()], 34)
			friend.position = Vector2(12 + 28 * i, 154)
			b.add_child(friend)
		var corner := ""
		if not island["same_version"]:
			corner = "update"
		elif not island["paired"]:
			corner = "lock"
		elif island["full"]:
			corner = "full"
		if corner != "":
			var c := _icon(ICONS[corner], 56)
			c.position = Vector2(110, 84)
			b.add_child(c)
		b.pressed.connect(func(): island_pressed.emit(id))
		_islands_box.add_child(b)


func show_pin(first_time: bool) -> void:
	_keypad("pin", "Grown-ups: choose a 4-digit PIN" if first_time else "Grown-ups: type your PIN", 4, true,
		func(d): pin_entered.emit(d))


func show_code_entry(id: String) -> void:
	_keypad("code", "Grown-ups: type the code from the other PC", 6, false,
		func(d): code_entered.emit(id, d))
	var badge := _badge(id, 90)
	badge.position = Vector2(24, 24)
	_page.add_child(badge)


func _keypad(p_mode: String, title: String, length: int, secret: bool, done: Callable) -> void:
	_new_page(p_mode, title)
	_keypad_length = length
	_keypad_done = done
	_digits = ""
	_digits_label = _text("", 56, Vector2(0, 92), Vector2(PAGE.x, 70))
	_digits_label.set_meta("secret", secret)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.position = Vector2(PAGE.x / 2 - 172, 176)
	for n in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "<"]:
		if n == "":
			grid.add_child(Control.new())
			continue
		var b := Button.new()
		b.text = n if n != "<" else ""
		b.custom_minimum_size = Vector2(106, 78)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 38)
		_style_button(b, Color.WHITE)
		if n == "<":
			var i := _icon(ICONS["back"], 54)
			i.position = Vector2(26, 12)
			b.add_child(i)
		b.pressed.connect(_press_digit.bind(n))
		grid.add_child(b)
	_page.add_child(grid)
	_show_digits()


func _press_digit(n: String) -> void:
	if not _keypad_done.is_valid():
		return
	if n == "<":
		_digits = _digits.left(-1)
	elif _digits.length() < _keypad_length:
		_digits += n
	_show_digits()
	if _digits.length() == _keypad_length:
		var typed := _digits
		_digits = ""
		_keypad_done.call(typed)


func _show_digits() -> void:
	var shown := ""
	for i in _keypad_length:
		if i >= _digits.length():
			shown += "_ "
		else:
			shown += "* " if _digits_label.get_meta("secret") else _digits[i] + " "
	_digits_label.text = shown.strip_edges()


## Number keys work on the keypad too.
func _input(event: InputEvent) -> void:
	if not is_open() or not _keypad_done.is_valid():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k >= KEY_0 and k <= KEY_9:
			_press_digit(str(k - KEY_0))
		elif k >= KEY_KP_0 and k <= KEY_KP_9:
			_press_digit(str(k - KEY_KP_0))
		elif k == KEY_BACKSPACE:
			_press_digit("<")
		else:
			return
		get_viewport().set_input_as_handled()


func show_grown_ups(my_id: String, addresses: PackedStringArray, paired: int) -> void:
	_new_page("grown_ups", "Let another PC visit this island")
	var badge := _badge(my_id, 120)
	badge.position = Vector2(50, 110)
	_page.add_child(badge)
	_text("1.  On the other PC, press P and click this badge.\n2.  Type this code there:", 24,
		Vector2(200, 120), Vector2(780, 80), HORIZONTAL_ALIGNMENT_LEFT)
	_code_label = _text("", 76, Vector2(200, 190), Vector2(520, 100), HORIZONTAL_ALIGNMENT_LEFT)
	_code_note = _text("", 20, Vector2(200, 290), Vector2(520, 30), HORIZONTAL_ALIGNMENT_LEFT)
	var again := _text_button("New code", Vector2(180, 64), func(): new_code_pressed.emit())
	again.position = Vector2(780, 215)
	_page.add_child(again)
	var line := ColorRect.new()
	line.color = Color(INK, 0.2)
	line.position = Vector2(50, 340)
	line.size = Vector2(PAGE.x - 100, 3)
	_page.add_child(line)
	_text("Each PC needs this once. PCs allowed so far: %d" % paired, 20,
		Vector2(50, 356), Vector2(900, 30), HORIZONTAL_ALIGNMENT_LEFT)
	_text("Badge not showing on the other PC? Open this page there and type this PC's address: %s"
		% (", ".join(addresses) if not addresses.is_empty() else "(not on a network)"), 20,
		Vector2(50, 392), Vector2(940, 60), HORIZONTAL_ALIGNMENT_LEFT)
	var edit := LineEdit.new()
	edit.placeholder_text = "192.168.1.20"
	edit.position = Vector2(50, 468)
	edit.size = Vector2(300, 60)
	edit.add_theme_font_size_override("font_size", 26)
	edit.add_theme_stylebox_override("normal", _box(Color.WHITE, 18, INK, 4, 12))
	edit.add_theme_stylebox_override("focus", _box(Color("fff3c4"), 18, INK, 4, 12))
	edit.add_theme_color_override("font_color", INK)
	edit.add_theme_color_override("caret_color", INK)
	edit.add_theme_color_override("font_placeholder_color", Color(INK, 0.45))
	edit.text_submitted.connect(func(t): address_entered.emit(t.strip_edges()))
	_page.add_child(edit)
	var add := _text_button("Look there too", Vector2(230, 60), func(): address_entered.emit(edit.text.strip_edges()))
	add.position = Vector2(370, 468)
	_page.add_child(add)


func set_code(code: String, seconds_left: int) -> void:
	if _mode != "grown_ups" or _code_label == null:
		return
	_code_label.text = code.left(3) + " " + code.right(3) if code != "" else "--- ---"
	_code_note.text = "Works for one PC, for %d more seconds" % seconds_left if code != "" else "This code has ended. Click New code."


# ---------- always on screen while playing together ----------

func _build_emotes() -> void:
	_emotes = VBoxContainer.new()
	_emotes.add_theme_constant_override("separation", 8)
	_emotes.anchor_left = 1.0
	_emotes.anchor_right = 1.0
	_emotes.anchor_top = 0.5
	_emotes.anchor_bottom = 0.5
	_emotes.offset_left = -92
	_emotes.offset_top = -210
	for i in EMOTE_ICONS.size():
		var b := _picture_button(EMOTE_ICONS[i], Vector2(76, 76), func(): emote_pressed.emit(i))
		var key := Label.new()
		key.text = EMOTE_KEYS[i]
		key.position = Vector2(-26, 22)
		_outline(key, 24)
		b.add_child(key)
		_emotes.add_child(b)
	_emotes.visible = false
	add_child(_emotes)
	move_child(_emotes, 0)


func _build_seats() -> void:
	_seats = HBoxContainer.new()
	_seats.anchor_left = 1.0
	_seats.anchor_right = 1.0
	_seats.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_seats.offset_top = 62
	_seats.offset_right = -16
	_seats.add_theme_constant_override("separation", 6)
	_seats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_seats)
	move_child(_seats, 0)


## One little figure per player, in that player's colour. Yours stands on a white
## card; a figure is faded while that player's connection is lost.
func set_players(roster: Dictionary, my_slot: int) -> void:
	for c in _seats.get_children():
		c.queue_free()
	_emotes.visible = roster.size() > 1
	if roster.size() <= 1:
		return
	var slots := roster.keys()
	slots.sort()
	for slot in slots:
		var card := Panel.new()
		card.custom_minimum_size = Vector2(56, 60)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel",
			_box(Color.WHITE, 14, INK, 4) if slot == my_slot else StyleBoxEmpty.new())
		var figure := _figure(NetProtocol.COLORS[slot], 46)
		figure.position = Vector2(5, 5)
		card.add_child(figure)
		card.modulate.a = 1.0 if roster[slot] else 0.35
		_seats.add_child(card)


## Hidden while the help picture is open.
func show_play_buttons(on: bool) -> void:
	_emotes.modulate.a = 1.0 if on else 0.0
	_seats.modulate.a = _emotes.modulate.a


## Your own emote pops on its button, so you can see it was sent.
func show_my_emote(index: int) -> void:
	var b: Control = _emotes.get_child(index)
	b.pivot_offset = b.size / 2
	var t := create_tween()
	t.tween_property(b, "scale", Vector2.ONE * 1.5, 0.12)
	t.tween_property(b, "scale", Vector2.ONE, 0.35)


func _build_toast() -> void:
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", _box(Color.WHITE, 26, INK, 5, 14))
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_top = -4
	_toast.offset_bottom = -4
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_toast_icon = _icon(ICONS["yes"], 84)
	_toast_label = Label.new()
	_toast_label.add_theme_font_size_override("font_size", 26)
	_toast_label.add_theme_color_override("font_color", INK)
	row.add_child(_toast_icon)
	row.add_child(_toast_label)
	_toast.add_child(row)
	_toast.visible = false
	add_child(_toast)


## A short picture message. Children read the picture, grown-ups the words.
func toast(icon: String, text: String, seconds := 5.0) -> void:
	_toast_icon.texture = ICONS[icon]
	_toast_label.text = text
	_toast.visible = true
	_toast_left = seconds
	move_child(_toast, get_child_count() - 1)


func _build_waiting() -> void:
	_waiting = ColorRect.new()
	_waiting.color = Color(0.05, 0.14, 0.26, 0.45)
	_waiting.set_anchors_preset(Control.PRESET_FULL_RECT)
	_waiting_icon = _icon(ICONS["wifi"], 220)
	_waiting_icon.set_anchors_preset(Control.PRESET_CENTER)
	_waiting_icon.offset_left = -110
	_waiting_icon.offset_top = -150
	_waiting_icon.offset_right = 110
	_waiting_icon.offset_bottom = 70
	_waiting.add_child(_waiting_icon)
	var home := _picture_button(ICONS["home"], Vector2(120, 120), func(): stop_waiting_pressed.emit())
	home.set_anchors_preset(Control.PRESET_CENTER)
	home.offset_left = -60
	home.offset_top = 110
	home.offset_right = 60
	home.offset_bottom = 230
	_waiting.add_child(home)
	_waiting.visible = false
	add_child(_waiting)


## The "looking for the other PC" picture, with a button to go home instead.
func show_waiting(on: bool) -> void:
	_waiting.visible = on


func waiting() -> bool:
	return _waiting.visible


func _process(delta: float) -> void:
	if _waiting.visible:
		_waiting_icon.modulate.a = 0.65 + 0.35 * sin(Time.get_ticks_msec() / 300.0)
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.visible = _toast_left > 0.0


# ---------- small building blocks ----------

func _badge(id: String, size: float) -> Control:
	var disc := Panel.new()
	disc.add_theme_stylebox_override("panel", _box(badge_color(id).lightened(0.65), int(size / 2), INK, 4))
	disc.custom_minimum_size = Vector2(size, size)
	disc.size = Vector2(size, size)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shape := _icon(badge_shape(id), size * 0.66)
	shape.position = Vector2(size, size) * 0.17
	shape.modulate = badge_color(id)
	disc.add_child(shape)
	return disc


## A small person in a player's colour.
func _figure(color: Color, size: float) -> Control:
	var body := _icon(preload("res://ui/together/player_body.svg"), size)
	body.self_modulate = color
	body.add_child(_icon(preload("res://ui/together/player_head.svg"), size))
	return body


func _icon(texture: Texture2D, size: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = texture
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.custom_minimum_size = Vector2(size, size)
	t.size = Vector2(size, size)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _picture_button(texture: Texture2D, size: Vector2, action: Callable) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = texture
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.custom_minimum_size = size
	b.size = size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(action)
	return b


func _text_button(text: String, size: Vector2, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	_style_button(b, Color.WHITE)
	b.pressed.connect(action)
	return b


func _style_button(b: Button, color: Color) -> void:
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", _box(color, 18, INK, 4))
	b.add_theme_stylebox_override("hover", _box(Color("fff3c4"), 18, INK, 4))
	b.add_theme_stylebox_override("pressed", _box(Color("ffd93d"), 18, INK, 4))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, INK)


func _text(text: String, size: int, at: Vector2, area: Vector2, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.position = at
	l.size = area
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(l)
	return l


func _outline(l: Label, size: int) -> void:
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 8)


func _box(color: Color, radius: int, border := Color.TRANSPARENT, width := 0, margin := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(width)
	s.border_color = border
	if margin > 0:
		s.set_content_margin_all(margin)
	return s
