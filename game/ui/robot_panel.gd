class_name RobotPanel
extends CanvasLayer
## Telling the robot what to do with picture cards. Clicking a card puts it in the
## program, clicking it there takes it out again, and the green button starts it.
##
## Two uses: a puzzle on a floating board (open_puzzle), and helping on the real
## island (open_free). Younger children get arrows that always point the same way.
## Older ones get a robot that turns, and a second row that can be repeated.

signal closed
signal solved(id: String)
## For the other players: where the robot is on the island.
signal moved(at: Vector3, yaw: float)

const CARDS := {
	"up": preload("res://ui/challenges/up.svg"), "down": preload("res://ui/challenges/down.svg"),
	"left": preload("res://ui/challenges/left.svg"), "right": preload("res://ui/challenges/right.svg"),
	"forward": preload("res://ui/challenges/forward.svg"), "turn_left": preload("res://ui/challenges/turn_left.svg"),
	"turn_right": preload("res://ui/challenges/turn_right.svg"), "block": preload("res://ui/challenges/block.svg"),
	"loop": preload("res://ui/challenges/loop.svg"), "wall_turn": preload("res://ui/challenges/wall_turn.svg"),
}
const PLAY := preload("res://ui/challenges/play.svg")
const HALT := preload("res://ui/challenges/halt.svg")
const FLOWER := preload("res://ui/challenges/flower.svg")
const FREE_CARDS := {
	"little": ["up", "down", "left", "right", "block"],
	"big": ["forward", "turn_left", "turn_right", "block", "loop", "wall_turn"],
}
const STEP_SECONDS := 0.6
const CARD := 84.0
const GAP := 8.0
const LAYER := 2  # MARKER_LAYER of main.gd

var ui: TogetherPanel  # for its buttons and colours
var robot: Robot
var program: Array[String] = []
var loop_row: Array[String] = []
var times := 4
var step_seconds := STEP_SECONDS

var _challenge := {}  # {} while helping on the island
var _cards: Array = []
var _slots := Robot.MAX_SLOTS
var _in_loop := false  # new cards go to the row that is repeated
var _turned := 0  # quarter turns between "up" on the cards and north
var _block_icon: Texture2D
var _sheet: Panel
var _program_buttons := [[], []]
var _frame: Panel
var _stage: Node3D
var _camera: Camera3D
var _eye := Vector3.ZERO  # from the robot to the camera
var _view: RobotView
var _origin := Vector3.ZERO
var _mat: RobotMat
var _blocks: Node3D  # that the robot put on the board
var _steps := []
var _next := 0
var _wait := 0.0
var _running := false
var _over := false  # solved: nothing can be clicked any more
var _tell := 0.0


func _init(p_ui: TogetherPanel) -> void:
	ui = p_ui
	layer = 2
	visible = false


func is_open() -> bool:
	return visible


## The puzzle that is open has been solved.
func finished() -> bool:
	return _over


func running() -> bool:
	return _running


# ---------- opening ----------

## `corner`: where the board floats.
func open_puzzle(challenge: Dictionary, corner: Vector3) -> void:
	_begin(challenge["goal"]["cards"], int(challenge["goal"].get("slots", Robot.MAX_SLOTS)))
	_challenge = challenge
	_origin = corner
	_mat = RobotMat.new(challenge["goal"]["map"])
	_draw_mat()
	_put_at_start()
	var tall := 0  # so the robot stays in view on top of its own stairs
	for blocks in _mat.wanted.values():
		tall = maxi(tall, blocks)
	var middle := corner + Vector3(_mat.size.x, tall * 1.5, _mat.size.y) / 2.0
	var far := maxf(_mat.size.x * 0.62, _mat.size.y * 1.05) + 3.2 + tall * 1.4
	_camera.fov = 50.0
	_camera.look_at_from_position(middle + Vector3(0, far * 0.95, far * 0.75), middle)
	_camera.v_offset = -far * (0.24 if _has_loop() else 0.17)
	ui.prompt.emit(challenge["say"]["en"])


