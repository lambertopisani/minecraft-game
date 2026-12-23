class_name BasketView
extends Control
## What a child who collects sees: the basket button, how many of each block are
## left in the picture bar, what was just picked up, and where to find more of a
## block that is used up. Nothing here needs reading.

signal pressed

const BASKET := preload("res://ui/basket/basket.svg")
const PICK := preload("res://ui/basket/pick.svg")
const BRICKS := preload("res://ui/basket/bricks.svg")
const TRUNK := preload("res://ui/basket/trunk.svg")
const INK := Color("1d3557")
## Which island has these. Other blocks are found on a meadow.
const FROM := {
	Blocks.SAND: Landscapes.BEACH, Blocks.PALM: Landscapes.BEACH, Blocks.SNOW: Landscapes.SNOW,
	Blocks.ICE: Landscapes.SNOW, Blocks.PINE: Landscapes.SNOW, Blocks.CACTUS: Landscapes.DESERT,
	Blocks.ROAD: Landscapes.RACE_TRACK, Blocks.CHEQUERED: Landscapes.RACE_TRACK,
}

var _hud: Hud
var _button: Button
var _ring_on: StyleBoxFlat
var _ring_off: StyleBoxFlat
var _aim: TextureRect
var _counts: Array[Label] = []
var _got: Control  # "+4", on its way up
var _card: Panel
var _card_source: Control
var _card_block: TextureRect
var _card_for := -1


func _init(hud: Hud) -> void:
	_hud = hud
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring_off = _box(Color.WHITE, INK)
	_ring_on = _box(Color("ffd93d"), INK)
	_button = Button.new()
	_button.name = "Basket"
	_button.position = Vector2(612, 6)
	_button.size = Vector2(94, 94)
	_button.focus_mode = Control.FOCUS_NONE
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_button.pressed.connect(func(): pressed.emit())
	var picture := _picture(BASKET, Vector2(82, 82))
	picture.position = Vector2(6, 6)
	_button.add_child(picture)
	add_child(_button)
	_aim = _picture(PICK, Vector2(60, 60))
	_aim.set_anchors_preset(Control.PRESET_CENTER)
	_aim.offset_left = -30
	_aim.offset_top = -30
	_aim.offset_right = 30
	_aim.offset_bottom = 30
	_aim.visible = false
	add_child(_aim)
	_build_card()
	show_button(false, true)


static func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(4)
	s.set_corner_radius_all(24)
	return s


static func _picture(texture: Texture2D, area: Vector2, filter := CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS) -> TextureRect:
	var t := TextureRect.new()
	t.texture = texture
	t.texture_filter = filter
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size = area
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func show_language() -> void:
	_button.tooltip_text = Words.t("Collect things to build with (T)")


## The button is on a yellow card while the child collects. It is not there during a challenge.
func show_button(on: bool, there: bool) -> void:
	_button.visible = there
	for state in ["normal", "hover", "pressed"]:
		_button.add_theme_stylebox_override(state, _ring_on if on else _ring_off)


## The aiming dot becomes a basket on something to pick.
func show_aim(on: bool) -> void:
	_aim.visible = on
	if on:
		_hud._dot.visible = false


# ---------- numbers in the picture bar ----------

## Null shows the bar with all blocks, without numbers.
func show_basket(basket: Basket) -> void:
	if _counts.is_empty():
		for slot in _hud._slots:
			_counts.append(_number(slot))
	for i in _counts.size():
		var block := Blocks.PALETTE[i]
		var have := basket.count(block) if basket else 0
		_counts[i].text = str(have)
		_counts[i].visible = have > 0
		_hud._slots[i].get_child(0).modulate.a = 1.0 if basket == null or have > 0 else 0.4
		_hud.not_in_bar[i] = basket != null and not Basket.holds(block)
	_hud.select(_hud.selected)


static func _number(slot: Panel) -> Label:
	var n := Label.new()
	n.set_anchors_preset(Control.PRESET_FULL_RECT)
	n.offset_right = -8
	n.offset_bottom = 2
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	n.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_theme_font_size_override("font_size", 28)
	n.add_theme_color_override("font_outline_color", INK)
	n.add_theme_constant_override("outline_size", 10)
	slot.add_child(n)
	return n


