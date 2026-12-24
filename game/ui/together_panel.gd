class_name TogetherPanel
extends CanvasLayer
## The "play together" window, opened with the P key or the friends button, and
## the "who is playing" window, opened by clicking your own figure. The pages for
## choosing an island are in island_pages.gd, the one with the challenges in
## challenge_pages.gd, and those for managing PCs in parent_pages.gd; they use the same window.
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
signal link_pressed
signal address_entered(address: String)
signal stop_waiting_pressed
signal me_pressed
signal player_chosen(id: String)
## id "" stands for a new player.
signal name_edit_pressed(id: String)
signal name_entered(id: String, text: String)
signal picture_chosen(id: String, picture: String)
signal add_photo_pressed(id: String)
signal photo_file_wanted
signal photo_cropped(id: String, photo: Image)
signal photo_removed(id: String)
signal settings_pressed(id: String)
signal age_chosen(id: String, age: String)
signal colours_chosen(id: String, colours: String)
signal voice_switched
signal language_pressed
signal remove_pressed(id: String)
signal player_removed(id: String)
## A sentence to say aloud.
signal prompt(text: String)
## The speaker was clicked to hear it again.
signal speaker_pressed(text: String)

const ICONS := {
	"friends": preload("res://ui/together/friends.svg"), "home": preload("res://ui/together/home.svg"),
	"lock": preload("res://ui/together/lock.svg"), "door_open": preload("res://ui/together/door_open.svg"),
	"door_closed": preload("res://ui/together/door_closed.svg"), "wifi": preload("res://ui/together/wifi.svg"),
	"full": preload("res://ui/together/full.svg"), "update": preload("res://ui/together/update.svg"),
	"yes": preload("res://ui/together/yes.svg"), "close": preload("res://ui/together/close.svg"),
	"back": preload("res://ui/together/back.svg"), "sleep": preload("res://ui/together/sleep.svg"),
	"pencil": preload("res://ui/together/pencil.svg"), "plus": preload("res://ui/together/plus.svg"),
	"camera": preload("res://ui/together/camera.svg"), "island": preload("res://ui/together/island.svg"),
	"stop": preload("res://ui/together/stop.svg"), "bin": preload("res://ui/together/bin.svg"),
	"speaker": preload("res://ui/together/speaker.svg"),
}
const EMOTE_ICONS: Array[Texture2D] = [
	preload("res://ui/together/wave.svg"), preload("res://ui/together/heart.svg"),
	preload("res://ui/together/come.svg"), preload("res://ui/together/look.svg"),
	preload("res://ui/together/thumb.svg"),
]
const FACES := {
	"face1": preload("res://ui/players/face1.svg"), "face2": preload("res://ui/players/face2.svg"),
	"face3": preload("res://ui/players/face3.svg"), "face4": preload("res://ui/players/face4.svg"),
	"face5": preload("res://ui/players/face5.svg"), "face6": preload("res://ui/players/face6.svg"),
	"face7": preload("res://ui/players/face7.svg"), "face8": preload("res://ui/players/face8.svg"),
	"face9": preload("res://ui/players/face9.svg"), "face10": preload("res://ui/players/face10.svg"),
	"face11": preload("res://ui/players/face11.svg"), "face12": preload("res://ui/players/face12.svg"),
}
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

## Where the photos of the players come from.
var profiles: ProfileService
var islands := IslandPages.new(self)
var challenges := ChallengePages.new(self)
var parents := ParentPages.new(self)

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
var _mode_before := ""  # of the page that this one replaced
var _typing_id := ""
var _draw_page := Callable()  # draws the page that is open once more
var _typed := ""
var _typed_label: Label
var _typed_done: TextureButton
var _cropper: PhotoCropper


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

func _new_page(p_mode: String, title := "", size := PAGE, can_close := true) -> void:
	if _page:
		_page.queue_free()
	_mode_before = _mode
	_mode = p_mode
	_keypad_done = Callable()
	_islands_box = null
	_code_label = null
	_cropper = null
	_shade.visible = true
	_page = Panel.new()
	_page.add_theme_stylebox_override("panel", _box(Color("f4faff"), 36, INK, 6))
	_page.set_anchors_preset(Control.PRESET_CENTER)
	_page.offset_left = -size.x / 2
	_page.offset_right = size.x / 2
	_page.offset_top = -size.y / 2
	_page.offset_bottom = size.y / 2
	_shade.add_child(_page)
	if can_close:
		var x := _picture_button(ICONS["close"], Vector2(84, 84), func(): closed.emit())
		x.position = Vector2(size.x - 108, 24)
		_page.add_child(x)
	if title != "":
		_text(title, 34, Vector2(130, 36), Vector2(PAGE.x - 260, 50))


