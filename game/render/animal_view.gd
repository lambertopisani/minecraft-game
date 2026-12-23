class_name AnimalView
extends Node3D
## One animal as you see it: a few boxes that walk, eat, sleep and get a heart
## when somebody pets them. Every kind is one entry in LOOKS.
##
## The boxes of a body part are one mesh with colours in its corners, and all
## animals share one material, so a whole herd costs the 2016 laptop little.

const GLIDE := 9.0
const HEART_SECONDS := 2.5
const SEEN_FROM := 90.0  # blocks

const WOOL := Color("f7f3e8")
const DARK := Color("33303a")
const BLUSH := Color("ffb3c1")
const PIGGY := Color("ffa9b8")
const FUR := Color("c89b6d")
const BEAK := Color("ff9a3c")
const GREY := Color("dcd6cc")
const DUCKY := Color("2f8f5b")

## body and head: [size, middle, colour]. The animal looks towards -z and stands on
## y = 0. "neck" is the point the head turns around; its boxes are relative to that.
## "eyes" is [distance from the middle, height, front of the face].
const LOOKS: Array[Dictionary] = [
	{  # sheep
		"body": [[Vector3(0.74, 0.62, 1.0), Vector3(0, 0.68, 0.05), WOOL], [Vector3(0.6, 0.12, 0.8), Vector3(0, 1.04, 0.05), WOOL],
			[Vector3(0.2, 0.2, 0.14), Vector3(0, 0.78, 0.6), WOOL]],
		"neck": Vector3(0, 0.88, -0.42),
		"head": [[Vector3(0.38, 0.4, 0.4), Vector3(0, 0.08, -0.16), Color("e8c9a4")], [Vector3(0.44, 0.18, 0.34), Vector3(0, 0.32, -0.1), WOOL],
			[Vector3(0.16, 0.1, 0.12), Vector3(0.26, 0.16, -0.06), Color("e8c9a4")], [Vector3(0.16, 0.1, 0.12), Vector3(-0.26, 0.16, -0.06), Color("e8c9a4")],
			[Vector3(0.12, 0.05, 0.02), Vector3(0, 0.0, -0.37), Color("c98a7a")]],
		"eyes": [0.12, 0.13, -0.36], "leg": Vector3(0.16, 0.4, 0.16), "legs": Vector2(0.22, 0.32), "leg_colour": Color("d9b48c"),
	},
	{  # cow
		"body": [[Vector3(0.8, 0.7, 1.25), Vector3(0, 0.87, 0.05), WOOL], [Vector3(0.82, 0.4, 0.4), Vector3(0, 0.98, 0.32), Color("8a5a3c")],
			[Vector3(0.82, 0.34, 0.3), Vector3(0, 0.9, -0.3), Color("8a5a3c")], [Vector3(0.08, 0.5, 0.08), Vector3(0, 0.9, 0.7), Color("8a5a3c")],
			[Vector3(0.34, 0.12, 0.3), Vector3(0, 0.5, 0.35), BLUSH]],
		"neck": Vector3(0, 1.1, -0.56),
		"head": [[Vector3(0.46, 0.46, 0.42), Vector3(0, 0.08, -0.16), Color("8a5a3c")], [Vector3(0.14, 0.3, 0.43), Vector3(0, 0.17, -0.17), WOOL],
			[Vector3(0.36, 0.2, 0.12), Vector3(0, -0.06, -0.4), BLUSH], [Vector3(0.05, 0.06, 0.02), Vector3(0.09, -0.04, -0.465), Color("c0707f")],
			[Vector3(0.05, 0.06, 0.02), Vector3(-0.09, -0.04, -0.465), Color("c0707f")],
			[Vector3(0.08, 0.16, 0.08), Vector3(0.2, 0.38, -0.1), GREY], [Vector3(0.08, 0.16, 0.08), Vector3(-0.2, 0.38, -0.1), GREY],
			[Vector3(0.18, 0.1, 0.08), Vector3(0.31, 0.2, -0.06), Color("8a5a3c")], [Vector3(0.18, 0.1, 0.08), Vector3(-0.31, 0.2, -0.06), Color("8a5a3c")]],
		"eyes": [0.15, 0.17, -0.37], "leg": Vector3(0.2, 0.54, 0.2), "legs": Vector2(0.26, 0.42), "leg_colour": WOOL,
	},
	{  # pig
		"body": [[Vector3(0.68, 0.56, 1.0), Vector3(0, 0.56, 0.05), PIGGY], [Vector3(0.08, 0.16, 0.1), Vector3(0, 0.74, 0.59), Color("f48ba0")]],
		"neck": Vector3(0, 0.66, -0.42),
		"head": [[Vector3(0.48, 0.44, 0.38), Vector3(0, 0.06, -0.15), PIGGY], [Vector3(0.24, 0.16, 0.1), Vector3(0, -0.02, -0.38), Color("f48ba0")],
			[Vector3(0.05, 0.07, 0.02), Vector3(0.05, -0.02, -0.435), Color("b8566c")], [Vector3(0.05, 0.07, 0.02), Vector3(-0.05, -0.02, -0.435), Color("b8566c")],
			[Vector3(0.14, 0.14, 0.06), Vector3(0.17, 0.33, -0.14), Color("f48ba0")], [Vector3(0.14, 0.14, 0.06), Vector3(-0.17, 0.33, -0.14), Color("f48ba0")]],
		"eyes": [0.15, 0.14, -0.34], "leg": Vector3(0.18, 0.3, 0.18), "legs": Vector2(0.2, 0.32), "leg_colour": Color("f48ba0"),
	},
	{  # chicken
		"body": [[Vector3(0.36, 0.36, 0.46), Vector3(0, 0.42, 0.02), Color("fffdf5")], [Vector3(0.06, 0.24, 0.32), Vector3(0.2, 0.44, 0.04), GREY],
			[Vector3(0.06, 0.24, 0.32), Vector3(-0.2, 0.44, 0.04), GREY], [Vector3(0.2, 0.24, 0.1), Vector3(0, 0.6, 0.27), Color("fffdf5")]],
		"neck": Vector3(0, 0.56, -0.18),
		"head": [[Vector3(0.24, 0.3, 0.22), Vector3(0, 0.12, -0.05), Color("fffdf5")], [Vector3(0.12, 0.08, 0.12), Vector3(0, 0.12, -0.21), BEAK],
			[Vector3(0.06, 0.1, 0.18), Vector3(0, 0.31, -0.05), Color("ef4b4b")], [Vector3(0.08, 0.1, 0.05), Vector3(0, 0.02, -0.18), Color("ef4b4b")]],
		"eyes": [0.075, 0.2, -0.16], "leg": Vector3(0.07, 0.25, 0.07), "legs": Vector2(0.09, 0.0), "leg_colour": BEAK,
	},
	{  # rabbit
		"body": [[Vector3(0.34, 0.34, 0.5), Vector3(0, 0.3, 0.06), FUR], [Vector3(0.16, 0.16, 0.12), Vector3(0, 0.34, 0.35), Color("fffdf5")]],
		"neck": Vector3(0, 0.42, -0.16),
		"head": [[Vector3(0.3, 0.28, 0.28), Vector3(0, 0.08, -0.08), FUR], [Vector3(0.14, 0.1, 0.04), Vector3(0, 0.01, -0.23), Color("fffdf5")],
			[Vector3(0.06, 0.04, 0.03), Vector3(0, 0.06, -0.245), Color("e27d8f")],
			[Vector3(0.09, 0.32, 0.06), Vector3(0.08, 0.37, 0.0), FUR], [Vector3(0.09, 0.32, 0.06), Vector3(-0.08, 0.37, 0.0), FUR],
			[Vector3(0.05, 0.24, 0.02), Vector3(0.08, 0.37, -0.035), BLUSH], [Vector3(0.05, 0.24, 0.02), Vector3(-0.08, 0.37, -0.035), BLUSH]],
		"eyes": [0.1, 0.12, -0.22], "leg": Vector3(0.1, 0.15, 0.16), "legs": Vector2(0.11, 0.16), "leg_colour": Color("b08458"), "hops": 0.22,
	},
	{  # duck
		"body": [[Vector3(0.36, 0.28, 0.54), Vector3(0, 0.3, 0.04), GREY], [Vector3(0.05, 0.18, 0.36), Vector3(0.2, 0.33, 0.06), Color("a98f76")],
			[Vector3(0.05, 0.18, 0.36), Vector3(-0.2, 0.33, 0.06), Color("a98f76")], [Vector3(0.2, 0.12, 0.14), Vector3(0, 0.42, 0.33), DARK],
			[Vector3(0.24, 0.2, 0.08), Vector3(0, 0.33, -0.25), Color("a06a45")]],
		"neck": Vector3(0, 0.44, -0.18),
		"head": [[Vector3(0.24, 0.32, 0.24), Vector3(0, 0.14, -0.04), DUCKY], [Vector3(0.26, 0.05, 0.26), Vector3(0, 0.0, -0.04), Color("fffdf5")],
			[Vector3(0.18, 0.06, 0.18), Vector3(0, 0.12, -0.24), Color("ffc93d")]],
		"eyes": [0.075, 0.22, -0.16], "leg": Vector3(0.08, 0.17, 0.1), "legs": Vector2(0.09, 0.0), "leg_colour": BEAK,
	},
	{  # turtle
		"body": [[Vector3(0.7, 0.26, 0.8), Vector3(0, 0.32, 0.04), Color("4f8a4a")], [Vector3(0.52, 0.14, 0.6), Vector3(0, 0.5, 0.04), Color("6aa85a")],
			[Vector3(0.26, 0.06, 0.3), Vector3(0, 0.59, 0.04), Color("8cc474")], [Vector3(0.76, 0.08, 0.86), Vector3(0, 0.2, 0.04), Color("e3cf94")],
			[Vector3(0.1, 0.08, 0.14), Vector3(0, 0.2, 0.52), Color("9ccf7a")]],
		"neck": Vector3(0, 0.3, -0.4),
		"head": [[Vector3(0.26, 0.24, 0.28), Vector3(0, 0.08, -0.12), Color("9ccf7a")], [Vector3(0.14, 0.03, 0.02), Vector3(0, 0.02, -0.265), Color("5f8f4a")]],
		"eyes": [0.08, 0.12, -0.26], "leg": Vector3(0.2, 0.16, 0.24), "legs": Vector2(0.32, 0.28), "leg_colour": Color("9ccf7a"),
	},
	{  # crab
		"body": [[Vector3(0.58, 0.2, 0.38), Vector3(0, 0.26, 0.02), Color("f2674a")], [Vector3(0.44, 0.08, 0.28), Vector3(0, 0.39, 0.02), Color("ff8a66")],
			[Vector3(0.12, 0.06, 0.1), Vector3(0.36, 0.2, 0.1), Color("d94f36")], [Vector3(0.12, 0.06, 0.1), Vector3(-0.36, 0.2, 0.1), Color("d94f36")]],
		"neck": Vector3(0, 0.3, -0.18),
		"head": [[Vector3(0.07, 0.16, 0.07), Vector3(0.11, 0.16, 0.02), Color("f2674a")], [Vector3(0.07, 0.16, 0.07), Vector3(-0.11, 0.16, 0.02), Color("f2674a")],
			[Vector3(0.13, 0.13, 0.1), Vector3(0.11, 0.28, 0.02), Color("fffdf5")], [Vector3(0.13, 0.13, 0.1), Vector3(-0.11, 0.28, 0.02), Color("fffdf5")],
			[Vector3(0.2, 0.18, 0.2), Vector3(0.32, 0.02, -0.12), Color("ff8a66")], [Vector3(0.2, 0.18, 0.2), Vector3(-0.32, 0.02, -0.12), Color("ff8a66")],
			[Vector3(0.06, 0.1, 0.14), Vector3(0.38, 0.05, -0.28), Color("f2674a")], [Vector3(0.06, 0.1, 0.14), Vector3(0.26, 0.05, -0.28), Color("f2674a")],
			[Vector3(0.06, 0.1, 0.14), Vector3(-0.38, 0.05, -0.28), Color("f2674a")], [Vector3(0.06, 0.1, 0.14), Vector3(-0.26, 0.05, -0.28), Color("f2674a")],
			[Vector3(0.16, 0.03, 0.02), Vector3(0, -0.02, 0.0), DARK]],
		"eyes": [0.11, 0.28, -0.03], "leg": Vector3(0.07, 0.18, 0.07), "legs": Vector2(0.26, 0.12), "leg_colour": Color("d94f36"),
	},
	{  # penguin
		"body": [[Vector3(0.46, 0.6, 0.38), Vector3(0, 0.42, 0.02), Color("3b4460")], [Vector3(0.36, 0.5, 0.06), Vector3(0, 0.39, -0.17), Color("fffdf5")],
			[Vector3(0.07, 0.42, 0.22), Vector3(0.26, 0.46, 0.02), Color("2f3750")], [Vector3(0.07, 0.42, 0.22), Vector3(-0.26, 0.46, 0.02), Color("2f3750")],
			[Vector3(0.18, 0.08, 0.14), Vector3(0, 0.17, 0.25), Color("2f3750")]],
		"neck": Vector3(0, 0.72, 0.0),
		"head": [[Vector3(0.38, 0.32, 0.34), Vector3(0, 0.15, 0.0), Color("3b4460")], [Vector3(0.3, 0.2, 0.04), Vector3(0, 0.12, -0.17), Color("fffdf5")],
			[Vector3(0.12, 0.07, 0.14), Vector3(0, 0.08, -0.24), BEAK]],
		"eyes": [0.1, 0.17, -0.19], "leg": Vector3(0.16, 0.12, 0.24), "legs": Vector2(0.12, 0.0), "leg_colour": BEAK,
	},
	{  # fox
		"body": [[Vector3(0.36, 0.34, 0.74), Vector3(0, 0.46, 0.04), Color("f08a3c")], [Vector3(0.24, 0.16, 0.1), Vector3(0, 0.4, -0.33), Color("fffdf5")],
			[Vector3(0.18, 0.2, 0.36), Vector3(0, 0.54, 0.55), Color("f08a3c")], [Vector3(0.16, 0.18, 0.14), Vector3(0, 0.56, 0.78), Color("fffdf5")]],
		"neck": Vector3(0, 0.6, -0.32),
		"head": [[Vector3(0.36, 0.3, 0.28), Vector3(0, 0.08, -0.08), Color("f08a3c")], [Vector3(0.18, 0.13, 0.18), Vector3(0, 0.0, -0.29), Color("fffdf5")],
			[Vector3(0.08, 0.06, 0.04), Vector3(0, 0.05, -0.39), DARK], [Vector3(0.12, 0.18, 0.07), Vector3(0.12, 0.3, -0.04), Color("f08a3c")],
			[Vector3(0.12, 0.18, 0.07), Vector3(-0.12, 0.3, -0.04), Color("f08a3c")], [Vector3(0.06, 0.1, 0.02), Vector3(0.12, 0.28, -0.08), DARK],
			[Vector3(0.06, 0.1, 0.02), Vector3(-0.12, 0.28, -0.08), DARK]],
		"eyes": [0.11, 0.13, -0.22], "leg": Vector3(0.11, 0.32, 0.11), "legs": Vector2(0.12, 0.26), "leg_colour": Color("5a3a34"),
	},
	{  # camel
		"body": [[Vector3(0.66, 0.56, 1.15), Vector3(0, 1.06, 0.06), Color("dba765")], [Vector3(0.46, 0.26, 0.46), Vector3(0, 1.44, 0.08), Color("c98f4c")],
			[Vector3(0.28, 0.12, 0.28), Vector3(0, 1.6, 0.08), Color("c98f4c")], [Vector3(0.07, 0.44, 0.07), Vector3(0, 1.0, 0.66), Color("c98f4c")],
			[Vector3(0.7, 0.1, 0.62), Vector3(0, 1.33, 0.08), Color("ef4b4b")], [Vector3(0.71, 0.3, 0.44), Vector3(0, 1.16, 0.08), Color("ef4b4b")],
			[Vector3(0.72, 0.07, 0.45), Vector3(0, 1.06, 0.08), Color("ffd93d")]],
		"neck": Vector3(0, 1.16, -0.5),
		"head": [[Vector3(0.26, 0.62, 0.26), Vector3(0, 0.24, -0.1), Color("dba765")], [Vector3(0.32, 0.3, 0.34), Vector3(0, 0.6, -0.16), Color("dba765")],
			[Vector3(0.26, 0.18, 0.2), Vector3(0, 0.53, -0.4), Color("eec48c")], [Vector3(0.05, 0.04, 0.02), Vector3(0.06, 0.56, -0.505), Color("8a5a3c")],
			[Vector3(0.05, 0.04, 0.02), Vector3(-0.06, 0.56, -0.505), Color("8a5a3c")], [Vector3(0.09, 0.12, 0.06), Vector3(0.14, 0.79, -0.08), Color("c98f4c")],
			[Vector3(0.09, 0.12, 0.06), Vector3(-0.14, 0.79, -0.08), Color("c98f4c")]],
		"eyes": [0.1, 0.65, -0.33], "leg": Vector3(0.17, 0.8, 0.17), "legs": Vector2(0.22, 0.4), "leg_colour": Color("c98f4c"),
	},
	{  # lizard
		"body": [[Vector3(0.28, 0.16, 0.5), Vector3(0, 0.2, 0.0), Color("4cbf9a")], [Vector3(0.08, 0.07, 0.44), Vector3(0, 0.3, 0.0), Color("ffd93d")],
			[Vector3(0.16, 0.11, 0.28), Vector3(0, 0.18, 0.36), Color("4cbf9a")], [Vector3(0.09, 0.07, 0.26), Vector3(0, 0.16, 0.6), Color("38a585")]],
		"neck": Vector3(0, 0.22, -0.26),
		"head": [[Vector3(0.26, 0.17, 0.26), Vector3(0, 0.04, -0.08), Color("4cbf9a")], [Vector3(0.2, 0.08, 0.1), Vector3(0, 0.0, -0.24), Color("6ad4b0")],
			[Vector3(0.09, 0.08, 0.1), Vector3(0.09, 0.15, -0.1), Color("6ad4b0")], [Vector3(0.09, 0.08, 0.1), Vector3(-0.09, 0.15, -0.1), Color("6ad4b0")]],
		"eyes": [0.09, 0.1, -0.21], "leg": Vector3(0.09, 0.14, 0.12), "legs": Vector2(0.18, 0.18), "leg_colour": Color("38a585"),
	},
]

