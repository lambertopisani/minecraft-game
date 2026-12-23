class_name RaceView
extends Control
## What racers see: two buttons to start a race (just for fun, or with a winner), the start
## lights, the place they came in, and everybody together at the end. Only the times
## on the podium are for children who read numbers; nothing else needs reading.

signal race_pressed(kind: int)

const FUN := preload("res://ui/cars/fun.svg")
const CUP := preload("res://ui/cars/cup.svg")
const STAR := preload("res://ui/challenges/star.svg")
const INK := DriveView.INK
const RED := Color("ef4b4b")
const GREEN := Color("4cd08a")
const MEDALS: Array[Color] = [Color("ffd93d"), Color("d5dbe3"), Color("e09a5b"), Color("a9c7f0"), Color("a9c7f0")]
const STEPS: Array[float] = [130.0, 95.0, 70.0, 50.0, 50.0]  # of the podium, in pixels
const END_SECONDS := 9.0

var _start: Array[Button] = []
var _lights: Control
var _lit := 0  # -1 is green
var _end: Control


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for kind in [Race.FOR_FUN, Race.WITH_WINNER]:
		var b := Button.new()
		b.name = "Race%d" % kind
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.anchor_left = 0.5
		b.anchor_right = 0.5
		b.anchor_top = 1.0
		b.anchor_bottom = 1.0
		b.offset_left = 314 + (kind - 1) * 156
		b.offset_right = b.offset_left + 146
		b.offset_top = -136  # below the buttons with the emotes
		b.offset_bottom = -16
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, BasketView._box(Color.WHITE, INK))
		b.pressed.connect(func(): race_pressed.emit(kind))
		b.draw.connect(_draw_start.bind(b, kind))
		add_child(b)
		_start.append(b)
	_lights = Control.new()
	_lights.anchor_left = 0.5
	_lights.anchor_right = 0.5
	_lights.offset_left = -230
	_lights.offset_top = 116
	_lights.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lights.visible = false
	_lights.draw.connect(_draw_lights)
	add_child(_lights)


func show_language() -> void:
	_start[0].tooltip_text = Words.t("Race for fun (1)")
	_start[1].tooltip_text = Words.t("Race with a winner (2)")


func _draw_start(b: Button, kind: int) -> void:
	b.draw_texture_rect(FUN if kind == Race.FOR_FUN else CUP, Rect2(42, 8, 96, 96), false)
	DriveView.draw_key(b, Rect2(8, 64, 48, 48))
	b.draw_string(ThemeDB.fallback_font, Vector2(8, 97), str(kind), HORIZONTAL_ALIGNMENT_CENTER, 48, 28, INK)


## Not while a race is on.
func show_start(on: bool) -> void:
	for b in _start:
		b.visible = on


# ---------- the lights ----------

## lit: how many red ones are on, or -1 for green.
func show_lights(on: bool, lit := 0) -> void:
	_lights.visible = on
	if lit != _lit:
		_lit = lit
		_lights.queue_redraw()


func _draw_lights() -> void:
	_lights.draw_style_box(BasketView._box(Color("33303a"), INK), Rect2(0, 0, 460, 100))
	for i in Race.LIGHTS:
		var at := Vector2(54 + i * 88, 50)
		var colour := GREEN if _lit < 0 else (RED if i < _lit else Color("55515f"))
		_lights.draw_circle(at, 37, INK, true, -1.0, true)
		_lights.draw_circle(at, 32, colour, true, -1.0, true)


# ---------- the finish ----------

