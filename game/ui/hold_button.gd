class_name HoldButton
extends TextureButton
## A button that only works when it is held down for two seconds, while a ring
## fills around it. A quick or accidental click does nothing.

signal held

const SECONDS := 2.0

var _time := 0.0


func _process(delta: float) -> void:
	advance(delta, button_pressed and is_hovered())


func advance(delta: float, holding: bool) -> void:
	if _time >= SECONDS:
		return  # done; this button works once
	var before := _time
	_time = _time + delta if holding else 0.0
	if _time != before:
		queue_redraw()
	if _time >= SECONDS:
		held.emit()


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 + 12.0
	draw_arc(c, r, 0.0, TAU, 64, Color(TogetherPanel.INK, 0.15), 14.0, true)
	if _time > 0.0:
		draw_arc(c, r, -PI / 2, -PI / 2 + TAU * minf(_time / SECONDS, 1.0), 64, Color("ef4b4b"), 14.0, true)
