class_name Hud
extends CanvasLayer
## Everything drawn on top of the 3D world: the loading screen, the picture
## bar of blocks, the aiming dot, the Undo and Help buttons, the help picture and
## the "click to play" card.
##
## Built in code so it is easy to read and change. Everything a child clicks is
## at least 80 pixels big.

signal block_selected(index: int)
signal undo_pressed
signal help_pressed
signal together_pressed
signal islands_pressed
signal challenges_pressed
signal look_pressed
signal step_back_pressed

const SLOT := 80
const HELP_PICTURES := {
	"en": preload("res://ui/help/help_picture.png"), "es": preload("res://ui/help/help_picture_es.png"),
}
const HELP_BUTTONS := {
	"en": preload("res://ui/help/help_button.png"), "es": preload("res://ui/help/help_button_es.png"),
}
const FRIENDS := preload("res://ui/together/friends.svg")
const ISLAND := preload("res://ui/together/island.svg")
const HEART := preload("res://ui/together/heart.svg")
const WHEEL := preload("res://ui/cars/wheel.svg")
const CHALLENGES := preload("res://ui/challenges/button.svg")
const EYE := preload("res://ui/challenges/eye.svg")
const STEP_BACK := preload("res://ui/together/step_back.svg")
const STAR := preload("res://ui/challenges/star.svg")
const MOUSE := preload("res://ui/together/mouse.svg")
const GROUP_ICONS: Array[Texture2D] = [
	preload("res://ui/together/nature.svg"), preload("res://ui/together/colours.svg"),
	preload("res://ui/together/places.svg"),
]

var _dot: ColorRect
var _pet: TextureRect
var _wheel: TextureRect
var _loading: Control
var _loading_bar: ProgressBar
var _loading_label: Label
var _bar: HBoxContainer
var _slots: Array[Panel] = []
var _group_tabs: Array[Panel] = []
## Places in Blocks.PALETTE that are left out of the bar now -> true. See ui/basket_view.gd.
var not_in_bar := {}
var selected := 0
var _click_card: Control
var _help: Control
var _help_picture: TextureRect
var _help_button: TextureButton
var _undo_button: Button
var _islands_button: TextureButton
var _friends_button: TextureButton
var _challenges_button: TextureButton
var _tracker: ChallengeTracker
var _step_back_button: Button
var _look_button: Button
var _fps: Label
## Extra line under the fps counter (start-up timings), shown with F3.
var stats_text := ""
## Line about shared play, also shown with F3.
var net_text := ""
var _fly: Label
var _normal_style: StyleBoxFlat
var _selected_style: StyleBoxFlat


func _ready() -> void:
	_build_loading()
	_build_crosshair()
	_build_undo()
	_build_click_card()
	_build_islands_button()
	_build_views()
	_build_help_button()
	_build_friends_button()
	_build_challenges()
	_build_help()
	_fps = Label.new()
	_fps.position = Vector2(250, 108)
	_fps.visible = false
	_fps.add_theme_font_size_override("font_size", 20)
	_fps.add_theme_color_override("font_outline_color", Color.BLACK)
	_fps.add_theme_constant_override("outline_size", 6)
	add_child(_fps)
	_fly = Label.new()
	_fly.visible = false
	_fly.position = Vector2(728, 108)
	_fly.add_theme_font_size_override("font_size", 26)
	_fly.add_theme_color_override("font_outline_color", Color("1d3557"))
	_fly.add_theme_constant_override("outline_size", 8)
	add_child(_fly)
	show_language()


func _process(_delta: float) -> void:
	if _fps.visible:
		_fps.text = "%d fps\n%s\n%s" % [Engine.get_frames_per_second(), stats_text, net_text]


## Puts everything that stays on the screen in the language of the game.
func show_language() -> void:
	_fly.text = Words.t("~ flying ~")
	_undo_button.tooltip_text = Words.t("Undo (Ctrl+Z)")
	_islands_button.tooltip_text = Words.t("Islands")
	_friends_button.tooltip_text = Words.t("Play together (P)")
	_challenges_button.tooltip_text = Words.t("Challenges (R)")
	_step_back_button.tooltip_text = Words.t("From further back (Tab)")
	_look_button.tooltip_text = Words.t("See all of it (G)")
	_help_button.texture_normal = HELP_BUTTONS[Words.language]
	_help_picture.texture = HELP_PICTURES[Words.language]


