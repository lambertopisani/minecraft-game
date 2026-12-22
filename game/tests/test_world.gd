extends TestCase
## Chunk storage and the world grid.


func test_new_chunk_is_all_air() -> void:
	var c := Chunk.new()
	assert_eq(c.data.size(), Chunk.VOLUME)
	assert_eq(c.top_y(), -1)


func test_chunk_set_get_and_top() -> void:
	var c := Chunk.new()
	c.set_block(3, 40, 7, Blocks.STONE)
	assert_eq(c.get_block(3, 40, 7), Blocks.STONE)
	assert_eq(c.get_block(4, 40, 7), Blocks.AIR)
	assert_eq(c.top_y(), 40)


func test_chunk_bytes_round_trip() -> void:
	var c := Chunk.new()
	c.set_block(1, 2, 3, Blocks.RED)
	var d := Chunk.new()
	assert_true(d.load_bytes(c.to_bytes()))
	assert_eq(d.get_block(1, 2, 3), Blocks.RED)
	assert_false(d.load_bytes(PackedByteArray([1, 2, 3])), "wrong size must be refused")


func test_world_bounds_and_edges() -> void:
	var w := VoxelWorld.new(2, 2)
	assert_eq(w.size_x(), 32)
	assert_true(w.in_bounds(Vector3i(31, 63, 31)))
	assert_false(w.in_bounds(Vector3i(32, 0, 0)))
	assert_eq(w.get_block(Vector3i(5, -1, 5)), Blocks.BEDROCK, "below the world is solid")
	assert_eq(w.get_block(Vector3i(-1, 10, 5)), Blocks.AIR)
	assert_true(w.blocks_player(-1, 10, 5), "island edge is an invisible wall")
	assert_false(w.blocks_player(5, 70, 5), "open sky above the world")


func test_set_block_marks_dirty_and_signals() -> void:
	var w := VoxelWorld.new(2, 2)
	var seen := []
	w.block_changed.connect(func(p, o, n): seen.append([p, o, n]))
	assert_true(w.set_block(Vector3i(20, 5, 3), Blocks.SAND))
	assert_false(w.set_block(Vector3i(20, 5, 3), Blocks.SAND), "same block is not a change")
	assert_true(w.dirty.has(Vector2i(1, 0)))
	assert_eq(seen.size(), 1)
	assert_eq(w.get_block(Vector3i(20, 5, 3)), Blocks.SAND)
