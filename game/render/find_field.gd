class_name FindField
extends Node3D
## Draws the flowers, firewood and bricks around a child who collects.
##
## All things of one kind are drawn at once (a MultiMesh), so they cost the 2016
## laptop at most ten draw calls.

const SEEN_FROM := 44.0  # blocks
const REFRESH_SECONDS := 0.4
const GROW_AGAIN_MS := 240000  # four minutes after it was picked

const STEM := Color("2d7b33")
const BARK := Color("7a5230")
const WOOD := Color("d9b07a")
const CLAY := Color("c0563f")

var material := StandardMaterial3D.new()
## What lies around the player: [{"column", "kind", "pos": the block it is in}].
var shown: Array[Dictionary] = []

var _world: VoxelWorld
var _spots := []
var _picked := {}  # column -> when
var _timer := 0.0
var _drawn: Array[MultiMeshInstance3D] = []


func _init() -> void:
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	for kind in Finds.KINDS.size():
		var one := MultiMeshInstance3D.new()
		one.multimesh = MultiMesh.new()
		one.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		one.multimesh.mesh = AnimalView._mesh(_boxes(kind))
		one.material_override = material
		one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		one.layers = 2  # MARKER_LAYER of main.gd: not in the pictures of the islands
		add_child(one)
		_drawn.append(one)


## [size, middle, colour] of every box, standing on y = 0.
static func _boxes(kind: int) -> Array:
	var block := Finds.KINDS[kind]
	if block == Blocks.BRICK:
		return [[Vector3(0.44, 0.18, 0.24), Vector3(-0.2, 0.09, 0.12), CLAY], [Vector3(0.44, 0.18, 0.24), Vector3(0.22, 0.09, -0.08), CLAY.darkened(0.12)],
			[Vector3(0.24, 0.18, 0.44), Vector3(-0.16, 0.09, -0.26), CLAY.lightened(0.1)], [Vector3(0.44, 0.18, 0.24), Vector3(0.0, 0.27, 0.0), CLAY.lightened(0.15)]]
	if block == Blocks.PLANKS:
		var out := []
		for log in [[-0.2, 0.1, 0.0], [0.04, 0.1, 0.05], [0.27, 0.1, -0.03], [-0.08, 0.29, 0.02], [0.16, 0.29, -0.02]]:
			var middle := Vector3(log[0], log[1], log[2])
			out.append([Vector3(0.21, 0.19, 0.76), middle, BARK])
			out.append([Vector3(0.14, 0.12, 0.8), middle, WOOD])
		return out
	var colour: Color = Blocks.DEFS[block]["top"][1]
	var heart := Color("ff9a3c") if block == Blocks.YELLOW else Color("ffd93d")
	return [[Vector3(0.09, 0.5, 0.09), Vector3(0, 0.25, 0), STEM], [Vector3(0.28, 0.06, 0.12), Vector3(0.14, 0.16, 0), STEM],
		[Vector3(0.12, 0.06, 0.26), Vector3(0, 0.24, 0.13), STEM],
		[Vector3(0.62, 0.2, 0.22), Vector3(0, 0.58, 0), colour], [Vector3(0.22, 0.2, 0.62), Vector3(0, 0.58, 0), colour],
		[Vector3(0.42, 0.16, 0.42), Vector3(0, 0.56, 0), colour.darkened(0.12)], [Vector3(0.2, 0.24, 0.2), Vector3(0, 0.62, 0), heart]]


func show_island(world: VoxelWorld, salt: int) -> void:
	_world = world
	_spots = Finds.spots(Vector2i(world.size_x(), world.size_z()), salt)
	_picked.clear()
	_timer = 0.0


func follow(at: Vector3, delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0 and _world:
		_timer = REFRESH_SECONDS
		_refresh(at, Time.get_ticks_msec())


func _refresh(at: Vector3, now: int) -> void:
	var here := Vector2(at.x, at.z)
	var found: Array[Dictionary] = []
	for spot in _spots:
		var column: Vector2i = spot[0]
		if here.distance_squared_to(column) > SEEN_FROM * SEEN_FROM:
			continue
		if _picked.has(column):
			if now - _picked[column] < GROW_AGAIN_MS:
				continue
			_picked.erase(column)
		var y := Finds.ground_at(_world, column)
		if y >= 0:
			found.append({"column": column, "kind": spot[1], "pos": Vector3i(column.x, y, column.y)})
	if found != shown:
		shown = found
		_draw_all()


func _draw_all() -> void:
	var places := []
	for kind in _drawn.size():
		places.append([])
	for one in shown:
		var c: Vector2i = one["column"]
		places[one["kind"]].append(Transform3D(Basis(Vector3.UP, float((c.x * 7 + c.y * 13) % 12) / 12.0 * TAU),
			Vector3(one["pos"]) + Vector3(0.5, 0, 0.5)))
	for kind in _drawn.size():
		var all := _drawn[kind].multimesh
		all.instance_count = places[kind].size()
		for i in places[kind].size():
			all.set_instance_transform(i, places[kind][i])


## Number in `shown` of the nearest thing in this direction, or -1.
func aimed_at(eye: Vector3, direction: Vector3, reach: float) -> int:
	if not visible:
		return -1
	var best := -1
	for i in shown.size():
		var foot := Vector3(shown[i]["pos"])
		if foot.distance_squared_to(eye) > 100.0:
			continue
		var hit = AABB(foot + Vector3(0.1, 0, 0.1), Vector3(0.8, 0.8, 0.8)).intersects_ray(eye, direction)
		if hit != null and eye.distance_to(hit) < reach:
			reach = eye.distance_to(hit)
			best = i
	return best


## Picks one. Returns the block that it gives.
func pick(index: int) -> int:
	var one := shown[index]
	_picked[one["column"]] = Time.get_ticks_msec()
	shown.remove_at(index)
	_draw_all()
	return Finds.KINDS[one["kind"]]
