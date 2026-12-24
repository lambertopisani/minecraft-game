class_name TogetherPanel
extends CanvasLayer
## The "play together" window, opened with the P key or the friends button, and
## the "who is playing" window, opened by clicking your own figure. The pages for
## choosing an island are in island_pages.gd, the one with the challenges in
## challenge_pages.gd, and those for managing PCs in parent_pages.gd; they use the same window.
##
## Children share their island with one big button, and every island that somebody else
## shares is a picture to click. Grown-ups link a new PC once, with a code.

signal closed
signal share_pressed
signal island_pressed(id: String)
signal go_home_pressed
signal emote_pressed(index: int)
signal pin_entered(pin: String)
signal code_entered(code: String)
signal show_code_pressed
## "What can I do?", when PCs do not see each other.
signal trouble_pressed
signal grown_ups_pressed
## Start the newer version that is waiting on this PC.
signal update_pressed
signal new_code_pressed
signal link_pressed
signal address_entered(address: String)
signal stop_waiting_pressed
signal me_pressed
signal player_chosen(id: String)
## id "" stands for a new player.
signal name_edit_pressed(id: String)
signal name_entered(id: String, text: String)
signal other_child_pressed
signal picture_chosen(id: String, picture: String)
signal color_chosen(id: String, color: int)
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
	"colours": preload("res://ui/together/colours.svg"), "back": preload("res://ui/together/back.svg"), "sleep": preload("res://ui/together/sleep.svg"),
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

## A newer version of the game is ready on this PC, see Updates.
var update_ready := false
## Something about versions is waiting for a grown-up.
var grown_ups_news := false
## Where the photos of the players come from.
var profiles: ProfileService
var islands := IslandPages.new(self)
var challenges := ChallengePages.new(self)
var parents := ParentPages.new(self)

var _shade: ColorRect
var _page: Panel
var _emotes: VBoxContainer
var _emote_words: Array[Label] = []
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
var _islands_box: GridContainer
var _islands_shown := 0
var _seen_label: Label
var _seen_help: Button
var _linking_label: Label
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
	_islands_shown = 0
	_seen_label = null
	_seen_help = null
	_linking_label = null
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


## The children's page. `visiting` is the island being visited, or ""; `picture` that of the open island.
func show_main(open: bool, visiting: String, picture: Texture2D) -> void:
	if visiting != "":
		_new_page("main")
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
	_new_page("main", "", ParentPages.PAGE)
	_text(Words.t("Play together"), 34, Vector2(420, 40), Vector2(360, 50))
	# Left: my island, and the button that shares it.
	var side := Panel.new()
	side.add_theme_stylebox_override("panel", _box(Color("d9f2e0") if open else Color("e3e6ec"), 28))
	side.position = Vector2(30, 112)
	side.size = Vector2(430, 524)
	_page.add_child(side)
	_text(Words.t("My island"), 26, Vector2(30, 122), Vector2(430, 38))
	_page.add_child(_framed(picture if picture else IslandPages.UNKNOWN, Rect2(62, 166, 366, 206)))
	var share := _card_button(Color("ffd93d") if not open else Color.WHITE, func(): share_pressed.emit())
	share.name = "Share"
	share.custom_minimum_size = Vector2(366, 116)
	share.position = Vector2(62, 388)
	_page.add_child(share)
	var icon := _icon(ICONS["door_closed" if open else "door_open"], 96)
	icon.position = Vector2(12, 10)
	share.add_child(icon)
	var label := _name_label(Words.t("Stop sharing") if open else Words.t("Share island"), Vector2(114, 34), Vector2(244, 50))
	label.add_theme_font_size_override("font_size", 26)
	share.add_child(label)
	_seen_label = _text("", 21, Vector2(50, 512), Vector2(390, 56))
	_seen_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seen_help = _text_button(Words.t("What can I do?"), Vector2(250, 56), func(): trouble_pressed.emit())
	_seen_help.name = "Trouble"
	_seen_help.position = Vector2(120, 572)
	_seen_help.visible = false
	_page.add_child(_seen_help)
	# Right: the islands of the others.
	_text(Words.t("Your friends' islands"), 26, Vector2(490, 122), Vector2(680, 38), HORIZONTAL_ALIGNMENT_LEFT)
	_add_islands(Rect2(490, 166, 690, 380), 2)
	var link := _text_button(Words.t("Grown-ups: link another PC"), Vector2(400, 80), func(): show_code_pressed.emit())
	link.name = "LinkPC"
	link.position = Vector2(770, 556)
	_page.add_child(link)