static var _meshes := {}  # "sheep body" -> ArrayMesh, shared by all sheep

var kind := 0
var _look: Dictionary
var _target := Vector3.ZERO
var _yaw := 0.0
var _doing := AnimalHerd.STANDING
var _placed := false
var _body: Node3D
var _head: Node3D
var _eyes: Array[MeshInstance3D] = []  # open, closed
var _legs: Array[MeshInstance3D] = []
var _heart: Sprite3D
var _sleep: Sprite3D
var _heart_left := 0.0
var _walk := 0.0
var _swing := 0.0
var _clock := randf() * 10.0


func setup(p_kind: int, material: Material) -> void:
	kind = p_kind
	_look = LOOKS[kind]
	var leg: Vector3 = _look["leg"]
	_body = Node3D.new()
	add_child(_body)
	_part(_body, "body", _look["body"], material)
	_head = Node3D.new()
	_head.position = _look["neck"]
	_body.add_child(_head)
	_part(_head, "head", _look["head"], material)
	var e: Array = _look["eyes"]
	var open := []
	var closed := []
	for side in [-1, 1]:
		open.append([Vector3(0.06, 0.09, 0.02), Vector3(e[0] * side, e[1], e[2] - 0.01), DARK])
		closed.append([Vector3(0.08, 0.025, 0.02), Vector3(e[0] * side, e[1] - 0.02, e[2] - 0.01), DARK])
	_eyes = [_part(_head, "eyes", open, material), _part(_head, "eyes closed", closed, material)]
	_eyes[1].visible = false
	var spread: Vector2 = _look["legs"]
	for z in ([-1, 1] if spread.y > 0.0 else [0]):
		for x in [-1, 1]:
			var one := _part(self, "leg", [[leg, Vector3(0, -leg.y / 2.0, 0), _look["leg_colour"]]], material)
			one.position = Vector3(spread.x * x, leg.y, spread.y * z)
			_legs.append(one)
	_heart = _sprite(preload("res://ui/together/heart.svg"), 0.0028)
	_sleep = _sprite(preload("res://ui/together/sleep.svg"), 0.003)


