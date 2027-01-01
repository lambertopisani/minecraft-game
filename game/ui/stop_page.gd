class_name StopPage
extends CanvasLayer
## What children see when a grown-up lets play end: first a small clock at the
## top that runs empty, and then a sleeping island over the whole window. The
## picture only goes away when the grown-up says so, on their own PC or with the
## lock and the PIN.

signal lock_pressed
signal home_pressed
signal players_pressed  # another child wants to play

const ICONS := TogetherPanel.ICONS
const CLOCK := Vector2(196, 88)

var _clock: Panel
var _pie: Control
var _time: Label
var _cover: ColorRect
var _lock: Control
var _home: Control
var _players: Control
var _again: Label
var _part := 1.0


## Draws with the building blocks of the other pages.
func _init(panel: TogetherPanel) -> void:
	layer = 3
	_clock = Panel.new()
	_clock.add_theme_stylebox_override("panel", panel._box(Color.WHITE, 26, TogetherPanel.INK, 5))
	_clock.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_clock.offset_left = -CLOCK.x / 2
	_clock.offset_right = CLOCK.x / 2
	_clock.offset_top = 108  # below the buttons
	_clock.offset_bottom = 108 + CLOCK.y
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pie = Control.new()
	_pie.position = Vector2(48, 44)
	_pie.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pie.draw.connect(_draw_pie)
	_clock.add_child(_pie)
	_time = Label.new()
	_time.position = Vector2(88, 20)
	_time.size = Vector2(98, 48)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time.add_theme_font_size_override("font_size", 34)
	_time.add_theme_color_override("font_color", TogetherPanel.INK)
	_clock.add_child(_time)
	add_child(_clock)

	_cover = ColorRect.new()
	_cover.color = Color("22335c")
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_cover)
	var middle := Control.new()
	middle.set_anchors_preset(Control.PRESET_CENTER)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.add_child(middle)
	for star in [[-480, -250, 5], [-330, -150, 3], [-190, -290, 4], [30, -260, 3], [420, -90, 4], [520, -270, 5], [-520, 20, 3], [500, 120, 3]]:
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", panel._box(Color("ffe9a8"), star[2]))
		dot.position = Vector2(star[0], star[1])
		dot.size = Vector2.ONE * star[2] * 2
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		middle.add_child(dot)
	var moon := Control.new()
	moon.position = Vector2(250, -200)
	moon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	moon.draw.connect(func():
		moon.draw_circle(Vector2.ZERO, 62, Color("ffe9a8"))
		moon.draw_circle(Vector2(26, -16), 54, _cover.color))
	middle.add_child(moon)
	var island := panel._icon(ICONS["island"], 380)
	island.position = Vector2(-190, -190)
	island.modulate = Color(0.75, 0.8, 1.0)
	middle.add_child(island)
	var sleep := panel._icon(ICONS["sleep"], 130)
	sleep.position = Vector2(90, -210)
	middle.add_child(sleep)
	_home = panel._picture_button(ICONS["home"], Vector2(120, 120), func(): home_pressed.emit())
	_home.position = Vector2(-60, 200)
	middle.add_child(_home)
	_players = panel._text_button(Words.t("Somebody else plays"), Vector2(420, 96), func(): players_pressed.emit())
	_players.position = Vector2(-210, 176)
	middle.add_child(_players)
	_again = Label.new()
	_again.position = Vector2(-400, 282)
	_again.size = Vector2(800, 44)
	_again.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_again.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_again.add_theme_font_size_override("font_size", 28)
	_again.add_theme_color_override("font_color", Color("ffe9a8"))
	middle.add_child(_again)
	_lock = panel._text_button("", Vector2(96, 96), func(): lock_pressed.emit())
	var picture := panel._icon(ICONS["lock"], 76)
	picture.position = Vector2(10, 10)
	_lock.add_child(picture)
	_lock.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_lock.offset_left = -120
	_lock.offset_top = -120
	_lock.offset_right = -24
	_lock.offset_bottom = -24
	_cover.add_child(_lock)
	hide_all()


func hide_all() -> void:
	_clock.visible = false
	_cover.visible = false


func show_clock(seconds: float, whole: float) -> void:
	_cover.visible = false
	_clock.visible = true
	var left := ceili(maxf(seconds, 0.0))
	_time.text = "%d:%02d" % [left / 60, left % 60]
	_part = clampf(seconds / whole, 0.0, 1.0)
	_pie.queue_redraw()


## `mine`: this PC is the one that was paused, so the lock can wake it up. On a
## visitor's PC there is the way home instead.
## `again`: only the time of the child who plays here is up, so another one can go on. Says when
## this child may play again.
func show_frozen(mine: bool, again = null) -> void:
	_clock.visible = false
	_cover.visible = true
	_lock.visible = mine
	_home.visible = not mine
	_players.visible = again != null
	(_players as Button).text = Words.t("Somebody else plays")  # the language may have changed
	_again.text = again if again != null else ""


func covers() -> bool:
	return _cover.visible


## Nothing below the picture hears the keyboard.
func _input(event: InputEvent) -> void:
	if covers() and event is InputEventKey:
		get_viewport().set_input_as_handled()


func _draw_pie() -> void:
	_pie.draw_circle(Vector2.ZERO, 32, Color("e3e6ec"))
	if _part > 0.0:
		var points := PackedVector2Array([Vector2.ZERO])
		var steps := maxi(2, int(48 * _part))
		for i in steps + 1:
			points.append(Vector2.UP.rotated(-TAU * _part * i / steps) * 32)
		_pie.draw_colored_polygon(points, Color("ff9a3c"))
	_pie.draw_arc(Vector2.ZERO, 32, 0, TAU, 48, TogetherPanel.INK, 5, true)