## A picture with a dark edge.
func _framed(texture: Texture2D, at: Rect2) -> Panel:
	var frame := Panel.new()
	frame.position = at.position
	frame.size = at.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", _box(INK, 10))
	var picture := _icon(texture, 10)
	picture.custom_minimum_size = Vector2.ZERO
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.position = Vector2(4, 4)
	picture.size = at.size - Vector2(8, 8)
	frame.add_child(picture)
	return frame


## Can the others see this island? See Sharing.seen().
func set_seen(state: String) -> void:
	if _seen_label == null:
		return
	match state:
		"closed": _seen_label.text = Words.t("Only you can see this island.")
		"wait": _seen_label.text = Words.t("Looking for the other PCs...")
		"seen": _seen_label.text = Words.t("The other PCs can see this island.")
		"alone": _seen_label.text = Words.t("No other PC found. Is the game open there?")
		"blocked": _seen_label.text = Words.t("The other PCs can NOT see this island.")
	_seen_label.add_theme_color_override("font_color", Color("b3261e") if state == "blocked" else INK)
	if _seen_help:
		_seen_help.visible = state in ["alone", "blocked"]


## Where the shared islands of the others go, in one or two columns.
func _add_islands(area: Rect2, columns: int) -> void:
	var scroll := ScrollContainer.new()
	scroll.position = area.position
	scroll.size = area.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_child(scroll)
	_islands_box = GridContainer.new()
	_islands_box.name = "Islands"
	_islands_box.columns = columns
	_islands_box.add_theme_constant_override("h_separation", 14)
	_islands_box.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_islands_box)
	set_islands([])


## islands: see Sharing.islands()
func set_islands(islands: Array) -> void:
	if _islands_box == null or hash(islands) == _islands_shown:
		return
	_islands_shown = hash(islands)
	for c in _islands_box.get_children():
		_islands_box.remove_child(c)
		c.queue_free()
	if islands.is_empty():
		var nobody := Control.new()
		nobody.custom_minimum_size = Vector2(330, 230)
		var looking := _icon(ICONS["wifi"], 130)
		looking.position = Vector2(100, 10)
		looking.modulate.a = 0.6
		nobody.add_child(looking)
		var words := _name_label(Words.t("Nobody is sharing an island now."), Vector2(0, 150), Vector2(330, 70))
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_theme_font_size_override("font_size", 22)
		nobody.add_child(words)
		_islands_box.add_child(nobody)
		return
	for island in islands:
		var id: String = island["id"]
		var b := _card_button(Color.WHITE, func(): island_pressed.emit(id))
		b.name = "Island_" + id
		b.custom_minimum_size = Vector2(330, 238)
		b.add_child(_framed(island["picture"] if island["picture"] else IslandPages.UNKNOWN, Rect2(12, 12, 306, 172)))
		var problem := ""
		if not island["same_version"]:
			problem = Words.t("Needs the new game")
		elif not island["paired"]:
			problem = Words.t("Not linked yet")
		elif island["full"]:
			problem = Words.t("Full")
		var names: Array = island["names"]
		var figures: int = 0 if problem != "" else names.size()
		for i in figures:
			var friend := _figure(NetProtocol.COLORS[island["colors"][i]], 40)
			friend.position = Vector2(12 + 34 * i, 190)
			b.add_child(friend)
		var title := _name_label(problem if problem != "" else (names[0] if not names.is_empty() else ""),
			Vector2(18 + 34 * figures, 190), Vector2(300 - 34 * figures, 40), HORIZONTAL_ALIGNMENT_LEFT)
		title.clip_text = true
		b.add_child(title)
		if problem != "":
			var corner := _icon(ICONS["update" if not island["same_version"] else ("lock" if not island["paired"] else "full")], 64)
			corner.position = Vector2(246, 112)
			b.add_child(corner)
		_islands_box.add_child(b)


