extends TestCase
## Turning blocks into triangles.

var atlas: TextureAtlas


func before_each() -> void:
	atlas = TextureAtlas.build()


func _faces(arrays) -> int:
	return 0 if arrays == null else arrays[Mesh.ARRAY_VERTEX].size() / 4


func test_single_block_has_six_faces() -> void:
	var w := VoxelWorld.new(1, 1)
	w.set_block(Vector3i(5, 10, 5), Blocks.STONE)
	var r := ChunkMesher.build_arrays(w, 0, 0, atlas, Blocks.opaque_table())
	assert_eq(_faces(r["opaque"]), 6)
	assert_eq(r["water"], null)


func test_touching_blocks_hide_shared_faces() -> void:
	var w := VoxelWorld.new(1, 1)
	w.set_block(Vector3i(5, 10, 5), Blocks.STONE)
	w.set_block(Vector3i(6, 10, 5), Blocks.STONE)
	var r := ChunkMesher.build_arrays(w, 0, 0, atlas, Blocks.opaque_table())
	assert_eq(_faces(r["opaque"]), 10)


func test_block_on_floor_hides_bottom() -> void:
	var w := VoxelWorld.new(1, 1)
	w.set_block(Vector3i(5, 0, 5), Blocks.STONE)  # y-1 is bedrock below the world
	var r := ChunkMesher.build_arrays(w, 0, 0, atlas, Blocks.opaque_table())
	assert_eq(_faces(r["opaque"]), 5)


func test_water_only_draws_against_air() -> void:
	var w := VoxelWorld.new(1, 1)
	w.set_block(Vector3i(5, 5, 5), Blocks.WATER)
	w.set_block(Vector3i(5, 4, 5), Blocks.SAND)
	var r := ChunkMesher.build_arrays(w, 0, 0, atlas, Blocks.opaque_table())
	assert_eq(_faces(r["water"]), 5, "no water face against the sand below")
	assert_eq(_faces(r["opaque"]), 6, "sand under water still draws its top")


func test_faces_point_outwards() -> void:
	# Godot draws the side of a triangle whose corners run clockwise; check
	# every face's winding gives a normal that points away from the block.
	for f in ChunkMesher.FACES:
		var c: Array = f["corners"]
		var n: Vector3 = -(c[1] - c[0]).cross(c[2] - c[0])
		assert_eq(Vector3i(n.normalized().round()), f["dir"], "face %s" % str(f["dir"]))


func test_atlas_has_a_tile_for_every_block() -> void:
	for id in Blocks.PALETTE:
		for t in atlas.tiles[id]:
			assert_true(t >= 0 and t < atlas.tile_count)
	assert_eq(atlas.icon(Blocks.RED).get_width(), 64)


## Chunks are redrawn from a frozen copy; it must look exactly like the original,
## also at the edges, and not change when the island does.
func test_frozen_copy_draws_the_same() -> void:
	var w := VoxelWorld.new(3, 3)
	TerrainGen.generate(w, 7)
	var table := Blocks.opaque_table()
	var original := ChunkMesher.build_arrays(w, 1, 1, atlas, table)
	var copy := w.snapshot_around(1, 1)
	for y in 40:
		w.set_block(Vector3i(20, y, 20), Blocks.AIR)
		w.set_block(Vector3i(15, y, 20), Blocks.AIR)
	var drawn := ChunkMesher.build_arrays(copy, 1, 1, atlas, table)
	assert_true(drawn["opaque"][Mesh.ARRAY_VERTEX] == original["opaque"][Mesh.ARRAY_VERTEX], "same picture")
	assert_ne(ChunkMesher.build_arrays(w, 1, 1, atlas, table)["opaque"][Mesh.ARRAY_VERTEX].size(),
		original["opaque"][Mesh.ARRAY_VERTEX].size())