## "+4" with the picture of the block goes up from the middle of the screen.
func show_got(block: int, how_many: int) -> void:
	var index := Blocks.PALETTE.find(block)
	if is_instance_valid(_got):
		_got.queue_free()
	var row := HBoxContainer.new()
	_got = row
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.text = "+%d" % how_many
	label.add_theme_font_size_override("font_size", 44)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", 14)
	row.add_child(label)
	var icon := _picture(_icon(index), Vector2(56, 56), CanvasItem.TEXTURE_FILTER_NEAREST)
	icon.custom_minimum_size = Vector2(56, 56)
	row.add_child(icon)
	add_child(row)
	row.position = size / 2.0 + Vector2(44, -70)
	var t := row.create_tween()
	t.tween_property(row, "position:y", row.position.y - 70.0, 1.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(row, "modulate:a", 0.0, 0.4).set_delay(0.6)
	t.tween_callback(row.queue_free)


func _icon(index: int) -> Texture2D:
	return (_hud._slots[index].get_child(0) as TextureRect).texture


# ---------- where to find more ----------

func _build_card() -> void:
	_card = Panel.new()
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", _box(Color("f4faff"), INK))
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 1.0
	_card.anchor_bottom = 1.0
	_card.offset_left = -140
	_card.offset_right = 140
	_card.offset_top = -218
	_card.offset_bottom = -112
	var arrow := _picture(TogetherPanel.ICONS["back"], Vector2(56, 56))
	arrow.flip_h = true
	arrow.position = Vector2(124, 25)
	_card.add_child(arrow)
	_card_block = _picture(null, Vector2(66, 66), CanvasItem.TEXTURE_FILTER_NEAREST)
	_card_block.position = Vector2(196, 20)
	_card.add_child(_card_block)
	_card.visible = false
	add_child(_card)


## A picture of where this block comes from. -1 hides it.
func show_source(block: int) -> void:
	_card.visible = block >= 0
	if block < 0 or block == _card_for:
		return
	_card_for = block
	if _card_source:
		_card_source.queue_free()
	var area := Vector2(96, 82)
	if Finds.KINDS.has(block) and Finds.is_flower(Finds.KINDS.find(block)):
		_card_source = _Flower.new(Blocks.DEFS[block]["top"][1])
		_card_source.size = area
	else:
		var texture: Texture2D = IslandPages.LANDSCAPES[FROM.get(block, Landscapes.MEADOW)]
		if block == Blocks.PLANKS:
			texture = TRUNK
		elif block == Blocks.BRICK:
			texture = BRICKS
		_card_source = _picture(texture, area)
	_card_source.position = Vector2(18, 12)
	_card_source.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_card_source)
	_card_block.texture = _icon(Blocks.PALETTE.find(block))


## The child tried to use a block that is not there.
func shake_card() -> void:
	_card.pivot_offset = _card.size / 2.0
	var t := _card.create_tween()
	for angle in [0.08, -0.08, 0.05, 0.0]:
		t.tween_property(_card, "rotation", angle, 0.07)


class _Flower extends Control:
	var _colour: Color

	func _init(colour: Color) -> void:
		_colour = colour

	func _draw() -> void:
		var top := Vector2(size.x / 2.0, size.y * 0.36)
		draw_line(top, Vector2(top.x, size.y), INK, 12.0)
		draw_line(top, Vector2(top.x, size.y - 3.0), Color("3f9e45"), 6.0)
		for ink in [true, false]:
			for i in 5:
				draw_circle(top + Vector2.from_angle(TAU * i / 5.0 - PI / 2.0) * 16.0, 13.0 if ink else 10.0, INK if ink else _colour, true, -1.0, true)
		draw_circle(top, 11.0, INK, true, -1.0, true)
		draw_circle(top, 8.0, Color("ff9a3c") if _colour.is_equal_approx(Color("ffd93d")) else Color("ffd93d"), true, -1.0, true)