## `side`: where the player looks. `block`: picture of what it builds with.
func open_free(ground: RobotIsland, at: Vector3i, side: int, age: String, block: Texture2D) -> void:
	_block_icon = block
	_begin(FREE_CARDS[age], Robot.MAX_SLOTS)
	_origin = Vector3.ZERO
	robot = Robot.new(ground, at, side)
	_turned = side
	_eye = Vector3(0, 7.5, 7.0).rotated(Vector3.UP, _yaw())
	_camera.fov = 60.0
	_camera.v_offset = -2.2
	_show_robot()
	_view.position = _place()
	_follow(1.0)
	ui.prompt.emit("Tell the robot what to do!")


func _begin(cards: Array, slots: int) -> void:
	close()
	_challenge = {}
	_mat = null
	_cards = cards
	_slots = slots
	_turned = 0
	_in_loop = false
	_over = false
	_running = false
	program.clear()
	loop_row.clear()
	times = 4 if slots == Robot.MAX_SLOTS else 2
	visible = true
	_stage = Node3D.new()
	add_child(_stage)
	_camera = Camera3D.new()
	_camera.far = 180.0
	_stage.add_child(_camera)
	_camera.make_current()
	_view = RobotView.new()
	_stage.add_child(_view)
	_draw_sheet()


func close() -> void:
	visible = false
	_running = false
	if _stage:
		_stage.queue_free()
		_stage = null
	if _sheet:
		_sheet.queue_free()
		_sheet = null
	for c in get_children():
		if c is TextureButton:
			c.queue_free()


# ---------- the board ----------

func _draw_mat() -> void:
	for cell in _mat.tiles:
		var letter: String = _mat.tiles[cell]
		var light := Color("f4faff") if (cell.x + cell.y) % 2 == 0 else Color("cfe3f5")
		_box(_stage, Vector3(0.96, 0.16, 0.96), Vector3(cell.x + 0.5, -0.08, cell.y + 0.5), light)
		if letter == "#":
			_box(_stage, Vector3(0.9, 1.1, 0.9), Vector3(cell.x + 0.5, 0.55, cell.y + 0.5), Color("9a9aa6"))
		elif letter == "F":
			var f := Sprite3D.new()
			f.texture = FLOWER
			f.pixel_size = 0.0042
			f.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			f.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			f.layers = LAYER
			f.position = _origin + Vector3(cell.x + 0.5, 0.55, cell.y + 0.5)
			_stage.add_child(f)
		elif _mat.wanted.has(cell):
			for i in _mat.wanted[cell]:
				var ghost := _box(_stage, Vector3.ONE * 0.92, Vector3(cell.x + 0.5, i + 0.5, cell.y + 0.5), Color("ffd93d"))
				var mat: StandardMaterial3D = ghost.material_override
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.albedo_color.a = 0.3


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = AnimalView._mesh([[size, Vector3.ZERO, color]])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	m.material_override = mat
	m.layers = LAYER
	m.position = _origin + at
	parent.add_child(m)
	return m


func _put_at_start() -> void:
	_mat = RobotMat.new(_challenge["goal"]["map"])
	robot = Robot.new(_mat, _mat.start, Robot.SIDES.find(_challenge["goal"]["facing"]))
	if _blocks:
		_blocks.queue_free()
	_blocks = Node3D.new()
	_stage.add_child(_blocks)
	_show_robot()


# ---------- the robot ----------

func _place() -> Vector3:
	return _origin + Vector3(robot.pos) + Vector3(0.5, 0, 0.5)


func _yaw() -> float:
	return -robot.side * PI / 2.0


func _show_robot() -> void:
	_view.set_pose(_place(), _yaw())


func start() -> void:
	if _running or _over or program.is_empty():
		return
	if _mat:
		_put_at_start()
	_steps = Robot.unroll(program, loop_row, times)
	_next = 0
	_wait = 0.25
	_running = true
	_draw_sheet()


func stop() -> void:
	_running = false
	if _mat and not _over:
		_put_at_start()
	_draw_sheet()


