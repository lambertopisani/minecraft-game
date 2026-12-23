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


## A child who finds an old island in the backups must get the same land again, and
## nothing else may change what "Meadow" is.
func test_meadows_are_the_islands_from_before() -> void:
	var w := VoxelWorld.new(8, 8)
	TerrainGen.generate(w, 7)
	assert_eq(w.checksum(), "c153611ea96b4e5d22ce4155197eae5dbffaa43d86f2c46825cd040bb1088c40")


func test_landscapes() -> void:
	var needs := {
		Landscapes.MEADOW: [Blocks.GRASS, Blocks.LEAVES, Blocks.WATER],
		Landscapes.BEACH: [Blocks.SAND, Blocks.GRASS, Blocks.PALM, Blocks.WATER],
		Landscapes.SNOW: [Blocks.SNOW, Blocks.PINE, Blocks.ICE, Blocks.WATER],
		Landscapes.DESERT: [Blocks.SAND, Blocks.CACTUS, Blocks.GRASS, Blocks.PALM, Blocks.WATER],
	}
	for landscape in Landscapes.ALL:
		for seed_value in [3, 2026]:
			var w := VoxelWorld.new(16, 16)
			TerrainGen.generate(w, seed_value, landscape)
			var tops := {}
			var dry := 0
			for x in range(0, 256, 2):
				for z in range(0, 256, 2):
					var y := 63
					while w.get_block_xyz(x, y, z) == Blocks.AIR:
						y -= 1
					var block := w.get_block_xyz(x, y, z)
					tops[block] = tops.get(block, 0) + 1
					dry += int(block != Blocks.WATER and block != Blocks.ICE)
			for block in needs[landscape]:
				assert_true(tops.has(block), "%s %d has %s" % [landscape, seed_value, Blocks.display_name(block)])
			assert_true(dry > 5000, "%s %d has room to build: %d" % [landscape, seed_value, dry])