func show_pin(first_time: bool) -> void:
	_keypad("pin", Words.t("Grown-ups: choose a 4-digit PIN") if first_time else Words.t("Grown-ups: type your PIN"), 4, true,
		func(d): pin_entered.emit(d))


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
	_new_page("players", Words.t("Who is playing?"), Vector2(PAGE.x, 640))
	_ask("Who is playing?")
	_add_language_button(show_players.bind(players, current, can_add))
	_add_link_button(Vector2(PAGE.x - 138, PAGE.y - 198))
	var grown_ups := _text_button(Words.t("Grown-ups"), Vector2(116, 80), func(): grown_ups_pressed.emit())
	grown_ups.add_theme_font_size_override("font_size", 19)
	grown_ups.position = Vector2(PAGE.x - 138, PAGE.y - 292)
	if grown_ups_news:
		grown_ups.add_theme_stylebox_override("normal", _box(Color("ffd93d"), 18, INK, 4))
	_page.add_child(grown_ups)
	if update_ready:
		var newer := _picture_button(ICONS["update"], Vector2(84, 84), func(): update_pressed.emit())
		newer.position = Vector2(24, 16)
		_page.add_child(newer)
	var grid := _picture_grid()
	grid.position.y = 96
	var colors := profiles.colors()
	for p in players:
		var id: String = p["id"]
		var b := _card_button(Color("fff3c4") if id == current else Color.WHITE, func(): player_chosen.emit(id))
		var pic := _icon(_portrait(p), 104)
		pic.position = Vector2(10, 6)
		b.add_child(pic)
		var tag := Panel.new()  # in the colour of this player
		tag.position = Vector2(8, 110)
		tag.size = Vector2(184, 40)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.add_theme_stylebox_override("panel", _box(NetProtocol.COLORS[colors[id]], 12, INK, 2))
		b.add_child(tag)
		var called := _name_label(p["name"], Vector2(4, 112), Vector2(192, 40))
		called.add_theme_color_override("font_color", ink_on(NetProtocol.COLORS[colors[id]]))
		b.add_child(called)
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


## Somebody new typed a name that is on the list. Mostly it is the same child, on another PC or in
## another Windows account. Twice on the list would mean two times and two limits.
func show_same_name(ids: Array, text: String) -> void:
	_new_page("same_name", Words.t("%s is already on the list. Is it you?") % text)
	_ask("Who is playing?")
	var x := PAGE.x / 2 - 110.0 * ids.size()
	for i in ids.size():
		var b := _card_button(Color("fff3c4"), func(): player_chosen.emit(ids[i]))
		b.name = "Same_%d" % i
		b.position = Vector2(x + 220 * i + 10, 130)
		var pic := _icon(_portrait(profiles.player(ids[i])), 104)
		pic.position = Vector2(48, 6)
		b.add_child(pic)
		b.add_child(_name_label(profiles.name_of(ids[i]), Vector2(4, 112), Vector2(192, 40)))
		_page.add_child(b)
	var no := _text_button(Words.t("No, I am somebody else"), Vector2(420, 90), func(): other_child_pressed.emit())
	no.name = "SomebodyElse"
	no.position = Vector2(PAGE.x / 2 - 210, 400)
	_page.add_child(no)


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


## A player picks the colour of their figure. Colours of other players cannot be clicked.
func show_colors(id: String) -> void:
	_new_page("colors", Words.t("Pick your colour!"), Vector2(PAGE.x, 640))
	_ask("Pick your colour!")
	var grid := _picture_grid()
	grid.position.y = 96
	var taken := profiles.taken_colors(id)
	var mine := profiles.color_of(id)
	for color in NetProtocol.COLORS.size():
		var b := _card_button(Color("fff3c4") if color == mine else Color.WHITE, func(): color_chosen.emit(id, color))
		b.name = "Color_%d" % color
		var figure := _figure(NetProtocol.COLORS[color], 132)
		figure.position = Vector2(34, 12)
		b.add_child(figure)
		if taken.has(color):
			b.disabled = true
			b.modulate.a = 0.2
		grid.add_child(b)


## Dark or white letters, whichever can be read on this colour.
static func ink_on(color: Color) -> Color:
	return INK if color.get_luminance() > 0.32 else Color.WHITE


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
		if profiles.players.is_empty():
			_text(Words.t("Do you already play on another PC? Link this PC first. Then you are on the list."), 20,
				Vector2(150, PAGE.y - 58), Vector2(800, 50), HORIZONTAL_ALIGNMENT_LEFT)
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


## For grown-ups on a PC that is already in use: the code for a new one.
func show_code_page(addresses: PackedStringArray) -> void:
	_new_page("grown_ups", Words.t("Link another PC"))
	_text(Words.t("1.  On the other PC, open the game and click Link PC.\n2.  Type this code there:"), 26,
		Vector2(80, 112), Vector2(880, 84), HORIZONTAL_ALIGNMENT_LEFT)
	_code_label = _text("", 96, Vector2(80, 200), Vector2(560, 120), HORIZONTAL_ALIGNMENT_LEFT)
	_code_note = _text("", 20, Vector2(80, 322), Vector2(560, 30), HORIZONTAL_ALIGNMENT_LEFT)
	var again := _text_button(Words.t("New code"), Vector2(230, 80), func(): new_code_pressed.emit())
	again.position = Vector2(700, 224)
	_page.add_child(again)
	_text(Words.t("Once is enough: after that, the new PC knows all your linked PCs, and children share and visit without a code or a PIN."), 22,
		Vector2(80, 366), Vector2(880, 66), HORIZONTAL_ALIGNMENT_LEFT)
	_two_buttons(Words.t("The code is on the other PC"), func(): link_pressed.emit())


