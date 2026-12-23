class_name TerrainGen
extends RefCounted
## Builds a new island from a seed number and a landscape (core/landscapes.gd).
##
## The same seed always gives the same island (tests rely on that). Shape:
## smooth noise hills, pushed down towards the edges so the land becomes a
## beach and then sea. Then trees, palms, pines or cactuses are planted.

const GENERATOR_VERSION := 1
const SEA_LEVEL := 20
const MAX_HEIGHT := 50
const TREE_SPACING := 5

## low: how far the lowest land is above the sea. hills: how high they rise from there.
## plants: chance for each block of ground, by the kind of ground.
const SHAPES := {
	Landscapes.MEADOW: {"low": 3.0, "hills": 20.0, "plants": {Blocks.GRASS: 0.007}},
	Landscapes.BEACH: {"low": -2.0, "hills": 10.0, "plants": {Blocks.SAND: 0.006, Blocks.GRASS: 0.012}},
	Landscapes.SNOW: {"low": 1.0, "hills": 27.0, "plants": {Blocks.SNOW: 0.008}},
	Landscapes.DESERT: {"low": 3.0, "hills": 13.0, "plants": {Blocks.SAND: 0.004, Blocks.GRASS: 0.02}},
	Landscapes.RACE_TRACK: {"low": 3.0, "hills": 9.0, "plants": {Blocks.GRASS: 0.012}},
	Landscapes.PLAIN: {"low": 3.0, "hills": 4.0, "plants": {Blocks.GRASS: 0.0015}},
}
## The pond in the desert and inside the race track: its size, how far the grass reaches, and where the dunes begin.
const POND := 6.0
const POND_GRASS := 10.5
const POND_EDGE := 19.0


static func generate(world: VoxelWorld, seed_value: int, landscape := Landscapes.MEADOW) -> void:
	var oasis := Vector2.INF
	var road := PackedFloat32Array()  # how far every column is from the race track
	if landscape == Landscapes.DESERT:
		oasis = _oasis(world, seed_value)
	elif landscape == Landscapes.RACE_TRACK:
		oasis = Vector2(RaceTrack.middle(world)) + RaceTrack.POND
		road = RaceTrack.distances(world)
	var heights := _heights(world, seed_value, landscape, oasis, road)
	_fill_chunks(world, heights, seed_value, landscape, oasis)
	_plant(world, heights, seed_value, SHAPES[landscape]["plants"], road)
	if landscape == Landscapes.RACE_TRACK:
		RaceTrack.build(world, seed_value)


## The desert's pond lies near the middle, where children start.
static func _oasis(world: VoxelWorld, seed_value: int) -> Vector2:
	var size := Vector2(world.size_x(), world.size_z())
	return size / 2.0 + Vector2.from_angle(seed_value % 360) * minf(size.x, size.y) * 0.09


## Surface height for every column, indexed x + z * size_x.
static func _heights(world: VoxelWorld, seed_value: int, landscape: String, oasis: Vector2, road: PackedFloat32Array) -> PackedInt32Array:
	var hills := FastNoiseLite.new()
	hills.seed = seed_value
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.frequency = 0.012
	hills.fractal_octaves = 4
	var dunes := landscape == Landscapes.DESERT
	if dunes:
		hills.frequency = 0.014
		hills.fractal_octaves = 1

	var shape := FastNoiseLite.new()  # wobbles the coastline so it is not a circle
	shape.seed = seed_value + 1
	shape.frequency = 0.02

	var low: float = SHAPES[landscape]["low"]
	var high: float = SHAPES[landscape]["hills"]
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
			var base := lerpf(SEA_LEVEL - 10.0, SEA_LEVEL + low, land)
			var rise := hills.get_noise_2d(x, z) * 0.5 + 0.5
			if dunes:  # long ridges with round valleys
				rise = pow(1.0 - absf(rise * 2.0 - 1.0), 2.0)
			var h := base + rise * high * land
			if oasis != Vector2.INF:
				var away := Vector2(x, z).distance_to(oasis) + shape.get_noise_2d(x * 4.0, z * 4.0) * 2.0
				var shore := lerpf(SEA_LEVEL - 3.0, SEA_LEVEL + 1.5, smoothstep(POND * 0.4, POND + 1.0, away))
				h = lerpf(shore, h, smoothstep(POND_GRASS - 1.0, POND_EDGE, away))
			if not road.is_empty():
				h = lerpf(h, RaceTrack.HEIGHT + 0.5, RaceTrack.level(x, z, Vector2i(centre), road[x + z * sx]))
			heights[x + z * sx] = clampi(int(h), 2, MAX_HEIGHT)
	return heights