func _process(delta: float) -> void:
	if not visible or _stage == null:
		return
	_tell -= delta
	if _mat == null:
		_follow(1.0 - exp(-4.0 * delta))
		if _tell <= 0.0:
			_tell = 0.2
			moved.emit(_place(), _yaw())
	if not _running:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	if _next >= _steps.size():
		stop()
		if _mat and not _over:
			ui.prompt.emit("Almost! Change a card and try again.")
		return
	_wait = step_seconds
	var s: Dictionary = _steps[_next]
	_next += 1
	_point_at(s["row"], s["at"])
	_do(s["card"])
	if _next == _steps.size():
		_wait += step_seconds  # time to see where it ended


func _do(card: String) -> void:
	var from := robot.pos
	if _turned != 0 and card in Robot.SIDES:
		card = Robot.SIDES[(Robot.SIDES.find(card) + _turned) % 4]
	if not robot.do(card):
		_view.bump()
	elif card == "block" and _mat:
		_box(_blocks, Vector3.ONE * 0.92, Vector3(from.x + 0.5, from.y + 0.5, from.z + 0.5), Color("ffc93d"))
	_show_robot()
	if _mat and _mat.solved(robot.pos):
		_running = false
		_over = true
		_view.dance()
		_draw_sheet()
		solved.emit(_challenge["id"])


## The camera stays behind the robot, and above hills and trees.
func _follow(t: float) -> void:
	var at := _view.position
	var eye := at + _eye
	var world: VoxelWorld = (robot.ground as RobotIsland).world
	for i in range(2, 9, 2):
		var p := at + _eye * (i / 8.0)
		if world.in_bounds_xyz(floori(p.x), 0, floori(p.z)):
			var top := world.surface_y(floori(p.x), floori(p.z)) + 2.0
			if top > p.y:
				eye.y = maxf(eye.y, minf(top + 2.0, at.y + 16.0))
	if t < 1.0:
		eye = _camera.position.lerp(eye, t)
	_camera.look_at_from_position(eye, at)


# ---------- the cards ----------

func _has_loop() -> bool:
	return _cards.has("loop")


func _row(which: int) -> Array[String]:
	return loop_row if which == 1 else program


func _room(which: int) -> int:
	return Robot.MAX_LOOP_SLOTS if which == 1 else _slots


func add(card: String) -> void:
	if _running or _over:
		return
	if card == "loop":
		if program.size() < _slots:
			program.append(card)
			_in_loop = true  # next, say what is repeated
	elif _row(int(_in_loop)).size() < _room(int(_in_loop)):
		_row(int(_in_loop)).append(card)
	_draw_sheet()


func take_out(which: int, at: int) -> void:
	if _running or _over:
		return
	_row(which).remove_at(at)
	if not program.has("loop"):
		_in_loop = false
	_draw_sheet()


func choose_row(which: int) -> void:
	if not _running:
		_in_loop = which == 1
		_draw_sheet()


func set_times(n: int) -> void:
	if not _running:
		times = clampi(n, 2, Robot.MAX_TIMES)
		_draw_sheet()


func clear() -> void:
	if _running or _over:
		return
	program.clear()
	loop_row.clear()
	_in_loop = false
	_draw_sheet()


func _draw_sheet() -> void:
	if _sheet:
		_sheet.queue_free()
	else:
		var x := ui._picture_button(TogetherPanel.ICONS["close"], Vector2(84, 84), func(): closed.emit())
		x.name = "Close"
		_corner(x, -108)
		var speaker := ui._picture_button(TogetherPanel.ICONS["speaker"], Vector2(84, 84), func():
			ui.speaker_pressed.emit(_challenge["say"]["en"] if not _challenge.is_empty() else "Tell the robot what to do!"))
		_corner(speaker, -204)
	_program_buttons = [[], []]
	var line := CARD + GAP
	var high := 40.0 + line * (3 if _has_loop() else 2)
	_sheet = Panel.new()
	_sheet.add_theme_stylebox_override("panel", ui._box(Color("f4faff"), 28, TogetherPanel.INK, 5))
	_sheet.anchor_left = 0.5
	_sheet.anchor_right = 0.5
	_sheet.anchor_top = 1.0
	_sheet.anchor_bottom = 1.0
	_sheet.offset_left = -520
	_sheet.offset_right = 520
	_sheet.offset_top = -high - 12
	_sheet.offset_bottom = -12
	add_child(_sheet)
	for i in _cards.size():
		var b := _card(_cards[i], func(): add(_cards[i]))
		b.position = Vector2(24 + line * i, 16)
		b.modulate.a = 0.4 if _running or _over else 1.0
	_draw_row(0, 16 + line + 8)
	if _has_loop():
		_draw_loop_row(16 + line * 2 + 8)
	var go := ui._picture_button(HALT if _running else PLAY, Vector2(132, 132), stop if _running else start)
	go.name = "Go"
	go.position = Vector2(880, high / 2 - 66)
	go.modulate.a = 1.0 if _running or (not program.is_empty() and not _over) else 0.3
	_sheet.add_child(go)
	var bin := ui._picture_button(TogetherPanel.ICONS["bin"], Vector2(84, 84), clear)
	bin.name = "Clear"
	bin.position = Vector2(780, 16)
	bin.modulate.a = 1.0 if not program.is_empty() and not _running else 0.3
	_sheet.add_child(bin)
	_frame = Panel.new()
	_frame.add_theme_stylebox_override("panel", ui._box(Color.TRANSPARENT, 20, Color("ffd93d"), 9))
	_frame.size = Vector2.ONE * (CARD + 14)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.visible = false
	_sheet.add_child(_frame)


