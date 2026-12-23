class_name RobotView
extends Node3D
## The robot helper as you see it: a few boxes that roll, turn and hop.

const GLIDE := 9.0
const SHELL := Color("35c4c4")
const DARK := Color("1d3557")
const SCREEN := Color("f4faff")
const ORANGE := Color("ff9a3c")
const SHAKE_SECONDS := 0.4

static var _mesh: ArrayMesh

var _target := Vector3.ZERO
var _yaw := 0.0
var _placed := false
var _shake := 0.0
var _dance := 0.0
var _body: MeshInstance3D


func _init() -> void:
	if _mesh == null:
		_mesh = AnimalView._mesh([
			[Vector3(0.44, 0.3, 0.36), Vector3(0, 0.3, 0), SHELL], [Vector3(0.6, 0.36, 0.46), Vector3(0, 0.66, 0), SHELL],
			[Vector3(0.46, 0.22, 0.02), Vector3(0, 0.67, -0.235), SCREEN], [Vector3(0.07, 0.1, 0.02), Vector3(0.11, 0.68, -0.25), DARK],
			[Vector3(0.07, 0.1, 0.02), Vector3(-0.11, 0.68, -0.25), DARK], [Vector3(0.05, 0.14, 0.05), Vector3(0, 0.9, 0), DARK],
			[Vector3(0.12, 0.12, 0.12), Vector3(0, 1.0, 0), Color("ffd93d")], [Vector3(0.12, 0.16, 0.4), Vector3(0.2, 0.08, 0), ORANGE],
			[Vector3(0.12, 0.16, 0.4), Vector3(-0.2, 0.08, 0), ORANGE], [Vector3(0.08, 0.24, 0.1), Vector3(0.27, 0.32, 0), DARK],
			[Vector3(0.08, 0.24, 0.1), Vector3(-0.27, 0.32, 0), DARK], [Vector3(0.24, 0.12, 0.02), Vector3(0, 0.32, 0.19), ORANGE],
		])
	_body = MeshInstance3D.new()
	_body.mesh = _mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	_body.material_override = material
	_body.layers = 2  # MARKER_LAYER of main.gd: not in the pictures of the islands
	add_child(_body)


## It stands on the ground at `at`.
func set_pose(at: Vector3, yaw: float) -> void:
	_target = at
	_yaw = yaw
	if not _placed or position.distance_to(at) > 6.0:
		_placed = true
		position = at
		rotation.y = yaw


func bump() -> void:
	_shake = SHAKE_SECONDS


func dance() -> void:
	_dance = 3.0


func _process(delta: float) -> void:
	var t := 1.0 - exp(-GLIDE * delta)
	position = position.lerp(_target, t)
	rotation.y = lerp_angle(rotation.y, _yaw, t)
	_shake = maxf(0.0, _shake - delta)
	_dance = maxf(0.0, _dance - delta)
	_body.position.x = sin(_shake * 50.0) * 0.08 * (_shake / SHAKE_SECONDS)
	_body.position.y = absf(sin(_dance * 8.0)) * 0.3 if _dance > 0.0 else 0.0
	_body.rotation.y = _dance * 5.0 if _dance > 0.0 else 0.0