func _part(parent: Node3D, part: String, boxes: Array, material: Material) -> MeshInstance3D:
	var key := "%d %s" % [kind, part]
	if not _meshes.has(key):
		_meshes[key] = _mesh(boxes)
	var m := MeshInstance3D.new()
	m.mesh = _meshes[key]
	m.material_override = material
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = SEEN_FROM
	parent.add_child(m)
	return m


## Boxes with the same light and dark sides as the blocks of the island.
static func _mesh(boxes: Array) -> ArrayMesh:
	var corners := PackedVector3Array()
	var colours := PackedColorArray()
	var order := PackedInt32Array()
	for b in boxes:
		for f in ChunkMesher.FACES:
			var first := corners.size()
			for c in f["corners"]:
				corners.append(b[1] + (c - Vector3.ONE * 0.5) * b[0])
				var shade: float = f["shade"]
				colours.append(Color(b[2].r * shade, b[2].g * shade, b[2].b * shade))
			order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _sprite(texture: Texture2D, pixel: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = texture
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.pixel_size = pixel
	s.visibility_range_end = 40.0
	s.layers = 2  # MARKER_LAYER of main.gd: not in the pictures of the islands
	s.visible = false
	add_child(s)
	return s


func set_pose(at: Vector3, yaw: float, doing: int) -> void:
	_target = at
	_yaw = yaw
	_doing = doing
	if not _placed or position.distance_to(at) > 6.0:
		_placed = true
		position = at
		rotation.y = yaw


func show_heart() -> void:
	_heart_left = HEART_SECONDS
	_heart.visible = true


## The space to aim at, a little bigger than the animal so it is easy to hit.
func box() -> AABB:
	var half: float = Animals.KINDS[kind]["half"] + 0.12
	return AABB(position - Vector3(half, 0, half), Vector3(half * 2, Animals.KINDS[kind]["height"] + 0.1, half * 2))


func _process(delta: float) -> void:
	_clock += delta
	var before := position
	var t := 1.0 - exp(-GLIDE * delta)
	position = position.lerp(_target, t)
	rotation.y = lerp_angle(rotation.y, _yaw, t)
	var step := Vector2(position.x - before.x, position.z - before.z).length()
	_walk += step * 7.0
	_swing = lerpf(_swing, clampf(step / maxf(delta, 0.001) / 1.2, 0.0, 1.0), t)
	var asleep := _doing == AnimalHerd.SLEEPING
	var leg: float = _look["leg"].y
	for i in _legs.size():
		_legs[i].visible = not asleep
		_legs[i].rotation.x = sin(_walk + (PI if i in [1, 2] else 0.0)) * 0.6 * _swing
	var lift: float = absf(sin(_walk * 0.5)) * _look.get("hops", 0.02) * _swing
	if _heart_left > 0.0:
		lift += absf(sin(_heart_left * 7.0)) * 0.12  # a little dance
	_body.position.y = lerpf(_body.position.y, lift - (leg * 0.85 if asleep else 0.0), minf(1.0, t * 2.0))
	_body.scale.y = 1.0 + (sin(_clock * 1.8) * 0.02 if asleep else 0.0)  # breathing
	var nod := 0.0
	if asleep:
		nod = -0.35
	elif _doing == AnimalHerd.EATING:
		nod = -0.95 + sin(_clock * 7.0) * 0.12
	_head.rotation.x = lerpf(_head.rotation.x, nod, t * 0.7)
	_eyes[0].visible = not asleep
	_eyes[1].visible = asleep
	var top: float = Animals.KINDS[kind]["height"]
	_sleep.visible = asleep and _heart_left <= 0.0
	_sleep.position = Vector3(0, top + 0.25 + sin(_clock) * 0.06, 0)
	if _heart_left > 0.0:
		_heart_left -= delta
		_heart.visible = _heart_left > 0.0
		_heart.position = Vector3(0, top + 0.5 + (HEART_SECONDS - _heart_left) * 0.2, 0)
