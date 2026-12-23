class_name IslandPages
extends RefCounted
## The children's pages about islands, drawn in the TogetherPanel window: pick
## an island (one's own, or one that is open on another PC), choose the landscape of a new one,
## and choose which one goes when there are already six.
##
## Nothing here needs reading. The names under the pictures only say who made
## an island.

signal island_chosen(name: String)
signal new_pressed
signal landscape_chosen(landscape: String)
signal back_pressed
signal island_deleted(name: String)
signal stop_pressed
signal leave_answered(leave: bool)

const PAGE := Vector2(1200, 660)
const CARD := Vector2(246, 200)
const UNKNOWN := preload("res://ui/together/island.svg")
const LANDSCAPES := {
	Landscapes.MEADOW: preload("res://ui/landscapes/meadow.png"),
	Landscapes.BEACH: preload("res://ui/landscapes/beach.png"),
	Landscapes.SNOW: preload("res://ui/landscapes/snow.png"),
	Landscapes.DESERT: preload("res://ui/landscapes/desert.png"),
	Landscapes.RACE_TRACK: preload("res://ui/landscapes/race_track.png"),
	Landscapes.PLAIN: preload("res://ui/landscapes/plain.png"),
}

var panel: TogetherPanel


func _init(p_panel: TogetherPanel) -> void:
	panel = p_panel


## islands: [{"name", "picture": Texture2D or null, "maker": player id, "open": bool}]
## last: the island to point out. playing: there is a game to go back to.
func show_picker(islands: Array, last: String, playing: bool, visiting: bool) -> void:
	panel._new_page("islands", "", PAGE, playing)
	panel._ask("Pick an island!")
	var page := panel._page
	_add_me(Vector2(36, 18))
	var grid := _grid()
	for one in islands:
		var name: String = one["name"]
		grid.add_child(_card(one, Color("ffd93d") if name == last else Color.WHITE,
			func(): island_chosen.emit(name)))
	for i in SaveService.MAX_ISLANDS - islands.size():
		var empty := Panel.new()
		empty.custom_minimum_size = CARD
		empty.add_theme_stylebox_override("panel", panel._box(Color(TogetherPanel.INK, 0.06), 18))
		grid.add_child(empty)
	var plus := panel._picture_button(TogetherPanel.ICONS["plus"], Vector2(96, 96), func(): new_pressed.emit())
	plus.position = Vector2(368, 552)
	page.add_child(plus)
	var stop := panel._picture_button(TogetherPanel.ICONS["stop"], Vector2(88, 88), func(): stop_pressed.emit())
	stop.position = Vector2(36, 556)
	page.add_child(stop)
	if visiting:
		return
	# Right: islands that are open on other PCs.
	var friends := panel._icon(TogetherPanel.ICONS["friends"], 96)
	friends.position = Vector2(860, 16)
	page.add_child(friends)
	panel._islands_box = HFlowContainer.new()
	panel._islands_box.position = Vector2(818, 124)
	panel._islands_box.size = Vector2(366, 424)
	panel._islands_box.add_theme_constant_override("h_separation", 20)
	panel._islands_box.add_theme_constant_override("v_separation", 20)
	page.add_child(panel._islands_box)
	panel.set_islands([])


## What a new island looks like: one large picture for each landscape.
func show_landscapes() -> void:
	panel._new_page("landscapes", "", PAGE, false)
	panel._ask("What will your new island be like?")
	var columns := 2 if Landscapes.ALL.size() <= 4 else 3
	var picture_size := Vector2(432, 243) if columns == 2 else Vector2(284, 160)
	var grid := _grid()
	grid.columns = columns
	grid.position = Vector2(36, 24)
	for landscape in Landscapes.ALL:
		var b := panel._card_button(Color.WHITE, func(): landscape_chosen.emit(landscape))
		b.name = landscape
		b.custom_minimum_size = picture_size + Vector2(22, 56)
		var picture := panel._icon(LANDSCAPES[landscape], 100)
		picture.position = Vector2(11, 11)
		picture.size = picture_size
		b.add_child(picture)
		b.add_child(panel._name_label(Words.t(Landscapes.DEFS[landscape]["name"]),
			Vector2(11, picture_size.y + 12), Vector2(picture_size.x, 40)))
		grid.add_child(b)
	_no_button(Vector2(1010, 480), 130)


## All six places are taken, so one island has to go before a new one is made.
## The one that is open right now cannot be chosen.
func show_which_goes(islands: Array) -> void:
	panel._new_page("which_goes", "", PAGE, false)
	panel._ask("Which island should go away to make room?")
	var bin := panel._icon(TogetherPanel.ICONS["bin"], 96)
	bin.position = Vector2(368, 16)
	panel._page.add_child(bin)
	var grid := _grid()
	for one in islands:
		var card := _card(one, Color.WHITE, func(): show_really(one))
		grid.add_child(card)
		if one["open"]:
			card.disabled = true
			card.modulate.a = 0.25
		else:
			card.pivot_offset = CARD / 2
			var t := card.create_tween().set_loops()
			t.tween_property(card, "rotation", 0.03, 0.12)
			t.tween_property(card, "rotation", -0.03, 0.24)
			t.tween_property(card, "rotation", 0.0, 0.12)
	_no_button(Vector2(980, 270), 130)


