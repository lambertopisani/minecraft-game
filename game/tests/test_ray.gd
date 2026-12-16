extends TestCase
## Aiming at blocks.


func test_hits_block_ahead_with_correct_face() -> void:
	var w := VoxelWorld.new(2, 2)
	w.set_block(Vector3i(10, 5, 5), Blocks.STONE)
	var hit := VoxelRay.cast(w, Vector3(5.5, 5.5, 5.5), Vector3(1, 0, 0), 10.0)
	assert_eq(hit.get("pos"), Vector3i(10, 5, 5))
	assert_eq(hit.get("normal"), Vector3i(-1, 0, 0))


func test_looking_down_hits_top_face() -> void:
	var w := VoxelWorld.new(2, 2)
	w.set_block(Vector3i(5, 3, 5), Blocks.GRASS)
	var hit := VoxelRay.cast(w, Vector3(5.5, 8.2, 5.5), Vector3(0, -1, 0), 10.0)
	assert_eq(hit.get("normal"), Vector3i(0, 1, 0))


func test_out_of_reach_and_through_water() -> void:
	var w := VoxelWorld.new(2, 2)
	w.set_block(Vector3i(20, 5, 5), Blocks.STONE)
	assert_true(VoxelRay.cast(w, Vector3(5.5, 5.5, 5.5), Vector3(1, 0, 0), 6.0).is_empty())
	w.set_block(Vector3i(7, 5, 5), Blocks.WATER)
	w.set_block(Vector3i(9, 5, 5), Blocks.SAND)
	assert_eq(VoxelRay.cast(w, Vector3(5.5, 5.5, 5.5), Vector3(1, 0, 0), 6.0).get("pos"), Vector3i(9, 5, 5))
