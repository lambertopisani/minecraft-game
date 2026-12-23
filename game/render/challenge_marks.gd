class_name ChallengeMarks
extends Node3D
## What a challenge shows on the island: the flower to go to, see-through blocks
## to fill in, squares to paint, circles to stand on, numbers next to a tower. Only pictures: they
## are not part of the island and only the players of the challenge see them.

const LAYER := 2  # MARKER_LAYER of main.gd: not in the pictures of the islands
const FLOWER := preload("res://ui/challenges/flower.svg")
const ARROW := preload("res://ui/challenges/arrow.svg")
const DOT := 0.46
const PEEK := 1.05  # how far the dot sticks out of its block, on every side

var run: ChallengeRun

var _ghosts: Node3D
var _numbers: Node3D
var _numbers_at = null
var _plates: Array[MeshInstance3D] = []
var _guide: Sprite3D  # shows through hills, so nobody has to search
var _flower: Sprite3D
var _arrow: Sprite3D  # above the nearest animal
var _clock := 0.0


func _init(p_run: ChallengeRun) -> void:
	run = p_run


func _ready() -> void:
	_ghosts = Node3D.new()
	add_child(_ghosts)
	_numbers = Node3D.new()
	add_child(_numbers)
	match run.goal["type"]:
		"plates":
			for i in run.total:
				var m := MeshInstance3D.new()
				var disc := CylinderMesh.new()
				disc.top_radius = ChallengeRun.ON_PLATE
				disc.bottom_radius = ChallengeRun.ON_PLATE
				disc.height = 0.1
				disc.material = _paint(Color("ffd93d", 0.75))
				m.mesh = disc
				m.position = run.plate(i) + Vector3(0, 0.06, 0)
				m.layers = LAYER
				add_child(m)
				_plates.append(m)
			_guide = _sprite(FLOWER, 0.0005, true)
			_guide.position = (run.plate(0) + run.plate(run.total - 1)) / 2.0 + Vector3(0, 2.5, 0)
		"bring":
			_flower = _sprite(FLOWER, 0.006, false)
			_flower.position = Vector3(run.anchor) + Vector3(0.5, 0.75, 0.5)
			_guide = _sprite(FLOWER, 0.0005, true)
			_guide.position = _flower.position + Vector3(0, 1.6, 0)
			_arrow = _sprite(ARROW, 0.0004, true)
		"bridge":
			if run.anchor.y >= 0:
				_guide = _sprite(ARROW, 0.0005, true)
				_guide.position = Vector3(run.anchor) + Vector3(0.5, 2.5, 0.5)
		"pet":
			_arrow = _sprite(ARROW, 0.0004, true)
	refresh()


func _paint(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat


func _sprite(texture: Texture2D, pixel: float, through_hills: bool) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = texture
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.pixel_size = pixel
	s.fixed_size = through_hills
	s.no_depth_test = through_hills
	s.layers = LAYER
	add_child(s)
	return s


## Call when the progress may have changed.
func refresh() -> void:
	match run.goal["type"]:
		"build", "paint":
			_draw_ghosts()
		"tower":
			_draw_ruler()
		"bridge":
			if _guide:
				_guide.visible = run.progress == 0


## See-through blocks where one is missing, a square of the right colour on those
## that still need paint, and a hint of the layers that come later.
func _draw_ghosts() -> void:
	for c in _ghosts.get_children():
		c.queue_free()
	var todo := run.todo()
	var fill := []
	var dots := []
	for p in todo:
		var middle := Vector3(p) + Vector3.ONE * 0.5
		var color := ChallengePicture.colour(todo[p])
		if not Blocks.is_solid(run.world.get_block(p)):
			fill.append([Vector3.ONE * 0.94, middle, color])
			continue
		dots.append([Vector3(DOT, DOT, PEEK), middle, color])
		if run.goal["type"] == "build":
			dots.append([Vector3(PEEK, DOT, DOT), middle, color])
			dots.append([Vector3(DOT, PEEK, DOT), middle, color])
	var later := []
	if run.goal["type"] == "build":
		var all := run.missing()
		for p in all:
			if not todo.has(p) and not Blocks.is_solid(run.world.get_block(p)):
				later.append([Vector3.ONE * 0.94, Vector3(p) + Vector3.ONE * 0.5, Color.WHITE])
	_boxes(fill, 0.62)
	_boxes(dots, 1.0)
	_boxes(later, 0.1)


## One mesh for all of them, which is much quicker to draw than one for each.
func _boxes(boxes: Array, alpha: float) -> void:
	if boxes.is_empty():
		return
	var m := MeshInstance3D.new()
	m.mesh = AnimalView._mesh(boxes)
	var mat := _paint(Color(1, 1, 1, alpha))
	mat.vertex_color_use_as_albedo = true
	if alpha == 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	m.material_override = mat
	m.layers = LAYER
	_ghosts.add_child(m)


## Numbers climb up beside the tower.
func _draw_ruler() -> void:
	var foot = run.best.get("foot") if run.progress > 0 else null
	if foot != _numbers_at:
		_numbers_at = foot
		for c in _numbers.get_children():
			c.queue_free()
		for i in run.total if foot != null else 0:
			var l := _label(str(i + 1), Vector3(foot) + Vector3(0.5, i + 0.5, 0.5))
			l.offset = Vector2(170, 0)
			_numbers.add_child(l)
	var i := 0
	for l in _numbers.get_children():
		if not l.is_queued_for_deletion():
			i += 1
			l.modulate = Color("ffd93d") if i <= run.progress else Color(1, 1, 1, 0.55)


func _label(text: String, at: Vector3) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = at
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.006
	l.font_size = 96
	l.outline_size = 28
	l.outline_modulate = Color("1d3557")
	l.layers = LAYER
	return l


## At the end: the numbers of the squares inside the fence, one by one.
func celebrate() -> void:
	for g in [_guide, _arrow]:
		if g:
			g.visible = false
	if run.goal["type"] != "fence":
		return
	var cells: Array = run.best.get("garden", [])
	for i in cells.size():
		var y := run.world.surface_y(cells[i].x, cells[i].y)
		var l := _label(str(i + 1), Vector3(cells[i].x + 0.5, y + 1.5, cells[i].y + 0.5))
		l.visible = false
		_numbers.add_child(l)
		var t := l.create_tween()
		t.tween_interval(0.15 * i)
		t.tween_callback(l.show)


## `animals`: [[kind, position], ...]
func follow(animals: Array, people: Array, me: Vector3) -> void:
	if run.goal["type"] == "plates":
		var taken := run.plates_taken(people)
		for i in _plates.size():
			(_plates[i].mesh as CylinderMesh).material.albedo_color = Color("4cd08a" if taken.has(i) else "ffd93d", 0.75)
		_guide.visible = me.distance_to(_guide.position) > 8.0
	if _arrow == null:
		return
	var nearest := INF
	for a in animals:
		var wanted: bool = a[0] == Challenges.animal(run.goal["animal"]) if run.goal["type"] == "bring" else not run.petted.has(a[0])
		if wanted and me.distance_to(a[1]) < nearest:
			nearest = me.distance_to(a[1])
			_arrow.position = a[1] + Vector3(0, 2.0, 0)
	_arrow.visible = nearest < INF and not run.done()
	if _guide:  # first the animal, then the flower
		_arrow.visible = _arrow.visible and run.progress == 0
		_guide.visible = run.progress > 0


func _process(delta: float) -> void:
	_clock += delta
	if _arrow:
		_arrow.offset.y = 60 + sin(_clock * 5.0) * 25.0
	if _guide:
		_guide.offset.y = sin(_clock * 3.0) * 20.0
