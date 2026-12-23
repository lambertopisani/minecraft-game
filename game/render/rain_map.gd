class_name RainMap
extends RefCounted
## How high the topmost block of every column is, as a picture for the graphics
## card, so rain and snow stop on roofs and trees instead of falling into houses.
##
## Reading a whole island takes a while on an old laptop, so it is done chunk by
## chunk while the clouds gather, starting with those near the player.

var texture: ImageTexture
var _image: Image
var _world: VoxelWorld
var _todo := {}  # chunks that were not read yet
var _changed := false


func _init(world: VoxelWorld) -> void:
	_world = world
	_image = Image.create_empty(world.size_x(), world.size_z(), false, Image.FORMAT_R8)
	texture = ImageTexture.create_from_image(_image)
	for cz in world.chunks_z:
		for cx in world.chunks_x:
			_todo[Vector2i(cx, cz)] = true
	world.block_changed.connect(_on_block_changed)


## Chunks that were replaced as a whole.
func refresh(keys: Array[Vector2i]) -> void:
	for key in keys:
		_todo[key] = true


## One chunk for each picture on the screen, the nearest first.
func work(at: Vector3) -> void:
	if not _todo.is_empty():
		var here := Vector2(at.x, at.z) / Chunk.SIZE_X - Vector2(0.5, 0.5)
		var best := Vector2i.ZERO
		var nearest := INF
		for key: Vector2i in _todo:
			var far := here.distance_squared_to(key)
			if far < nearest:
				nearest = far
				best = key
		_todo.erase(best)
		_read(best)
	if _changed:
		_changed = false
		texture.update(_image)


## Height above the topmost block, water and leaves included.
func height(x: int, z: int) -> int:
	return _image.get_pixel(x, z).r8


func _read(key: Vector2i) -> void:
	var chunk := _world.get_chunk(key.x, key.y)
	var highest := chunk.top_y()
	for z in Chunk.SIZE_Z:
		for x in Chunk.SIZE_X:
			_read_column(chunk.data, key, x, z, highest)


func _read_column(data: PackedByteArray, key: Vector2i, x: int, z: int, from: int) -> void:
	var y := from
	while y >= 0 and data[x + 16 * (z + 16 * y)] == Blocks.AIR:
		y -= 1
	_image.set_pixel(key.x * 16 + x, key.y * 16 + z, Color8(y + 1, 0, 0))
	_changed = true


func _on_block_changed(pos: Vector3i, _old: int, _new: int) -> void:
	var key := Vector2i(pos.x >> 4, pos.z >> 4)
	if not _todo.has(key):
		_read_column(_world.get_chunk(key.x, key.y).data, key, pos.x & 15, pos.z & 15, Chunk.SIZE_Y - 1)
