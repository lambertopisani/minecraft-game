class_name VoxelWorld
extends RefCounted
## The whole island: a fixed grid of chunks.
##
## The world is finite on purpose (default 16 x 16 chunks = 256 x 256 blocks).
## Outside the island the world reports AIR, and the player treats the edge as
## an invisible wall. Below y = 0 it reports BEDROCK so nobody falls out.

signal block_changed(pos: Vector3i, old_id: int, new_id: int)

var chunks_x: int
var chunks_z: int
var chunks: Array[Chunk] = []
## Chunks changed since the last save, as Vector2i(chunk_x, chunk_z) -> true.
var dirty := {}


func _init(p_chunks_x: int = 16, p_chunks_z: int = 16) -> void:
	chunks_x = p_chunks_x
	chunks_z = p_chunks_z
	chunks.resize(chunks_x * chunks_z)
	for i in chunks.size():
		chunks[i] = Chunk.new()


func size_x() -> int:
	return chunks_x * Chunk.SIZE_X


func size_z() -> int:
	return chunks_z * Chunk.SIZE_Z


func chunk_count() -> int:
	return chunks.size()


func get_chunk(cx: int, cz: int) -> Chunk:
	if cx < 0 or cz < 0 or cx >= chunks_x or cz >= chunks_z:
		return null
	return chunks[cx + cz * chunks_x]


func in_bounds(p: Vector3i) -> bool:
	return in_bounds_xyz(p.x, p.y, p.z)


func in_bounds_xyz(x: int, y: int, z: int) -> bool:
	return x >= 0 and z >= 0 and y >= 0 and x < size_x() and z < size_z() and y < Chunk.SIZE_Y


func get_block(p: Vector3i) -> int:
	return get_block_xyz(p.x, p.y, p.z)


func get_block_xyz(x: int, y: int, z: int) -> int:
	if y < 0:
		return Blocks.BEDROCK
	if not in_bounds_xyz(x, y, z):
		return Blocks.AIR
	var c: Chunk = chunks[(x >> 4) + (z >> 4) * chunks_x]
	return c.data[(x & 15) + 16 * ((z & 15) + 16 * y)]


## True where the player cannot stand: solid blocks, below the world, and the
## invisible wall around the island's edge.
func blocks_player(x: int, y: int, z: int) -> bool:
	if y < 0:
		return true
	if x < 0 or z < 0 or x >= size_x() or z >= size_z():
		return true
	if y >= Chunk.SIZE_Y:
		return false
	return Blocks.is_solid(get_block_xyz(x, y, z))


## A frozen copy of one chunk and its four neighbours, for drawing it on a
## background thread while the game goes on (80 KB, so next to no time).
func snapshot_around(cx: int, cz: int) -> VoxelWorld:
	var copy := VoxelWorld.new(0, 0)
	copy.chunks_x = chunks_x
	copy.chunks_z = chunks_z
	copy.chunks.resize(chunks.size())
	for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var original := get_chunk(cx + d.x, cz + d.y)
		if original:
			var c := Chunk.new()
			c.data = original.data.duplicate()  # plain assignment would share it
			copy.chunks[cx + d.x + (cz + d.y) * chunks_x] = c
	return copy


## Changes one block, marks its chunk for saving and announces the change.
## Returns false if nothing changed.
func set_block(p: Vector3i, id: int) -> bool:
	if not in_bounds(p):
		return false
	var old := get_block(p)
	if old == id:
		return false
	var c: Chunk = chunks[(p.x >> 4) + (p.z >> 4) * chunks_x]
	c.data[(p.x & 15) + 16 * ((p.z & 15) + 16 * p.y)] = id
	dirty[Vector2i(p.x >> 4, p.z >> 4)] = true
	block_changed.emit(p, old, id)
	return true


## Fastest write, used by the terrain generator. No signal, no dirty flag.
func set_block_raw(x: int, y: int, z: int, id: int) -> void:
	var c: Chunk = chunks[(x >> 4) + (z >> 4) * chunks_x]
	c.data[(x & 15) + 16 * ((z & 15) + 16 * y)] = id


func mark_all_dirty() -> void:
	for cz in chunks_z:
		for cx in chunks_x:
			dirty[Vector2i(cx, cz)] = true


## Height of the highest solid block in a column, or -1 if there is none.
func surface_y(x: int, z: int) -> int:
	for y in range(Chunk.SIZE_Y - 1, -1, -1):
		if Blocks.is_solid(get_block_xyz(x, y, z)):
			return y
	return -1


## A short fingerprint of every block, used by tests to compare worlds.
func checksum() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for c in chunks:
		ctx.update(c.data)
	return ctx.finish().hex_encode()