## The chosen island, large. Only holding the green tick lets it go.
func show_really(one: Dictionary) -> void:
	panel._new_page("really", "", PAGE, false)
	panel._ask("Hold the green button to let this island go.")
	var page := panel._page
	var picture := panel._icon(one["picture"] if one["picture"] else UNKNOWN, 100)
	picture.position = Vector2(280, 40)
	picture.size = Vector2(640, 360)
	page.add_child(picture)
	_no_button(Vector2(300, 450), 140)
	var bin := panel._icon(TogetherPanel.ICONS["bin"], 130)
	bin.position = Vector2(930, 455)
	page.add_child(bin)
	var yes := HoldButton.new()
	yes.texture_normal = TogetherPanel.ICONS["yes"]
	yes.ignore_texture_size = true
	yes.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	yes.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	yes.size = Vector2(140, 140)
	yes.position = Vector2(740, 450)
	yes.focus_mode = Control.FOCUS_NONE
	yes.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	page.add_child(yes)
	yes.held.connect(func():
		page.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		page.move_child(picture, -1)
		var t := page.create_tween().set_parallel()
		t.tween_property(picture, "position", bin.position + Vector2(45, 40), 0.7).set_trans(Tween.TRANS_CUBIC)
		t.tween_property(picture, "size", Vector2(40, 22), 0.7).set_trans(Tween.TRANS_CUBIC)
		t.chain().tween_callback(func(): island_deleted.emit(one["name"])))


## Friends are building here, and leaving would send them home.
func show_leave(friends: Array) -> void:
	panel._new_page("leave", "", TogetherPanel.PAGE, false)
	panel._ask("Your friends are still here. Do you want to stop playing together?")
	var x := TogetherPanel.PAGE.x / 2 - friends.size() * 80
	for slot in friends:
		var f := panel._figure(NetProtocol.COLORS[slot], 150)
		f.position = Vector2(x, 90)
		panel._page.add_child(f)
		x += 160
	for answer in [[false, "close", 290], [true, "yes", 610]]:
		var b := panel._picture_button(TogetherPanel.ICONS[answer[1]], Vector2(140, 140),
			func(): leave_answered.emit(answer[0]))
		b.position = Vector2(answer[2], 330)
		panel._page.add_child(b)


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.position = Vector2(36, 124)
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 16)
	panel._page.add_child(grid)
	return grid


func _card(one: Dictionary, color: Color, action: Callable) -> Button:
	var b := panel._card_button(color, action)
	b.custom_minimum_size = CARD
	var picture := panel._icon(one["picture"] if one["picture"] else UNKNOWN, 100)
	picture.position = Vector2(11, 11)
	picture.size = Vector2(224, 126)
	b.add_child(picture)
	var maker := panel.profiles.player(one["maker"])
	if not maker.is_empty():
		var face := panel._icon(panel._portrait(maker), 48)
		face.position = Vector2(12, 143)
		b.add_child(face)
		b.add_child(panel._name_label(maker["name"], Vector2(66, 148), Vector2(170, 40), HORIZONTAL_ALIGNMENT_LEFT))
	return b


## Who is playing. Clicking it goes back to "who is playing".
## Who is playing now, as a button with an arrow: back to "who is playing".
func _add_me(at: Vector2) -> void:
	var me := panel.profiles.player(panel.profiles.current_id)
	var b := panel._card_button(Color.WHITE, func(): panel.me_pressed.emit())
	b.name = "Me"
	b.custom_minimum_size = Vector2(206 if me.is_empty() else 420, 96)
	b.position = at
	panel._page.add_child(b)
	var arrow := panel._icon(TogetherPanel.ICONS["back"], 72)
	arrow.position = Vector2(14, 12)
	b.add_child(arrow)
	var face: Texture2D = panel._portrait(me) if not me.is_empty() else preload("res://ui/together/player_head.svg")
	var picture := panel._icon(face, 84)
	picture.position = Vector2(100, 6)
	b.add_child(picture)
	if not me.is_empty():
		b.add_child(panel._name_label(me["name"], Vector2(196, 28), Vector2(212, 44), HORIZONTAL_ALIGNMENT_LEFT))


func _no_button(at: Vector2, size: float) -> void:
	var no := panel._picture_button(TogetherPanel.ICONS["close"], Vector2(size, size), func(): back_pressed.emit())
	no.position = at
	panel._page.add_child(no)
