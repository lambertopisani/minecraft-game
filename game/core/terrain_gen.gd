class_name TerrainGen
extends RefCounted
## Builds a new island from a seed number.
##
## The same seed always gives the same island (tests rely on that). Shape:
## smooth noise hills, pushed down towards the edges so the land becomes a
## beach and then sea. Then a few trees are planted on the grass.

const GENERATOR_VERSION := 1
const SEA_LEVEL := 20
const MAX_HEIGHT := 50
const TREE_CHANCE := 0.007
const TREE_SPACING := 5


static func generate(world: VoxelWorld, seed_value: int) -> void:
	var heights := _heights(world, seed_value)
	_fill_chunks(world, heights)
	_plant_trees(world, heights, seed_value)


## Surface height for every column, indexed x + z * size_x.
static func _heights(world: VoxelWorld, seed_value: int) -> PackedInt32Array:
	var hills := FastNoiseLite.new()
	hills.seed = seed_value
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.frequency = 0.012
	hills.fractal_octaves = 4

	var shape := FastNoiseLite.new()  # wobbles the coastline so it is not a circle
	shape.seed = seed_value + 1
	shape.frequency = 0.02

	var sx := world.size_x()
	var sz := world.size_z()
	var centre := Vector2(sx / 2.0, sz / 2.0)
	var radius := minf(sx, sz) * 0.5
	var heights := PackedInt32Array()
	heights.resize(sx * sz)
	for z in sz:
		for x in sx:
			var d := Vector2(x, z).distance_to(centre) / radius
			d += shape.get_noise_2d(x, z) * 0.12
			var land := smoothstep(0.98, 0.55, d)  # 1 inland, 0 at sea
			var base := lerpf(SEA_LEVEL - 10.0, SEA_LEVEL + 3.0, land)
			var hill := (hills.get_noise_2d(x, z) * 0.5 + 0.5) * 20.0 * land
			heights[x + z * sx] = clampi(int(base + hill), 2, MAX_HEIGHT)
	return heights


static func _fill_chunks(world: VoxelWorld, heights: PackedInt32Array) -> void:
	var sx := world.size_x()
	for cz in world.chunks_z:
		for cx in world.chunks_x:
			var chunk := world.get_chunk(cx, cz)
			var data := chunk.data  # local copy, written back below (fast path)
			for lz in Chunk.SIZE_Z:
				for lx in Chunk.SIZE_X:
					var h := heights[(cx * 16 + lx) + (cz * 16 + lz) * sx]
					var beach := h <= SEA_LEVEL + 1
					var top := Blocks.SAND if beach else Blocks.GRASS
					var under := Blocks.SAND if beach else Blocks.DIRT
					if h > SEA_LEVEL + 17:
						top = Blocks.STONE
						under = Blocks.STONE
					var column := lx + 16 * lz
					for y in maxi(h, SEA_LEVEL) + 1:
						var id := Blocks.AIR
						if y == 0:
							id = Blocks.BEDROCK
						elif y < h - 3:
							id = Blocks.STONE
						elif y < h:
							id = under
						elif y == h:
							id = top
						elif y <= SEA_LEVEL:
							id = Blocks.WATER
						data[column + Chunk.LAYER * y] = id
			chunk.data = data


static func _plant_trees(world: VoxelWorld, heights: PackedInt32Array, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var sx := world.size_x()
	var sz := world.size_z()
	var taken := {}
	for z in range(3, sz - 3):
		for x in range(3, sx - 3):
			var roll := rng.randf()  # always roll, so the sequence is stable
			if roll >= TREE_CHANCE:
				continue
			var h := heights[x + z * sx]
			if world.get_block_xyz(x, h, z) != Blocks.GRASS or h > MAX_HEIGHT - 8:
				continue
			var cell := Vector2i(x / TREE_SPACING, z / TREE_SPACING)
			if taken.has(cell):
				continue
			taken[cell] = true
			_tree(world, x, h + 1, z, 4 + (x + z) % 2)


static func _tree(world: VoxelWorld, x: int, y: int, z: int, trunk: int) -> void:
	for dy in trunk:
		world.set_block_raw(x, y + dy, z, Blocks.LOG)
	var top := y + trunk
	for dy in range(-2, 2):
		var r := 2 if dy < 0 else 1
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) == r and absi(dz) == r and dy >= 0:
					continue  # round off the upper corners
				var p := Vector3i(x + dx, top + dy, z + dz)
				if world.in_bounds(p) and world.get_block(p) == Blocks.AIR:
					world.set_block_raw(p.x, p.y, p.z, Blocks.LEAVES)