func _corner(b: Control, x: float) -> void:
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = x
	b.offset_right = x + 84
	b.offset_top = 20
	b.offset_bottom = 104
	add_child(b)


func _card(card: String, action: Callable) -> TextureButton:
	var b := ui._picture_button(CARDS[card], Vector2(CARD, CARD), action)
	if card == "block" and _block_icon and _mat == null and _challenge.is_empty():
		var icon := TextureRect.new()  # the block it really puts down
		icon.texture = _block_icon
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.position = Vector2(24, 35)
		icon.size = Vector2(36, 32)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(icon)
	_sheet.add_child(b)
	return b


func _draw_row(which: int, y: float) -> void:
	var x := 24.0 if which == 0 else 24.0 + CARD + GAP
	var chosen := _has_loop() and int(_in_loop) == which and not _running
	for i in _room(which):
		var at := Vector2(x + (CARD + GAP) * i, y)
		var row := _row(which)
		if i < row.size():
			var b := _card(row[i], func(): take_out(which, i))
			b.position = at
			_program_buttons[which].append(b)
			continue
		var empty := Button.new()
		empty.focus_mode = Control.FOCUS_NONE
		empty.position = at
		empty.size = Vector2(CARD, CARD)
		for state in ["normal", "hover", "pressed"]:
			empty.add_theme_stylebox_override(state,
				ui._box(Color("fff3c4") if chosen else Color("e3e6ec"), 16, Color("ffb400") if chosen else Color("b3bdcb"), 4))
		empty.pressed.connect(choose_row.bind(which))
		_sheet.add_child(empty)


## The row that the orange card repeats, and how many times.
func _draw_loop_row(y: float) -> void:
	var sign := ui._icon(CARDS["loop"], 84)
	sign.position = Vector2(24, y)
	_sheet.add_child(sign)
	_draw_row(1, y)
	var x := 24.0 + (CARD + GAP) * (1 + Robot.MAX_LOOP_SLOTS) + 12
	var less := ui._text_button("-", Vector2(80, 80), func(): set_times(times - 1))
	less.name = "Less"
	less.position = Vector2(x, y + 2)
	_sheet.add_child(less)
	var number := Label.new()
	number.text = "× %d" % times
	number.position = Vector2(x + 84, y + 14)
	number.size = Vector2(92, 56)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.add_theme_font_size_override("font_size", 42)
	number.add_theme_color_override("font_color", TogetherPanel.INK)
	_sheet.add_child(number)
	var more := ui._text_button("+", Vector2(80, 80), func(): set_times(times + 1))
	more.name = "More"
	more.position = Vector2(x + 180, y + 2)
	_sheet.add_child(more)
	for b in [less, more]:
		b.add_theme_font_size_override("font_size", 44)


## Shows which card is being done.
func _point_at(which: int, at: int) -> void:
	if at < _program_buttons[which].size():
		_frame.visible = true
		_frame.position = _program_buttons[which][at].position - Vector2(7, 7)
