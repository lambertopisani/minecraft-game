class_name ChallengeTracker
extends Panel
## The card on the left of the game screen: which challenge is open, and how far
## it is. Clicking it opens the page with all challenges.

signal pressed
## Look at all of the model or picture from further away.
signal look_pressed

const MOST_DOTS := 12
const EYE := preload("res://ui/challenges/eye.svg")

var _picture: ChallengePicture
var _dots: _Dots
var _words: Label
var _shown := ""
var _look: TextureButton
var _look_key: Label


func _init() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("f4faff")
	style.set_corner_radius_all(18)
	style.set_border_width_all(4)
	style.border_color = ChallengePicture.INK
	add_theme_stylebox_override("panel", style)
	position = Vector2(14, 112)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			pressed.emit())
	_dots = _Dots.new()
	_dots.position = Vector2(12, 104)
	_dots.size = Vector2(196, 44)
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dots)
	_words = Label.new()
	_words.position = Vector2(14, 150)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.size = Vector2(194, 0)
	_words.add_theme_font_size_override("font_size", 17)
	_words.add_theme_color_override("font_color", ChallengePicture.INK)
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_words)
	_look = TextureButton.new()
	_look.texture_normal = EYE
	_look.ignore_texture_size = true
	_look.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_look.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_look.size = Vector2(80, 80)
	_look.focus_mode = Control.FOCUS_NONE
	_look.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_look.pressed.connect(func(): look_pressed.emit())
	add_child(_look)
	_look_key = Label.new()
	_look_key.text = "G"
	_look_key.add_theme_font_size_override("font_size", 28)
	_look_key.add_theme_color_override("font_outline_color", ChallengePicture.INK)
	_look_key.add_theme_constant_override("outline_size", 8)
	add_child(_look_key)
	visible = false


## Null hides it. Only children who read get the words.
func show_run(run: ChallengeRun, with_words: bool) -> void:
	visible = run != null
	if run == null:
		_shown = ""
		return
	var key: String = run.challenge["id"]
	if key != _shown:
		_shown = key
		if _picture:
			_picture.queue_free()
		_picture = ChallengePicture.new(run.challenge)
		_picture.position = Vector2(14, 12)
		_picture.size = Vector2(192, 84)
		add_child(_picture)
	_words.visible = with_words
	_words.text = Words.t(run.challenge["say"]["en"]) if with_words else ""
	size = Vector2(220, 158)
	if with_words:
		_words.size.x = 194
		size.y = _words.position.y + _words.get_line_count() * _words.get_line_height() + 16.0
	_look.visible = run.box().has_volume()
	_look_key.visible = _look.visible
	_look.position = Vector2(8, size.y + 8)
	_look_key.position = Vector2(96, size.y + 28)
	_dots.colours = _colours(run)
	_dots.progress = run.progress
	_dots.total = run.total if not run.is_free_canvas() else 0
	_dots.queue_redraw()


## One colour per dot, and whether it is done. Blocks get dots in their own colour.
func _colours(run: ChallengeRun) -> Array:
	var out := []
	if run.goal["type"] == "place":
		for name in run.goal["blocks"]:
			var block := Challenges.block(name)
			var have := run.mine.values().count(block)
			for i in int(run.goal["blocks"][name]):
				out.append([ChallengePicture.colour(block), i < have])
	elif run.goal["type"] == "pattern":
		var row := run.row()
		for i in row.size():
			out.append([ChallengePicture.colour(row[i]), i < run.progress])
	else:
		for i in run.total:
			out.append([Color("ffd93d"), i < run.progress])
	return out


class _Dots extends Control:
	var colours := []
	var progress := 0
	var total := 1

	func _draw() -> void:
		if total == 0:
			return
		if total > MOST_DOTS:
			var count := "%d/%d" % [progress, total]
			var bar := size.x - 8.0 - ThemeDB.fallback_font.get_string_size("%d/%d" % [total, total],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			draw_rect(Rect2(0, 10, bar, 24), ChallengePicture.INK)
			draw_rect(Rect2(3, 13, bar - 6, 18), Color.WHITE)
			draw_rect(Rect2(3, 13, (bar - 6) * progress / total, 18), Color("ffd93d"))
			draw_string(ThemeDB.fallback_font, Vector2(bar + 8, 30), count,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 22, ChallengePicture.INK)
			return
		var rows := 1 if total <= 6 else 2
		var in_row := ceili(float(total) / rows)
		var step := minf(32.0, size.x / in_row) if rows == 1 else 22.0
		for i in total:
			var middle := Vector2(size.x / 2.0 + (i % in_row - (in_row - 1) / 2.0) * step,
				22.0 if rows == 1 else 11.0 + 22.0 * (i / in_row))
			draw_circle(middle, step * 0.44, ChallengePicture.INK)
			draw_circle(middle, step * 0.33, colours[i][0] if colours[i][1] else colours[i][0].lerp(Color.WHITE, 0.8))
