class_name PointsView
extends Control
## The points of who is playing: the button at the top with their cup, "+20" when some are
## earned, and the page with the cups. Pictures and numbers only, for children who do not read yet.

signal pressed

const POINT := preload("res://ui/points/point.svg")
const NO_CUP := preload("res://ui/points/cup_none.svg")
const CUPS := {
	"bronze": preload("res://ui/points/cup_bronze.svg"), "silver": preload("res://ui/points/cup_silver.svg"),
	"gold": preload("res://ui/points/cup_gold.svg"),
}
const INK := Color("1d3557")

var button: Button
var _cup: TextureRect
var _number: Label
var _shown := -1


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	button = Button.new()
	button.name = "Points"
	button.position = Vector2(720, 12)
	button.size = Vector2(104, 84)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, BasketView._box(Color.WHITE if state == "normal" else Color("fff3c4"), INK))
	button.pressed.connect(func(): pressed.emit())
	add_child(button)
	_cup = _picture(NO_CUP, 46, Vector2(5, 19))
	button.add_child(_cup)
	button.add_child(_picture(POINT, 32, Vector2(59, 9)))
	_number = Label.new()
	_number.position = Vector2(49, 40)
	_number.size = Vector2(52, 34)
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number.add_theme_color_override("font_color", INK)
	_number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(_number)


static func _picture(texture: Texture2D, side: float, at := Vector2.ZERO) -> TextureRect:
	var t := BasketView._picture(texture, Vector2.ONE * side)
	t.position = at
	return t


## The picture of the best cup for this many points.
static func cup_picture(points: int) -> Texture2D:
	return CUPS.get(Points.cup(Points.cups(points)), NO_CUP)


func show_language() -> void:
	button.tooltip_text = Words.t("Points and cups")


func show_points(points: int) -> void:
	if points == _shown:
		return
	_shown = points
	_cup.texture = cup_picture(points)
	_number.text = str(points)
	_number.add_theme_font_size_override("font_size", 24 if points < 1000 else 19)


## "+20" under the button, on its way up into it.
func show_gain(points: int) -> void:
	var row := gain(points, 44)
	row.position = Vector2(714, 190)
	add_child(row)
	var t := row.create_tween()
	t.tween_interval(0.8)
	t.tween_property(row, "position:y", 104.0, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(row, "modulate:a", 0.0, 0.3).set_delay(0.5)
	t.tween_callback(row.queue_free)


static func gain(points: int, size: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = "+%d" % points
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", 14)
	row.add_child(label)
	var icon := _picture(POINT, size * 1.2)
	icon.custom_minimum_size = icon.size
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	return row


# ---------- the page ----------

## Everything this player has, and how far the next cup is.
static func show_page(panel: TogetherPanel, id: String) -> void:
	var points := panel.profiles.points_of(id)
	var have := Points.cups(points)
	panel._new_page("points")
	panel._ask("Your points and your cups!")
	var page := panel._page
	var wide := TogetherPanel.PAGE.x
	if not panel.profiles.player(id).is_empty():
		page.add_child(_picture(panel._portrait(panel.profiles.player(id)), 110, Vector2(40, 28)))
	page.add_child(_picture(POINT, 84, Vector2(196, 40)))
	panel._text(str(points), 64, Vector2(296, 36), Vector2(260, 90), HORIZONTAL_ALIGNMENT_LEFT)
	page.add_child(_picture(ChallengePages.ART["star"], 84, Vector2(570, 38)))
	panel._text(str(panel.profiles.stars_of(id).size()), 64, Vector2(668, 36), Vector2(180, 90), HORIZONTAL_ALIGNMENT_LEFT)
	for i in Points.CUPS.size():
		var x := 130.0 + 280.0 * i
		page.add_child(_picture(CUPS[Points.CUPS[i]] if have > i else NO_CUP, 200, Vector2(x, 164)))
		page.add_child(_picture(POINT, 34, Vector2(x + 46, 376)))
		panel._text(str(Points.CUP_POINTS[i]), 32, Vector2(x + 88, 370), Vector2(90, 46), HORIZONTAL_ALIGNMENT_LEFT)
	if Points.gold_cups(points) > 1:
		panel._text("x%d" % Points.gold_cups(points), 52, Vector2(886, 230), Vector2(140, 70), HORIZONTAL_ALIGNMENT_LEFT)
	# How far the next cup is: a bar that fills, with that cup at its end.
	var from := Points.needed(have) if have > 0 else 0
	var to := Points.needed(have + 1)
	var bar := Panel.new()
	bar.position = Vector2(60, 456)
	bar.size = Vector2(wide - 240, 56)
	bar.add_theme_stylebox_override("panel", panel._box(Color.WHITE, 28, INK, 5))
	page.add_child(bar)
	var part := float(points - from) / (to - from)
	if part > 0.0:
		var full := Panel.new()
		full.position = Vector2(8, 8)
		full.size = Vector2(maxf(40.0, (bar.size.x - 16) * part), 40)
		full.add_theme_stylebox_override("panel", panel._box(Color("35c4c4"), 20))
		bar.add_child(full)
	page.add_child(_picture(CUPS[Points.cup(have + 1)], 96, Vector2(wide - 160, 436)))
