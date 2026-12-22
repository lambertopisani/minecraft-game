extends TestCase
## The island generator.


func test_same_seed_same_island() -> void:
	var a := VoxelWorld.new(4, 4)
	var b := VoxelWorld.new(4, 4)
	TerrainGen.generate(a, 42)
	TerrainGen.generate(b, 42)
	assert_eq(a.checksum(), b.checksum())


func test_different_seed_different_island() -> void:
	var a := VoxelWorld.new(4, 4)
	var b := VoxelWorld.new(4, 4)
	TerrainGen.generate(a, 1)
	TerrainGen.generate(b, 2)
	assert_ne(a.checksum(), b.checksum())


func test_island_shape() -> void:
	var w := VoxelWorld.new(8, 8)
	TerrainGen.generate(w, 7)
	var mid := w.size_x() / 2
	assert_eq(w.get_block_xyz(mid, 0, mid), Blocks.BEDROCK, "bottom layer is unbreakable rock")
	assert_true(w.surface_y(mid, mid) > TerrainGen.SEA_LEVEL, "the middle is dry land")
	assert_eq(w.get_block_xyz(1, TerrainGen.SEA_LEVEL, 1), Blocks.WATER, "the corner is sea")
	var counts := {}
	for x in w.size_x():
		for z in w.size_z():
			var top := w.surface_y(x, z)
			counts[w.get_block_xyz(x, top, z)] = true
	assert_true(counts.has(Blocks.GRASS), "has grass")
	assert_true(counts.has(Blocks.SAND), "has beaches")