## Says what this page asks (given in English, see Voice), once, and adds a button to hear it again.
func _ask(text: String) -> void:
	if _mode != _mode_before:
		prompt.emit(text)
	var wide := _page.offset_right - _page.offset_left > PAGE.x
	var b := _picture_button(ICONS["speaker"], Vector2(84, 84), func(): speaker_pressed.emit(text))
	b.position = Vector2(_page.offset_right * 2 - (204 if wide else 108), 24 if wide else 112)
	_page.add_child(b)


## Shows the language of the game; clicking it changes to the next one.
func _add_language_button(draw: Callable) -> void:
	_draw_page = draw
	var b := _text_button(Words.NAMES[Words.language], Vector2(116, 80), func(): language_pressed.emit())
	b.position = Vector2(PAGE.x - 138, PAGE.y - 104)
	_page.add_child(b)


## For grown-ups on a new PC: get the players from another PC instead of typing them again.
func _add_link_button(at: Vector2) -> void:
	var b := _text_button(Words.t("Link\nPC"), Vector2(116, 80), func(): link_pressed.emit())
	b.position = at
	_page.add_child(b)


## Draws the page again after the language changed, and asks its question again.
func draw_again() -> void:
	_mode = ""
	_draw_page.call()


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
	_text(Words.t("Grown-ups"), 20, Vector2(PAGE.x - 330, PAGE.y - 80), Vector2(210, 30), HORIZONTAL_ALIGNMENT_RIGHT)


## islands: [{"id", "players", "paired", "full", "same_version"}]
func set_islands(islands: Array) -> void:
	if _islands_box == null:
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
	_keypad("pin", Words.t("Grown-ups: choose a 4-digit PIN") if first_time else Words.t("Grown-ups: type your PIN"), 4, true,
		func(d): pin_entered.emit(d))


