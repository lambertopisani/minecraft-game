class_name DriveView
extends Control
## What a child who drives sees: a small map of the track with everybody's car on it, how many
## laps each has driven, and the keys to press. It takes the place of the block bar.
## Nothing here needs reading.

signal out_pressed

const OUT := preload("res://ui/cars/out.svg")
const FLAG := preload("res://ui/cars/flag.svg")
const INK := Color("1d3557")
const MAP := Vector2(236, 190)
const KEY := 58.0

var _map: Control
var _keys: Control
var _out: Button
var goal := 0  # laps of the race that is on, 0 without one
var _cars: Array = []  # [colour, place on the island, laps, is this me]


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map = _corner(Vector2(16, -MAP.y - 16), 0.0)
	_map.draw.connect(_draw_map)
	_keys = _corner(Vector2(-250, -152), 0.5)
	_keys.draw.connect(_draw_keys)
	_out = Button.new()
	_out.name = "GetOut"
	_out.focus_mode = Control.FOCUS_NONE
	_out.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_out.anchor_left = 0.5
	_out.anchor_right = 0.5
	_out.anchor_top = 1.0
	_out.anchor_bottom = 1.0
	_out.offset_left = -10
	_out.offset_right = 300
	_out.offset_top = -152
	_out.offset_bottom = -16
	for state in ["normal", "hover", "pressed"]:
		_out.add_theme_stylebox_override(state, BasketView._box(Color.WHITE, INK))
	_out.pressed.connect(func(): out_pressed.emit())
	_out.draw.connect(_draw_out)
	add_child(_out)
	visible = false


func _corner(at: Vector2, side: float) -> Control:
	var c := Control.new()
	c.anchor_left = side
	c.anchor_right = side
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = at.x
	c.offset_top = at.y
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func show_language() -> void:
	_out.tooltip_text = Words.t("Get out of the car (Space)")


## cars: [colour, place counted from the middle of the island, laps, is this me] for everybody who drives.
func show_cars(cars: Array) -> void:
	_cars = cars
	_map.queue_redraw()


# ---------- the map ----------

func _draw_map() -> void:
	_map.draw_style_box(BasketView._box(Color(1, 1, 1, 0.92), INK), Rect2(Vector2.ZERO, MAP))
	var points := PackedVector2Array()
	var line := RaceTrack.line()
	for i in range(0, line.size(), 6):
		points.append(_on_map(line[i]))
	points.append(points[0])
	_map.draw_polyline(points, INK, 15.0, true)
	_map.draw_polyline(points, Color("8f8a99"), 9.0, true)
	var start := _on_map(Vector2(1, RaceTrack.ROAD_Z))
	_map.draw_line(start - Vector2(0, 8), start + Vector2(0, 8), Color.WHITE, 4.0)
	for c in _cars:
		var at := _on_map(c[1]).clamp(Vector2(14, 14), MAP - Vector2(14, 14))
		_map.draw_circle(at, 13.0 if c[3] else 9.0, INK, true, -1.0, true)
		_map.draw_circle(at, 9.5 if c[3] else 6.0, c[0], true, -1.0, true)
	# The laps of everybody next to the map, mine first and bigger.
	var up := 0.0
	var order := _cars.duplicate()
	order.sort_custom(func(a, b): return a[3] and not b[3])
	for i in order.size():
		var mine: bool = order[i][3]
		var tall := 82.0 if mine else 46.0
		up += tall + 6.0
		_draw_laps(Rect2(MAP.x + 10, MAP.y - up + 6.0, 112 if mine else 84, tall), order[i], mine)


func _on_map(p: Vector2) -> Vector2:
	return (p + Vector2(0, -20)) * 1.32 + MAP / 2.0


func _draw_laps(area: Rect2, car: Array, mine: bool) -> void:
	_map.draw_style_box(BasketView._box(car[0], INK), area)
	var flag := area.size.y * 0.6
	_map.draw_texture_rect(FLAG, Rect2(area.position + Vector2(9, area.size.y * 0.2), Vector2(flag, flag)), false)
	var size := 44 if mine else 26
	var text := "%d/%d" % [mini(car[2], goal), goal] if goal > 0 else str(car[2])
	if goal > 0 and mine:
		size = 30
	elif goal > 0:
		size = 20
	_map.draw_string_outline(ThemeDB.fallback_font, area.position + Vector2(flag + 10, area.size.y / 2.0 + size * 0.36), text,
		HORIZONTAL_ALIGNMENT_CENTER, area.size.x - flag - 16, size, 10, INK)
	_map.draw_string(ThemeDB.fallback_font, area.position + Vector2(flag + 10, area.size.y / 2.0 + size * 0.36), text,
		HORIZONTAL_ALIGNMENT_CENTER, area.size.x - flag - 16, size, Color.WHITE)


# ---------- the keys ----------

func _draw_keys() -> void:
	_keys.draw_style_box(BasketView._box(Color(1, 1, 1, 0.92), INK), Rect2(0, 0, 220, 136))
	for one in [[1, 0, 0.0], [0, 1, -PI / 2], [1, 1, PI], [2, 1, PI / 2]]:
		var at := Vector2(18 + one[0] * (KEY + 5), 7 + one[1] * (KEY + 5))
		draw_key(_keys, Rect2(at, Vector2(KEY, KEY)))
		_keys.draw_set_transform(at + Vector2(KEY, KEY - 6) / 2.0, one[2])
		_keys.draw_colored_polygon(PackedVector2Array([Vector2(0, -15), Vector2(15, 10), Vector2(-15, 10)]),
			Color("2f8f5b") if one[2] == 0.0 else INK)
		_keys.draw_set_transform(Vector2.ZERO)


## A key with a darker edge below, like in the help picture.
static func draw_key(on: Control, area: Rect2) -> void:
	var edge := StyleBoxFlat.new()
	edge.bg_color = INK
	edge.set_corner_radius_all(12)
	on.draw_style_box(edge, area)
	var top := StyleBoxFlat.new()
	top.bg_color = Color("ffe08a")
	top.set_corner_radius_all(9)
	on.draw_style_box(top, Rect2(area.position + Vector2(4, 4), area.size - Vector2(8, 13)))


## The space bar, and somebody who gets out of a car.
func _draw_out() -> void:
	_out.draw_texture_rect(OUT, Rect2(200, 18, 98, 98), false)
	draw_key(_out, Rect2(18, 40, 172, KEY))
	_out.draw_polyline(PackedVector2Array([Vector2(66, 58), Vector2(66, 72), Vector2(142, 72), Vector2(142, 58)]), INK, 6.0)


## A flag with the number of laps.
func celebrate(laps: int) -> void:
	var flag := BasketView._picture(FLAG, Vector2(240, 240))
	flag.position = Vector2(size.x / 2.0 - 120, 150)
	flag.pivot_offset = Vector2(120, 120)
	var number := Label.new()
	number.text = str(laps)
	number.position = Vector2(20, 150)
	number.size = Vector2(220, 120)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.add_theme_font_size_override("font_size", 96)
	number.add_theme_color_override("font_color", Color("ffd93d"))
	number.add_theme_color_override("font_outline_color", INK)
	number.add_theme_constant_override("outline_size", 24)
	flag.add_child(number)
	add_child(flag)
	flag.scale = Vector2.ZERO
	var t := flag.create_tween()
	t.tween_property(flag, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(1.4)
	t.tween_property(flag, "scale", Vector2.ZERO, 0.3)
	t.tween_callback(flag.queue_free)