# ---------- loading screen ----------

func _build_loading() -> void:
	_loading = ColorRect.new()
	_loading.color = Color("8fd3ff")
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(520, 140)
	box.position = Vector2(-260, -70)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_loading_label = Label.new()
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_label.add_theme_font_size_override("font_size", 40)
	_loading_label.add_theme_color_override("font_color", Color("1d3557"))
	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size = Vector2(520, 36)
	_loading_bar.show_percentage = false
	box.add_child(_loading_label)
	box.add_child(_loading_bar)
	_loading.add_child(box)
	add_child(_loading)


func set_loading(text: String, fraction: float) -> void:
	_loading.visible = true
	move_child(_loading, get_child_count() - 1)  # always on top
	_loading.get_child(0).visible = true
	_loading_label.text = text
	_loading_bar.value = fraction * 100.0


func hide_loading() -> void:
	_loading.visible = false


## Plain sky behind the menu while no island is open.
func show_sky() -> void:
	set_loading("", 0.0)
	_loading.get_child(0).visible = false


# ---------- aiming dot ----------

func _build_crosshair() -> void:
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.9)
	dot.size = Vector2(8, 8)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position = Vector2(-4, -4)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dot)
	_dot = dot
	_pet = _aim_picture(HEART, 26)
	_wheel = _aim_picture(WHEEL, 34)