## Right when this player finishes: a medal with the place, or a star in a race for fun.
func show_medal(kind: int, place: int) -> void:
	var medal := Control.new()
	medal.anchor_left = 0.5
	medal.anchor_right = 0.5
	medal.offset_top = 250
	medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medal.draw.connect(func():
		if kind == Race.FOR_FUN:
			medal.draw_texture_rect(STAR, Rect2(-130, -130, 260, 260), false)
			return
		for side in [-1, 1]:
			medal.draw_colored_polygon(PackedVector2Array([Vector2(12 * side, 40), Vector2(70 * side, 50), Vector2(84 * side, 160),
				Vector2(52 * side, 136), Vector2(24 * side, 160)]), RED)
		medal.draw_circle(Vector2.ZERO, 96, INK, true, -1.0, true)
		medal.draw_circle(Vector2.ZERO, 87, MEDALS[place - 1], true, -1.0, true)
		medal.draw_string(ThemeDB.fallback_font, Vector2(-90, 42), str(place), HORIZONTAL_ALIGNMENT_CENTER, 180, 120, INK))
	add_child(medal)
	medal.scale = Vector2.ZERO
	var t := medal.create_tween()
	t.tween_property(medal, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(2.4)
	t.tween_property(medal, "scale", Vector2.ZERO, 0.3)
	t.tween_callback(medal.queue_free)


func end_shown() -> bool:
	return is_instance_valid(_end) and not _end.is_queued_for_deletion()


func hide_end() -> void:
	if end_shown():
		_end.queue_free()


## Everybody who finished. racers: [name, colour, seconds], the quickest first. With a winner they
## stand on a podium; otherwise side by side, each with a star.
func show_end(kind: int, racers: Array) -> void:
	hide_end()
	var wins := kind == Race.WITH_WINNER
	var wide := maxf(300.0, racers.size() * 150.0 + 60.0)
	var high := (STEPS[0] if wins else 60.0) + 170.0
	_end = Panel.new()
	_end.add_theme_stylebox_override("panel", BasketView._box(Color(1, 1, 1, 0.95), INK))
	_end.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end.anchor_left = 0.5
	_end.anchor_right = 0.5
	_end.offset_left = -wide / 2.0
	_end.offset_right = wide / 2.0
	_end.offset_top = 112
	_end.offset_bottom = 112 + high
	add_child(_end)
	for i in racers.size():
		var x := 30.0 + _column(i, racers.size(), wins) * 150.0 + (wide - 60.0 - racers.size() * 150.0) / 2.0
		var tall: float = STEPS[i] if wins else 60.0
		var top := high - 16.0 - tall
		var step := Panel.new()
		step.add_theme_stylebox_override("panel", BasketView._box(MEDALS[i] if wins else Color("4cd08a"), INK))
		step.position = Vector2(x + 5, top)
		step.size = Vector2(140, tall)
		step.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_end.add_child(step)
		var figure := TogetherPanel._figure(racers[i][1], 100)
		figure.position = Vector2(x + 25, top - 104)
		_end.add_child(figure)
		_write(racers[i][0], Rect2(x, top - 142, 150, 36), 24)
		if wins:
			_write(str(i + 1), Rect2(x, top + 2, 150, 48), 36)
			if tall > 90.0:
				_write(clock(racers[i][2]), Rect2(x, top + tall - 42, 150, 34), 22)
			if i == 0:
				_put(CUP, Rect2(x + 90, top - 70, 62, 62))
		else:
			_put(STAR, Rect2(x + 48, top + 4, 54, 54))
	_end.pivot_offset = Vector2(wide, high) / 2.0
	_end.scale = Vector2.ZERO
	var t := _end.create_tween()
	t.tween_property(_end, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(END_SECONDS)
	t.tween_property(_end, "scale", Vector2.ZERO, 0.3)
	t.tween_callback(_end.queue_free)


## On a podium the winner stands in the middle, the second on the left.
static func _column(place: int, count: int, wins: bool) -> int:
	if not wins or count < 3 or place > 2:
		return place
	return [1, 0, 2][place]


## 83.4 -> "1:23.4"
static func clock(seconds: float) -> String:
	var tenths := roundi(seconds * 10.0)
	return "%d:%02d.%d" % [tenths / 600, tenths / 10 % 60, tenths % 10]


func _write(text: String, area: Rect2, height: int) -> void:
	var l := Label.new()
	l.text = text
	l.position = area.position
	l.size = area.size
	l.clip_text = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", height)
	l.add_theme_color_override("font_color", INK)
	_end.add_child(l)


func _put(texture: Texture2D, area: Rect2) -> void:
	var t := BasketView._picture(texture, area.size)
	t.position = area.position
	_end.add_child(t)
