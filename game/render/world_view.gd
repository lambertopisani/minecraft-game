class_name WorldView
extends Node3D
## Keeps one mesh per chunk in step with the world data.
##
## At start-up every chunk is meshed on background threads (all CPU cores), so
## the window never freezes. After that, when a block changes, only its chunk
## (and the neighbour chunk if the block sits on a chunk edge) is rebuilt.

signal progress(done: int, total: int)

var world: VoxelWorld
var atlas: TextureAtlas
var opaque_material: StandardMaterial3D
var water_material: StandardMaterial3D
var _instances := {}  # Vector2i -> {"opaque": MeshInstance3D, "water": MeshInstance3D}
var _pending := {}  # chunks waiting to be rebuilt
var _working := {}  # chunks being rebuilt right now: Vector2i -> {"task", "out"}
var _results: Array = []
var _mutex := Mutex.new()
var _done := 0


func setup(p_world: VoxelWorld, p_atlas: TextureAtlas) -> void:
	world = p_world
	atlas = p_atlas
	opaque_material = StandardMaterial3D.new()
	opaque_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	opaque_material.vertex_color_use_as_albedo = true
	opaque_material.albedo_texture = atlas.texture
	opaque_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	water_material = opaque_material.duplicate()
	water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_material.cull_mode = BaseMaterial3D.CULL_DISABLED  # see the surface from below too
	world.block_changed.connect(_on_block_changed)


## Colours all blocks for the time of day.
func set_tint(tint: Color) -> void:
	opaque_material.albedo_color = tint
	water_material.albedo_color = tint


## Meshes every chunk using worker threads. Await this from the caller.
func build_all() -> void:
	var total := world.chunk_count()
	_results.resize(total)
	_done = 0
	var table := Blocks.opaque_table()
	var task := WorkerThreadPool.add_group_task(_mesh_one.bind(table), total, -1, true, "mesh chunks")
	while not WorkerThreadPool.is_group_task_completed(task):
		progress.emit(_done, total)
		await get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i in total:
		var cx := i % world.chunks_x
		var cz := i / world.chunks_x
		_apply(Vector2i(cx, cz), _results[i])
	_results.clear()
	progress.emit(total, total)


## Same as build_all() but on the calling thread; used by tests and tools.
func build_all_now() -> void:
	var table := Blocks.opaque_table()
	for cz in world.chunks_z:
		for cx in world.chunks_x:
			_apply(Vector2i(cx, cz), ChunkMesher.build_arrays(world, cx, cz, atlas, table))


func _mesh_one(index: int, table: PackedByteArray) -> void:
	var cx := index % world.chunks_x
	var cz := index / world.chunks_x
	var arrays := ChunkMesher.build_arrays(world, cx, cz, atlas, table)
	_mutex.lock()
	_results[index] = arrays
	_done += 1
	_mutex.unlock()


func _apply(key: Vector2i, arrays: Dictionary) -> void:
	if not _instances.has(key):
		var o := MeshInstance3D.new()
		var w := MeshInstance3D.new()
		o.name = "chunk_%d_%d" % [key.x, key.y]
		w.name = "water_%d_%d" % [key.x, key.y]
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(o)
		add_child(w)
		_instances[key] = {"opaque": o, "water": w}
	_instances[key]["opaque"].mesh = _make_mesh(arrays["opaque"], opaque_material)
	_instances[key]["water"].mesh = _make_mesh(arrays["water"], water_material)


func _make_mesh(arrays, material: Material) -> ArrayMesh:
	if arrays == null:
		return null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


func _on_block_changed(pos: Vector3i, _old: int, _new: int) -> void:
	var cx := pos.x >> 4
	var cz := pos.z >> 4
	_pending[Vector2i(cx, cz)] = true
	var lx := pos.x & 15
	var lz := pos.z & 15
	if lx == 0 and cx > 0:
		_pending[Vector2i(cx - 1, cz)] = true
	if lx == 15 and cx < world.chunks_x - 1:
		_pending[Vector2i(cx + 1, cz)] = true
	if lz == 0 and cz > 0:
		_pending[Vector2i(cx, cz - 1)] = true
	if lz == 15 and cz < world.chunks_z - 1:
		_pending[Vector2i(cx, cz + 1)] = true


## Redraws whole chunks that were replaced at once (after reconnecting).
func refresh(keys: Array[Vector2i]) -> void:
	for key in keys:
		for next in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if world.get_chunk(key.x + next.x, key.y + next.y):
				_pending[key + next] = true


## Starts drawing changed chunks in the background and shows the finished ones.
## One chunk takes long enough to be felt as a hitch, and in shared play five
## people change things at once.
func _process(_delta: float) -> void:
	for key in _working.keys():
		var job: Dictionary = _working[key]
		if WorkerThreadPool.is_task_completed(job["task"]):
			WorkerThreadPool.wait_for_task_completion(job["task"])
			_working.erase(key)
			_apply(key, job["out"])
	var most := maxi(1, OS.get_processor_count() - 2)
	for key in _pending.keys():
		if _working.size() >= most:
			break
		if _working.has(key):
			continue  # changed again meanwhile: draw it again afterwards
		_pending.erase(key)
		var out := {}
		var task := WorkerThreadPool.add_task(
			_redraw.bind(world.snapshot_around(key.x, key.y), key, Blocks.opaque_table(), out), true, "redraw chunk")
		_working[key] = {"task": task, "out": out}


func _redraw(snapshot: VoxelWorld, key: Vector2i, table: PackedByteArray, out: Dictionary) -> void:
	out.merge(ChunkMesher.build_arrays(snapshot, key.x, key.y, atlas, table))


func _exit_tree() -> void:
	for key in _working:
		WorkerThreadPool.wait_for_task_completion(_working[key]["task"])
	_working.clear()


## Chunks that do not show their newest blocks yet.
func pending_count() -> int:
	return _pending.size() + _working.size()