## For grown-ups on a new PC: type the code of one of the others. Its players then come over.
func show_link() -> void:
	_keypad("link", Words.t("Link this PC with another one"), 6, false, func(d): code_entered.emit(d))
	_text(Words.t("On a PC where you already play, press P and click Grown-ups: link another PC. It shows six numbers. Type them here."), 21,
		Vector2(40, 150), Vector2(290, 210), HORIZONTAL_ALIGNMENT_LEFT)
	_linking_label = _text("", 21, Vector2(730, 230), Vector2(280, 100), HORIZONTAL_ALIGNMENT_LEFT)
	set_linking(0)
	for one in [["show", Words.t("Show a code here"), func(): show_code_pressed.emit(), Vector2(40, 456)],
			["trouble", Words.t("It does not work"), func(): trouble_pressed.emit(), Vector2(730, 456)]]:
		var b := _text_button(one[1], Vector2(270, 80), one[2])
		b.name = one[0]
		b.add_theme_font_size_override("font_size", 22)
		b.position = one[3]
		_page.add_child(b)


## How many PCs show a code right now.
func set_linking(count: int) -> void:
	if _linking_label:
		_linking_label.text = Words.t("A PC with a code was found.") if count > 0 else Words.t("No PC shows a code yet...")
		_linking_label.add_theme_color_override("font_color", Color("1e7a46") if count > 0 else INK)


func _two_buttons(other: String, action: Callable) -> void:
	for one in [[other, action, 80], [Words.t("It does not work"), func(): trouble_pressed.emit(), 560]]:
		var b := _text_button(one[0], Vector2(400, 80), one[1])
		b.position = Vector2(one[2], 452)
		_page.add_child(b)


## For grown-ups: why PCs do not see each other, the most likely reason first.
func show_trouble(addresses: PackedStringArray) -> void:
	_new_page("trouble", "", ParentPages.PAGE)
	_text(Words.t("When the PCs do not see each other"), 32, Vector2(130, 36), Vector2(940, 50))
	_seen_label = _text("", 23, Vector2(130, 88), Vector2(940, 34))
	var steps := [
		Words.t("Open the game on both PCs, on the same Wi-Fi (not a guest network)."),
		Words.t("Tell Windows that this Wi-Fi is your home: Settings, Network & internet, Wi-Fi, the properties of your network, Private network. Do this on every PC."),
		Words.t("Let the game through: Windows Security, Firewall, Allow an app through the firewall. Tick Private for BlockIsland. An antivirus may need the same."),
		Words.t("Every PC needs the newest version of the game."),
	]
	var y := 132.0
	for i in steps.size():
		var number := _text(str(i + 1), 40, Vector2(50, y), Vector2(60, 60))
		number.add_theme_color_override("font_color", Color("4c8dff"))
		_text(steps[i], 23, Vector2(124, y + 4), Vector2(1020, 70), HORIZONTAL_ALIGNMENT_LEFT)
		y += 84.0
	_text(Words.t("Still nothing? This PC's address is %s. Type the address of the other PC here:")
		% (", ".join(addresses) if not addresses.is_empty() else Words.t("(not on a network)")), 21,
		Vector2(50, 480), Vector2(1100, 60), HORIZONTAL_ALIGNMENT_LEFT)
	_add_address_row()
	for c in _page.get_children().slice(-2):
		c.position.y = 556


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
		var word := Label.new()
		word.position = Vector2(-216, 24)
		word.size = Vector2(180, 32)
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_outline(word, 22)
		b.add_child(word)
		_emote_words.append(word)
		_emotes.add_child(b)
	show_language()
	_emotes.visible = false
	add_child(_emotes)
	move_child(_emotes, 0)


## What each picture says to the others, next to its key.
func show_language() -> void:
	var words := [Words.t("Hello!"), Words.t("I love it!"), Words.t("Come to me!"), Words.t("Look at this!"), Words.t("Well done!")]
	for i in _emote_words.size():
		_emote_words[i].text = words[i]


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
## card, and clicking it opens "who is playing". The little house shows whose island it is. A figure is faded while that
## player's connection is lost.
func set_players(roster: Dictionary, my_slot: int, names: Dictionary, colors: Dictionary) -> void:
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
		var figure := _figure(colors[slot], 62)
		figure.position = Vector2(9, 8)
		card.add_child(figure)
		if slot == 0 and roster.size() > 1:  # it is the island of this player
			var house := _icon(ICONS["home"], 34)
			house.position = Vector2(48, 46)
			card.add_child(house)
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