func _aim_picture(texture: Texture2D, half: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = texture
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_anchors_preset(Control.PRESET_CENTER)
	t.offset_left = -half
	t.offset_top = -half
	t.offset_right = half
	t.offset_bottom = half
	t.visible = false
	add_child(t)
	return t


## The aiming dot becomes a heart on an animal, because a click pets it, and a steering
## wheel on a race car, because a click gets in.
func show_aim(on_animal: bool, on_car: bool, building: bool) -> void:
	_dot.visible = building and not on_animal and not on_car
	_pet.visible = on_animal
	_wheel.visible = on_car


## Without the block bar and Undo while the player drives a car.
func show_building(on: bool) -> void:
	_bar.visible = on
	_undo_button.visible = on
	_step_back_button.visible = on
	_look_button.visible = on


# ---------- picture bar ----------

func build_bar(icons: Array[Texture2D]) -> void:
	_normal_style = StyleBoxFlat.new()
	_normal_style.bg_color = Color(0, 0, 0, 0.35)
	_normal_style.set_corner_radius_all(10)
	_normal_style.set_border_width_all(3)
	_normal_style.border_color = Color(1, 1, 1, 0.35)
	_selected_style = _normal_style.duplicate()
	_selected_style.border_color = Color("ffd93d")
	_selected_style.set_border_width_all(6)
	_selected_style.bg_color = Color(1, 1, 1, 0.3)

	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 6)
	_bar.anchor_left = 0.5
	_bar.anchor_right = 0.5
	_bar.anchor_top = 1.0
	_bar.anchor_bottom = 1.0
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.offset_top = -SLOT - 18
	_bar.offset_bottom = -18
	for g in GROUP_ICONS.size():
		_group_tabs.append(_bar_slot(GROUP_ICONS[g], CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, Blocks.GROUPS[g]))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(18, 0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(gap)
	for i in icons.size():
		_slots.append(_bar_slot(icons[i], CanvasItem.TEXTURE_FILTER_NEAREST, i))
	add_child(_bar)


## One square of the bar. Clicking it chooses the block at `index`; the tab of
## a group chooses the group's first block.
func _bar_slot(icon: Texture2D, filter: CanvasItem.TextureFilter, index: int) -> Panel:
	var slot := Panel.new()
	slot.custom_minimum_size = Vector2(SLOT, SLOT)
	slot.add_theme_stylebox_override("panel", _normal_style)
	var pic := TextureRect.new()
	pic.texture = icon
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.offset_left = 10
	pic.offset_top = 10
	pic.offset_right = -10
	pic.offset_bottom = -10
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.texture_filter = filter
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(pic)
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slot.gui_input.connect(_on_slot_input.bind(index))
	_bar.add_child(slot)
	return slot


func select(index: int) -> void:
	selected = index
	var group := Blocks.group_of(index)
	for g in _group_tabs.size():
		_group_tabs[g].add_theme_stylebox_override("panel", _selected_style if g == group else _normal_style)
	for i in _slots.size():
		_slots[i].visible = Blocks.group_of(i) == group and not not_in_bar.get(i, false)
		_slots[i].add_theme_stylebox_override("panel", _selected_style if i == index else _normal_style)


func _on_slot_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		block_selected.emit(index)


# ---------- undo ----------

func _build_undo() -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(84, 80)
	b.position = Vector2(120, 12)
	_undo_button = b
	b.focus_mode = Control.FOCUS_NONE
	var icon := _UndoIcon.new()
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(icon)
	b.pressed.connect(func(): undo_pressed.emit())
	add_child(b)


## A curved arrow pointing back, drawn with lines so no image file is needed.
class _UndoIcon extends Control:
	func _draw() -> void:
		var c := size / 2.0 + Vector2(4, 4)
		var r := minf(size.x, size.y) * 0.28
		draw_arc(c, r, PI * 1.05, PI * 2.25, 24, Color.WHITE, 7.0, true)
		var tip := c + Vector2(cos(PI * 1.05), sin(PI * 1.05)) * r
		draw_colored_polygon(PackedVector2Array([
			tip + Vector2(-12, -2), tip + Vector2(10, -6), tip + Vector2(0, 14)]), Color.WHITE)


# ---------- looking from further back ----------

## On the left above the block bar, each with its key.
func _build_views() -> void:
	_step_back_button = _view_button(STEP_BACK, "Tab", -294, func(): step_back_pressed.emit())
	_step_back_button.name = "StepBack"
	_look_button = _view_button(EYE, "G", -200, func(): look_pressed.emit())
	_look_button.name = "SeeAll"
	show_stepped_back(false)


func _view_button(icon: Texture2D, key: String, y: float, action: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	b.offset_left = 14
	b.offset_right = 14 + 84
	b.offset_top = y
	b.offset_bottom = y + 84
	var pic := TextureRect.new()
	pic.texture = icon
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.position = Vector2(14, 4)
	pic.size = Vector2(56, 52)
	b.add_child(pic)
	var l := Label.new()
	l.text = key
	l.position = Vector2(0, 53)
	l.size = Vector2(84, 28)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color("1d3557"))
	b.add_child(l)
	b.pressed.connect(action)
	add_child(b)
	_paint(b, Color(1, 1, 1, 0.85))
	return b


func _paint(b: Button, color: Color) -> void:
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = color if state == "normal" else Color("fff3c4")
		box.set_corner_radius_all(18)
		box.set_border_width_all(4)
		box.border_color = Color("1d3557")
		b.add_theme_stylebox_override(state, box)


func show_stepped_back(on: bool) -> void:
	_paint(_step_back_button, Color("ffd93d") if on else Color(1, 1, 1, 0.85))


# ---------- click to play ----------

func _build_click_card() -> void:
	_click_card = ColorRect.new()
	(_click_card as ColorRect).color = Color(0, 0, 0, 0.35)
	_click_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_click_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()  # a mouse with its left button lit up
	pic.texture = MOUSE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_preset(Control.PRESET_CENTER)
	pic.offset_left = -90
	pic.offset_top = -90
	pic.offset_right = 90
	pic.offset_bottom = 90
	_click_card.add_child(pic)
	add_child(_click_card)


func show_click_card(show_it: bool) -> void:
	_click_card.visible = show_it


# ---------- help ----------

## Added after the "click to play" card, so the button stays bright on top of it.
func _build_help_button() -> void:
	var b := TextureButton.new()
	_help_button = b
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	b.position = Vector2(216, 12)
	b.size = Vector2(170, 82)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(func(): help_pressed.emit())
	add_child(b)


## Opens the page with all the islands.
func _build_islands_button() -> void:
	var b := TextureButton.new()
	b.texture_normal = ISLAND
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.position = Vector2(14, 6)
	b.size = Vector2(92, 92)
	_islands_button = b
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(func(): islands_pressed.emit())
	add_child(b)


## Opens the "play together" window (ui/together_panel.gd).
func _build_friends_button() -> void:
	var b := TextureButton.new()
	b.texture_normal = FRIENDS
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.position = Vector2(400, 6)
	b.size = Vector2(92, 92)
	_friends_button = b
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(func(): together_pressed.emit())
	add_child(b)


## Opens the page with the challenges. Below it is the one that is open now.
func _build_challenges() -> void:
	var b := TextureButton.new()
	b.texture_normal = CHALLENGES
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.position = Vector2(508, 8)
	b.size = Vector2(90, 90)
	_challenges_button = b
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(func(): challenges_pressed.emit())
	add_child(b)
	_tracker = ChallengeTracker.new()
	_tracker.pressed.connect(func(): challenges_pressed.emit())
	add_child(_tracker)


## Null when no challenge is open.
func show_challenge(run: ChallengeRun, with_words: bool) -> void:
	_tracker.show_run(run, with_words)


## A star with the picture of the challenge, or a cup, with confetti and the points it gave.
## The game goes on meanwhile.
static func celebrate(layer: CanvasLayer, prize: Texture2D, picture: Control = null, points := 0) -> void:
	var all := Control.new()
	all.set_anchors_preset(Control.PRESET_FULL_RECT)
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(all)
	var middle := layer.get_viewport().get_visible_rect().size / 2.0 - Vector2(0, 90)
	for color in NetProtocol.COLORS.slice(0, 5):
		var confetti := CPUParticles2D.new()
		confetti.position = middle
		confetti.amount = 24
		confetti.one_shot = true
		confetti.explosiveness = 0.9
		confetti.lifetime = 2.8
		confetti.spread = 180.0
		confetti.initial_velocity_min = 180.0
		confetti.initial_velocity_max = 520.0
		confetti.gravity = Vector2(0, 420)
		confetti.angular_velocity_max = 400.0
		confetti.scale_amount_min = 9.0
		confetti.scale_amount_max = 16.0
		confetti.color = color
		all.add_child(confetti)
		confetti.emitting = true
	var star := TextureRect.new()
	star.texture = prize
	star.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	star.size = Vector2(320, 320)
	star.position = middle - star.size / 2.0
	star.pivot_offset = star.size / 2.0
	all.add_child(star)
	if picture:
		picture.size = Vector2(120, 80)
		picture.position = Vector2(100, 130)
		star.add_child(picture)
	if points > 0:
		var gain := PointsView.gain(points, 64)
		gain.position = Vector2(70, 310)
		star.add_child(gain)
	star.scale = Vector2.ZERO
	var t := star.create_tween()
	t.tween_property(star, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(2.0)
	t.tween_property(star, "scale", Vector2.ZERO, 0.4)
	t.tween_callback(all.queue_free)


## The picture of the keys. The dark sheet behind it catches clicks, so nothing
## underneath can be pressed by accident while it is open.
func _build_help() -> void:
	_help = ColorRect.new()
	(_help as ColorRect).color = Color(0.05, 0.14, 0.26, 0.45)
	_help.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help.visible = false
	var pic := TextureRect.new()
	_help_picture = pic
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_preset(Control.PRESET_CENTER)
	pic.offset_left = -640
	pic.offset_top = -360
	pic.offset_right = 640
	pic.offset_bottom = 360
	_help.add_child(pic)
	# The H key and red cross are part of the picture; this makes them clickable.
	var close := Button.new()
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close.position = Vector2(1096, 48)
	close.size = Vector2(128, 68)
	close.pressed.connect(func(): help_pressed.emit())
	pic.add_child(close)
	add_child(_help)


func show_help(on: bool) -> void:
	_help.visible = on
	if on:
		move_child(_help, get_child_count() - 1)  # always on top


func help_open() -> bool:
	return _help.visible


func toggle_fps() -> void:
	_fps.visible = not _fps.visible


func show_flying(on: bool) -> void:
	_fly.visible = on
