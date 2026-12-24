class_name CarView
extends Node3D
## A race car as you see it: a low body in the colour of its team, two wings, four
## wheels that roll and steer, and room for one driver.

const GLIDE := 12.0
const DARK := Color("33303a")
const LIGHT := Color("f4faff")
const SEAT := Vector3(0, -0.32, 0.3)  # where a figure of render/avatar.gd stands to sit in it
const SEEN_FROM := 130.0
const WHEEL := 0.34
const WHEELS: Array[Vector3] = [
	Vector3(-0.78, WHEEL, -0.95), Vector3(0.78, WHEEL, -0.95), Vector3(-0.8, WHEEL, 0.95), Vector3(0.8, WHEEL, 0.95),
]

static var _bodies := {}  # colour -> ArrayMesh
static var _wheel: ArrayMesh

var _target := Vector3.ZERO
var _yaw := 0.0
var _steer := 0.0
var _placed := false
var _roll := 0.0
var _wheels: Array[Node3D] = []


## The car looks towards -z and stands on y = 0. All cars share one material.
func setup(team: int, material: Material) -> void:
	var colour: Color = Blocks.DEFS[RaceTrack.TEAMS[team]]["top"][1]
	if not _bodies.has(colour):
		_bodies[colour] = _body(colour)
	if _wheel == null:
		_wheel = _round_wheel()
	_part(self, _bodies[colour], material)
	for at in WHEELS:
		var w := Node3D.new()
		w.position = at
		add_child(w)
		_part(w, _wheel, material)
		_wheels.append(w)


func _part(parent: Node3D, mesh: Mesh, material: Material) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	m.visibility_range_end = SEEN_FROM
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)


static func _body(c: Color) -> ArrayMesh:
	var deep := c.darkened(0.25)
	return AnimalView._mesh([
		[Vector3(1.0, 0.14, 2.3), Vector3(0, 0.25, 0.05), DARK],  # floor
		[Vector3(0.44, 0.26, 1.15), Vector3(0, 0.42, -1.0), c],  # nose
		[Vector3(0.14, 0.02, 1.15), Vector3(0, 0.56, -1.0), LIGHT],
		[Vector3(1.7, 0.08, 0.36), Vector3(0, 0.22, -1.55), deep],  # front wing
		[Vector3(0.08, 0.24, 0.42), Vector3(-0.84, 0.3, -1.55), LIGHT], [Vector3(0.08, 0.24, 0.42), Vector3(0.84, 0.3, -1.55), LIGHT],
		[Vector3(0.24, 0.36, 1.3), Vector3(-0.46, 0.46, 0.2), c], [Vector3(0.24, 0.36, 1.3), Vector3(0.46, 0.46, 0.2), c],  # sides
		[Vector3(0.7, 0.14, 0.12), Vector3(0, 0.6, -0.42), DARK],  # behind the steering wheel
		[Vector3(0.68, 0.5, 0.3), Vector3(0, 0.55, 0.7), c],  # engine
		[Vector3(0.4, 0.34, 0.5), Vector3(0, 0.45, 1.05), deep],
		[Vector3(0.1, 0.5, 0.1), Vector3(-0.3, 0.7, 1.3), DARK], [Vector3(0.1, 0.5, 0.1), Vector3(0.3, 0.7, 1.3), DARK],
		[Vector3(1.5, 0.09, 0.42), Vector3(0, 0.98, 1.35), c],  # rear wing
		[Vector3(0.08, 0.34, 0.5), Vector3(-0.76, 0.92, 1.35), LIGHT], [Vector3(0.08, 0.34, 0.5), Vector3(0.76, 0.92, 1.35), LIGHT],
		[Vector3(1.4, 0.08, 0.1), Vector3(0, 0.34, -0.95), DARK], [Vector3(1.4, 0.08, 0.1), Vector3(0, 0.34, 0.95), DARK],  # axles
	])


## A black tyre with a light cross on it, so you can see it roll.
static func _round_wheel() -> ArrayMesh:
	const SIDES := 12
	const WIDE := 0.17
	var corners := PackedVector3Array()
	var colours := PackedColorArray()
	var add := func(a: Vector3, b: Vector3, c: Vector3, colour: Color):
		corners.append_array([a, b, c])
		colours.append_array([colour, colour, colour])
	var tyre := Color("26242b")
	for i in SIDES:
		var a := Vector3(0, cos(TAU * i / SIDES), sin(TAU * i / SIDES)) * WHEEL
		var b := Vector3(0, cos(TAU * (i + 1) / SIDES), sin(TAU * (i + 1) / SIDES)) * WHEEL
		var out := Vector3(WIDE, 0, 0)
		var shade := tyre.lightened(0.12 if i % 2 == 0 else 0.0)
		add.call(a - out, a + out, b + out, shade)
		add.call(a - out, b + out, b - out, shade)
		var hub := LIGHT if i % 3 == 0 else Color("8f8a99")
		for side in [out, -out]:
			var first := b if side.x > 0.0 else a  # clockwise as seen from outside
			var second := a if side.x > 0.0 else b
			add.call(side, first + side, second + side, tyre)
			add.call(side * 1.05, first * 0.55 + side * 1.05, second * 0.55 + side * 1.05, hub)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_COLOR] = colours
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## glide: somebody else's car moves smoothly between the messages about it.
func set_pose(at: Vector3, yaw: float, steer: float, glide := true) -> void:
	_target = at
	_yaw = yaw
	_steer = steer
	if not _placed or position.distance_to(at) > 8.0:
		_placed = true
		position = at
		rotation.y = yaw
	elif not glide:
		_travel(Vector3(at.x, lerpf(position.y, at.y, 0.35), at.z), yaw)  # soft over steps


## The space to aim at.
func box() -> AABB:
	return AABB(position - Vector3(1.2, 0, 1.2), Vector3(2.4, 1.3, 2.4))


func _process(delta: float) -> void:
	var t := 1.0 - exp(-GLIDE * delta)
	if not position.is_equal_approx(_target) or absf(angle_difference(rotation.y, _yaw)) > 0.001:
		_travel(position.lerp(_target, t), lerp_angle(rotation.y, _yaw, t))
	for i in 2:
		_wheels[i].rotation.y = lerpf(_wheels[i].rotation.y, _steer * 0.45, t)


func _travel(to: Vector3, yaw: float) -> void:
	_roll = fposmod(_roll + (to - position).dot(RaceCar.forward(yaw)) / WHEEL, TAU)
	position = to
	rotation.y = yaw
	for w in _wheels:
		w.get_child(0).rotation.x = -_roll