static func _fill_chunks(world: VoxelWorld, heights: PackedInt32Array, seed_value: int, landscape: String, oasis: Vector2) -> void:
	var frozen := FastNoiseLite.new()  # where the shallow water is ice
	frozen.seed = seed_value + 2
	frozen.frequency = 0.03
	var sx := world.size_x()
	for cz in world.chunks_z:
		for cx in world.chunks_x:
			var chunk := world.get_chunk(cx, cz)
			var data := chunk.data  # local copy, written back below (fast path)
			for lz in Chunk.SIZE_Z:
				for lx in Chunk.SIZE_X:
					var x := cx * 16 + lx
					var z := cz * 16 + lz
					var h := heights[x + z * sx]
					var top := Blocks.SAND
					var under := Blocks.SAND
					var surface := Blocks.WATER
					match landscape:
						Landscapes.MEADOW, Landscapes.RACE_TRACK, Landscapes.PLAIN:
							if h > SEA_LEVEL + 17:
								top = Blocks.STONE
								under = Blocks.STONE
							elif h > SEA_LEVEL + 1:
								top = Blocks.GRASS
								under = Blocks.DIRT
						Landscapes.BEACH:
							if h > SEA_LEVEL + 4:
								top = Blocks.GRASS
								under = Blocks.DIRT
						Landscapes.SNOW:
							if h >= SEA_LEVEL:
								top = Blocks.SNOW
								under = Blocks.SNOW
							elif h > SEA_LEVEL - 5 and frozen.get_noise_2d(x, z) > -0.05:
								surface = Blocks.ICE
						Landscapes.DESERT:
							if h >= SEA_LEVEL and Vector2(x, z).distance_to(oasis) < POND_GRASS:
								top = Blocks.GRASS
								under = Blocks.DIRT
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
						elif y < SEA_LEVEL:
							id = Blocks.WATER
						else:
							id = surface
						data[column + Chunk.LAYER * y] = id
			chunk.data = data


static func _plant(world: VoxelWorld, heights: PackedInt32Array, seed_value: int, chances: Dictionary, road: PackedFloat32Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var most: float = chances.values().max()
	var sx := world.size_x()
	var sz := world.size_z()
	var taken := {}
	for z in range(3, sz - 3):
		for x in range(3, sx - 3):
			var roll := rng.randf()  # always roll, so the sequence is stable
			if roll >= most:
				continue
			var h := heights[x + z * sx]
			var ground := world.get_block_xyz(x, h, z)
			if roll >= chances.get(ground, 0.0) or h <= SEA_LEVEL or h > MAX_HEIGHT - 8:
				continue
			if not road.is_empty() and RaceTrack.level(x, z, RaceTrack.middle(world), road[x + z * sx]) > 0.7:
				continue  # nothing in the way of the cars
			var cell := Vector2i(x / TREE_SPACING, z / TREE_SPACING)
			if taken.has(cell):
				continue
			taken[cell] = true
			var odd := (x + z) % 2
			if chances.has(Blocks.SNOW):
				_pine(world, x, h + 1, z, 6 + odd)
			elif not chances.has(Blocks.SAND):
				_tree(world, x, h + 1, z, 4 + odd)
			elif chances[Blocks.SAND] < 0.005 and ground == Blocks.SAND:
				_cactus(world, x, h + 1, z, 2 + odd)
			else:
				_palm(world, x, h + 1, z, 5 + odd)


static func _tree(world: VoxelWorld, x: int, y: int, z: int, trunk: int) -> void:
	_trunk(world, x, y, z, trunk)
	var top := y + trunk
	for dy in range(-2, 2):
		var r := 2 if dy < 0 else 1
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) == r and absi(dz) == r and dy >= 0:
					continue  # round off the upper corners
				_leaf(world, x + dx, top + dy, z + dz, Blocks.LEAVES)


## A trunk with eight long leaves that hang down at the ends.
static func _palm(world: VoxelWorld, x: int, y: int, z: int, trunk: int) -> void:
	_trunk(world, x, y, z, trunk)
	var top := y + trunk
	_leaf(world, x, top, z, Blocks.PALM)
	for side in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		_leaf(world, x + side.x, top, z + side.y, Blocks.PALM)
		_leaf(world, x + side.x * 2, top, z + side.y * 2, Blocks.PALM)
		_leaf(world, x + side.x * 3, top - 1, z + side.y * 3, Blocks.PALM)
		var corner: Vector2i = side + Vector2i(-side.y, side.x)
		_leaf(world, x + corner.x, top, z + corner.y, Blocks.PALM)
		_leaf(world, x + corner.x * 2, top - 1, z + corner.y * 2, Blocks.PALM)


## Wide and narrow rings of branches up to a point.
static func _pine(world: VoxelWorld, x: int, y: int, z: int, trunk: int) -> void:
	_trunk(world, x, y, z, trunk)
	for ring in trunk - 1:
		var r := 0 if ring == 0 else 1 if ring % 2 == 1 else 2
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) + absi(dz) <= r + int(ring > 3):
					_leaf(world, x + dx, y + trunk - ring, z + dz, Blocks.PINE)


static func _cactus(world: VoxelWorld, x: int, y: int, z: int, tall: int) -> void:
	for dy in tall:
		world.set_block_raw(x, y + dy, z, Blocks.CACTUS)
	if tall > 2:  # an arm
		var side := 1 if x % 2 == 0 else -1
		_leaf(world, x + side, y + 1, z, Blocks.CACTUS)


static func _trunk(world: VoxelWorld, x: int, y: int, z: int, tall: int) -> void:
	for dy in tall:
		world.set_block_raw(x, y + dy, z, Blocks.LOG)


## Only where there is nothing yet.
static func _leaf(world: VoxelWorld, x: int, y: int, z: int, block: int) -> void:
	if world.in_bounds_xyz(x, y, z) and world.get_block_xyz(x, y, z) == Blocks.AIR:
		world.set_block_raw(x, y, z, block)