func show_code_entry(id: String) -> void:
	_keypad("code", Words.t("Grown-ups: type the code from the other PC"), 6, false,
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
		b.custom_minimum_size = Vector2(106, 80)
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


# ---------- who is playing ----------

func show_players(players: Array[Dictionary], current: String, can_add: bool) -> void:
	_new_page("players")
	_ask("Who is playing?")
	_add_language_button(show_players.bind(players, current, can_add))
	_add_link_button(Vector2(PAGE.x - 138, PAGE.y - 198))
	var grown_ups := _text_button(Words.t("Grown-ups"), Vector2(116, 80), func(): grown_ups_pressed.emit())
	grown_ups.add_theme_font_size_override("font_size", 19)
	grown_ups.position = Vector2(PAGE.x - 138, PAGE.y - 292)
	_page.add_child(grown_ups)
	var grid := _picture_grid()
	for p in players:
		var id: String = p["id"]
		var b := _card_button(Color("fff3c4") if id == current else Color.WHITE, func(): player_chosen.emit(id))
		var pic := _icon(_portrait(p), 104)
		pic.position = Vector2(10, 6)
		b.add_child(pic)
		b.add_child(_name_label(p["name"], Vector2(4, 110), Vector2(192, 40)))
		if Points.cups(profiles.points_of(id)) > 0:
			b.add_child(PointsView._picture(PointsView.cup_picture(profiles.points_of(id)), 44, Vector2(4, 72)))
		var pencil := _picture_button(ICONS["pencil"], Vector2(80, 80), func(): name_edit_pressed.emit(id))
		pencil.position = Vector2(116, 18)
		b.add_child(pencil)
		grid.add_child(b)
	if can_add:
		var add := _card_button(Color("d9f2e0"), func(): name_edit_pressed.emit(""))
		var plus := _icon(ICONS["plus"], 100)
		plus.position = Vector2(50, 28)
		add.add_child(plus)
		grid.add_child(add)
	if players.is_empty():  # looking for players on the paired PCs
		var looking := _icon(ICONS["wifi"], 100)
		looking.modulate.a = 0.6
		grid.add_child(looking)


func _name_label(text: String, at: Vector2, area: Vector2, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.position = at
	l.size = area
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", 25)
	l.add_theme_color_override("font_color", INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _portrait(p: Dictionary) -> Texture2D:
	if p["picture"] != ProfileService.PHOTO:
		return FACES[p["picture"]]
	var photo := profiles.round_photo(p["photo"])
	return photo if photo else preload("res://ui/together/player_head.svg")  # still on its way


## A player chooses a drawn face, or their photo if a grown-up added one.
## Faces of other players cannot be clicked.
func show_pictures(id: String, current: String, taken: Array[String]) -> void:
	_new_page("pictures")
	_ask("Pick a face!")
	var grid := _picture_grid()
	for name in FACES:
		var b := _card_button(Color("fff3c4") if name == current else Color.WHITE, func(): picture_chosen.emit(id, name))
		var pic := _icon(FACES[name], 136)
		pic.position = Vector2(32, 10)
		b.add_child(pic)
		if taken.has(name):
			b.disabled = true
			b.modulate.a = 0.2
		grid.add_child(b)
	var photo := profiles.round_photo(profiles.photo_of(id))
	if photo:
		var mine := _card_button(Color("fff3c4") if current == ProfileService.PHOTO else Color.WHITE,
			func(): picture_chosen.emit(id, ProfileService.PHOTO))
		mine.custom_minimum_size = Vector2(100, 100)
		mine.position = Vector2(924, 204)
		var pic := _icon(photo, 88)
		pic.position = Vector2(6, 6)
		mine.add_child(pic)
		_page.add_child(mine)
	var camera := _picture_button(ICONS["camera"], Vector2(92, 92), func(): add_photo_pressed.emit(id))
	camera.position = Vector2(928, 408)
	_page.add_child(camera)
	if id != "":
		var lock := _picture_button(ICONS["lock"], Vector2(84, 84), func(): settings_pressed.emit(id))
		lock.position = Vector2(932, 314)
		_page.add_child(lock)
	_text(Words.t("Grown-ups"), 18, Vector2(914, 500), Vector2(120, 26))


## For grown-ups: choose a photo and move it until the face fills the circle.
func show_photo(id: String, has_photo: bool) -> void:
	_new_page("photo", Words.t("Grown-ups: add a photo"))
	_cropper = PhotoCropper.new()
	_cropper.position = Vector2(60, 120)
	_page.add_child(_cropper)
	var x := 500.0
	var file := _text_button(Words.t("Choose a photo..."), Vector2(300, 64), func(): photo_file_wanted.emit())
	file.position = Vector2(x, 120)
	_page.add_child(file)
	var tools := [["+", 1.2], ["-", 1.0 / 1.2]]
	for i in tools.size():
		var zoom: float = tools[i][1]
		var b := _text_button(tools[i][0], Vector2(70, 64), func(): _cropper.zoom_by(zoom))
		b.position = Vector2(x + 82 * i, 200)
		_page.add_child(b)
	var turn := _text_button(Words.t("Turn"), Vector2(136, 64), func(): _cropper.turn())
	turn.position = Vector2(x + 164, 200)
	_page.add_child(turn)
	_text(Words.t("Drag the photo so the face fills the circle.\nIt stays on this PC and the PCs you paired."), 20,
		Vector2(x, 284), Vector2(480, 60), HORIZONTAL_ALIGNMENT_LEFT)
	var yes := _picture_button(ICONS["yes"], Vector2(120, 120), func():
		if _cropper.has_photo():
			photo_cropped.emit(id, _cropper.result()))
	yes.position = Vector2(x, 380)
	yes.disabled = true
	yes.modulate.a = 0.25
	_page.add_child(yes)
	_cropper.loaded.connect(func():
		yes.disabled = false
		yes.modulate.a = 1.0)
	if has_photo:
		var remove := _text_button(Words.t("Remove photo"), Vector2(220, 64), func(): photo_removed.emit(id))
		remove.position = Vector2(x + 260, 408)
		_page.add_child(remove)


## For grown-ups: what suits this player, and taking them off the list.
func show_settings(id: String, voice_on: bool) -> void:
	_new_page("settings", Words.t("Grown-ups: %s") % profiles.name_of(id))
	var pic := _icon(_portrait(profiles.player(id)), 100)
	pic.position = Vector2(24, 16)
	_page.add_child(pic)
	var little := profiles.age_of(id) == "little"
	var copies := profiles.copies_colours(id)
	# Each row: the buttons as [text, chosen, what it does], and what the chosen one means.
	var rows := [
		[[[Words.t("Younger child"), little, func(): age_chosen.emit(id, "little")],
			[Words.t("Older child"), not little, func(): age_chosen.emit(id, "big")]],
			Words.t("The game also says the name of each block aloud.") if little \
			else Words.t("The game only says what each page asks.")],
		[[[Words.t("Free colours"), not copies, func(): colours_chosen.emit(id, "free")],
			[Words.t("Follow the leader"), copies, func(): colours_chosen.emit(id, "copy")]],
			Words.t("In models and paintings, the child copies the colours that are shown.") if copies \
			else Words.t("In models and paintings, any colour is right.")],
		[[[Words.t("Voice: on") if voice_on else Words.t("Voice: off"), false, func(): voice_switched.emit()]],
			Words.t("For everybody on this PC.")],
	]
	for i in rows.size():
		var choices: Array = rows[i][0]
		for j in choices.size():
			var b := _text_button(choices[j][0], Vector2(240, 80), choices[j][2])
			if choices[j][1]:
				b.add_theme_stylebox_override("normal", _box(Color("ffd93d"), 18, INK, 4))
			b.position = Vector2(60 + 252 * j, 136 + 94 * i)
			_page.add_child(b)
		var about := _text(rows[i][1], 21, Vector2(580 if choices.size() == 2 else 330, 136 + 94 * i), Vector2(420, 80), HORIZONTAL_ALIGNMENT_LEFT)
		about.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var remove := _text_button(Words.t("Remove player"), Vector2(240, 80), func(): show_remove(id))
	remove.position = Vector2(60, 440)
	_page.add_child(remove)
	_text(Words.t("Also from the PCs you paired. Islands this player made stay."), 21,
		Vector2(330, 464), Vector2(660, 34), HORIZONTAL_ALIGNMENT_LEFT)


func show_remove(id: String) -> void:
	_new_page("remove", Words.t("Remove %s from the list of players?") % profiles.name_of(id))
	var pic := _icon(_portrait(profiles.player(id)), 200)
	pic.position = Vector2(PAGE.x / 2 - 100, 120)
	_page.add_child(pic)
	var no := _text_button(Words.t("Keep"), Vector2(240, 90), func(): me_pressed.emit())
	no.position = Vector2(260, 400)
	_page.add_child(no)
	var yes := _text_button(Words.t("Remove"), Vector2(240, 90), func(): player_removed.emit(id))
	yes.position = Vector2(540, 400)
	_page.add_child(yes)


## False if the file is not a picture the game can open.
func load_photo(path: String) -> bool:
	return _cropper != null and _cropper.load_file(path)


func _picture_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.position = Vector2(56, 24)
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 16)
	_page.add_child(grid)
	return grid


func _card_button(color: Color, action: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(200, 156)
	b.focus_mode = Control.FOCUS_NONE
	_style_button(b, color)
	b.pressed.connect(action)
	return b


## A child types their own name, on the real keyboard or by clicking letters.
## The letters sit where they are on the keyboard, which helps finding them.
func show_name(id: String, old_name: String) -> void:
	_new_page("name")
	_ask("Type your name!")
	_add_language_button(func(): show_name(id, _typed))
	if id == "":
		_add_link_button(Vector2(22, PAGE.y - 104))
	else:
		var bin := _picture_button(ICONS["bin"], Vector2(96, 96), func(): remove_pressed.emit(id))
		bin.position = Vector2(36, PAGE.y - 148)
		_page.add_child(bin)
		_text(Words.t("Remove"), 22, Vector2(14, PAGE.y - 50), Vector2(140, 30))
	_typing_id = id
	_typed = old_name
	var figure := _figure(Color("9db4c8"), 120)
	figure.position = Vector2(60, 36)
	_page.add_child(figure)
	var line := Panel.new()
	line.add_theme_stylebox_override("panel", _box(Color.WHITE, 20, INK, 5))
	line.position = Vector2(200, 50)
	line.size = Vector2(560, 100)
	_page.add_child(line)
	_typed_label = _text("", 60, Vector2(224, 58), Vector2(530, 84), HORIZONTAL_ALIGNMENT_LEFT)
	_typed_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_typed_done = _picture_button(ICONS["yes"], Vector2(120, 120), _finish_name)
	_typed_done.position = Vector2(784, 40)
	_page.add_child(_typed_done)
	var rows := ["QWERTYUIOP", "ASDFGHJKLÑ" if Words.language == "es" else "ASDFGHJKL", "ZXCVBNM<"]
	for r in rows.size():
		for i in rows[r].length():
			var ch: String = rows[r][i]
			var b := Button.new()
			b.text = ch if ch != "<" else ""
			b.position = Vector2(60 + 46 * r + 92 * i, 196 + 100 * r)
			b.size = Vector2(84, 88)
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_size_override("font_size", 44)
			_style_button(b, Color.WHITE)
			if ch == "<":
				var arrow := _icon(ICONS["back"], 56)
				arrow.position = Vector2(14, 16)
				b.add_child(arrow)
			b.pressed.connect(_type_letter.bind(ch.to_lower()))
			_page.add_child(b)
	_show_typed()


func _type_letter(ch: String) -> void:
	if ch == "<":
		_typed = _typed.left(-1)
	elif _typed.length() < ProfileService.MAX_NAME and ProfileService.is_name_letter(ch):
		# "anna" becomes "Anna", so nobody needs to know about Shift.
		var starts_word := _typed == "" or _typed.right(1) in [" ", "-"]
		_typed += ch.to_upper() if starts_word else ch
	_show_typed()


func _show_typed() -> void:
	_typed_label.text = _typed + "_"
	var ok := ProfileService.clean_name(_typed) != ""
	_typed_done.disabled = not ok
	_typed_done.modulate = Color.WHITE if ok else Color(1, 1, 1, 0.25)


func _finish_name() -> void:
	if ProfileService.clean_name(_typed) != "":
		name_entered.emit(_typing_id, _typed)


func _name_key(event: InputEventKey) -> void:
	if event.keycode == KEY_BACKSPACE:
		_type_letter("<")
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		_finish_name()
	elif event.unicode >= 32:
		var ch := char(event.unicode)
		if ch != "<":
			_type_letter(ch)


## Number keys work on the keypad too.
func _input(event: InputEvent) -> void:
	if is_open() and _mode == "name" and event is InputEventKey and event.keycode != KEY_ESCAPE:
		if event.pressed:
			_name_key(event)
		get_viewport().set_input_as_handled()  # typing a name must not play the game
		return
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
	_new_page("grown_ups", Words.t("Let another PC visit this island"))
	var badge := _badge(my_id, 120)
	badge.position = Vector2(50, 110)
	_page.add_child(badge)
	_text(Words.t("1.  On the other PC, press P and click this badge.\n2.  Type this code there:"), 24,
		Vector2(200, 120), Vector2(780, 80), HORIZONTAL_ALIGNMENT_LEFT)
	_code_label = _text("", 76, Vector2(200, 190), Vector2(520, 100), HORIZONTAL_ALIGNMENT_LEFT)
	_code_note = _text("", 20, Vector2(200, 290), Vector2(520, 30), HORIZONTAL_ALIGNMENT_LEFT)
	var again := _text_button(Words.t("New code"), Vector2(210, 64), func(): new_code_pressed.emit())
	again.position = Vector2(780, 215)
	_page.add_child(again)
	var line := ColorRect.new()
	line.color = Color(INK, 0.2)
	line.position = Vector2(50, 340)
	line.size = Vector2(PAGE.x - 100, 3)
	_page.add_child(line)
	_text(Words.t("Each PC needs this once. PCs allowed so far: %d") % paired, 20,
		Vector2(50, 356), Vector2(900, 30), HORIZONTAL_ALIGNMENT_LEFT)
	_text(Words.t("Badge not showing on the other PC? Open this page there and type this PC's address: %s")
		% (", ".join(addresses) if not addresses.is_empty() else Words.t("(not on a network)")), 20,
		Vector2(50, 392), Vector2(940, 60), HORIZONTAL_ALIGNMENT_LEFT)
	_add_address_row()


## For grown-ups on a new PC: pick the other PC. Its players then come over.
func show_link() -> void:
	_new_page("link", Words.t("Link this PC with another one"))
	_text(Words.t("1.  On the other PC, open an island and press P. Click the lock, then Let another PC visit.\n2.  Click the badge of that PC here, then type the code it shows."), 22,
		Vector2(50, 112), Vector2(940, 80), HORIZONTAL_ALIGNMENT_LEFT)
	_islands_box = HFlowContainer.new()
	_islands_box.position = Vector2(50, 206)
	_islands_box.size = Vector2(940, 200)
	_islands_box.add_theme_constant_override("h_separation", 20)
	_page.add_child(_islands_box)
	_text(Words.t("No badge? Type the address that the other PC shows under its code:"), 20,
		Vector2(50, 424), Vector2(940, 30), HORIZONTAL_ALIGNMENT_LEFT)
	_add_address_row()


func _add_address_row() -> void:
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
	var add := _text_button(Words.t("Look there too"), Vector2(280, 60), func(): address_entered.emit(edit.text.strip_edges()))
	add.position = Vector2(370, 468)
	_page.add_child(add)


func set_code(code: String, seconds_left: int) -> void:
	if _mode != "grown_ups" or _code_label == null:
		return
	_code_label.text = code.left(3) + " " + code.right(3) if code != "" else "--- ---"
	_code_note.text = Words.t("Works for one PC, for %d more seconds") % seconds_left if code != "" else Words.t("This code has ended. Click New code.")


# ---------- always on screen while playing together ----------

func _build_emotes() -> void:
	_emotes = VBoxContainer.new()
	_emotes.add_theme_constant_override("separation", 8)
	_emotes.anchor_left = 1.0
	_emotes.anchor_right = 1.0
	_emotes.anchor_top = 0.5
	_emotes.anchor_bottom = 0.5
	_emotes.offset_left = -96
	_emotes.offset_top = -216
	for i in EMOTE_ICONS.size():
		var b := _picture_button(EMOTE_ICONS[i], Vector2(80, 80), func(): emote_pressed.emit(i))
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
	_seats.offset_top = 14
	_seats.offset_right = -16
	_seats.add_theme_constant_override("separation", 6)
	_seats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_seats)
	move_child(_seats, 0)


## One little figure per player, in that player's colour. Yours stands on a white
## card, and clicking it opens "who is playing". A figure is faded while that
## player's connection is lost.
func set_players(roster: Dictionary, my_slot: int, names := {}) -> void:
	for c in _seats.get_children():
		c.queue_free()
	_emotes.visible = roster.size() > 1
	var slots := roster.keys()
	slots.sort()
	for slot in slots:
		var card := Panel.new()
		card.custom_minimum_size = Vector2(80, 80)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel",
			_box(Color.WHITE, 14, INK, 4) if slot == my_slot else StyleBoxEmpty.new())
		var figure := _figure(NetProtocol.COLORS[slot], 62)
		figure.position = Vector2(9, 8)
		card.add_child(figure)
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if slot == my_slot:
			card.mouse_filter = Control.MOUSE_FILTER_STOP
			card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			card.gui_input.connect(func(e):
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
					me_pressed.emit())
		var seat := VBoxContainer.new()
		seat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seat.add_theme_constant_override("separation", 0)
		seat.add_child(card)
		var l := Label.new()
		l.text = names.get(slot, "")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_outline(l, 20)
		seat.add_child(l)
		seat.modulate.a = 1.0 if roster[slot] else 0.35
		_seats.add_child(seat)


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
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the buttons below keep working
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
static func _figure(color: Color, size: float) -> Control:
	var body := _icon(preload("res://ui/together/player_body.svg"), size)
	body.self_modulate = color
	body.add_child(_icon(preload("res://ui/together/player_head.svg"), size))
	return body


static func _icon(texture: Texture2D, size: float) -> TextureRect:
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
	b.add_theme_stylebox_override("disabled", _box(color, 18, INK, 4))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, INK)


func _text(text: String, size: int, at: Vector2, area: Vector2, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # before the size, or a long text widens it
	l.position = at
	l.size = area
	l.horizontal_alignment = align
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
