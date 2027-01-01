class_name BuiltThings
extends RefCounted
## Guesses what a child is building, for "see it all": the nearest group of blocks that do not
## grow on an island by themselves, or that somebody put there since the island was opened.

const FAR := 16  # blocks to each side
const LOW := 8
const HIGH := 24
const GAP := 3  # parts that are nearer than this belong together
const NATURE: Array[int] = [
	Blocks.AIR, Blocks.BEDROCK, Blocks.GRASS, Blocks.DIRT, Blocks.STONE, Blocks.SAND, Blocks.WATER, Blocks.LOG,
	Blocks.LEAVES, Blocks.SNOW, Blocks.ICE, Blocks.CACTUS, Blocks.PALM, Blocks.PINE,
]


## The box around it. With nothing built nearby: the place around the player.
static func around(world: VoxelWorld, feet: Vector3, placed: Dictionary) -> AABB:
	var middle := Vector3i(feet.floor())
	var cells := {}  # cube of GAP blocks -> box around the built blocks in it
	for y in range(maxi(0, middle.y - LOW), mini(Chunk.SIZE_Y, middle.y + HIGH)):
		for z in range(middle.z - FAR, middle.z + FAR + 1):
			for x in range(middle.x - FAR, middle.x + FAR + 1):
				var block := world.get_block_xyz(x, y, z)
				if block == Blocks.AIR or (block in NATURE and not placed.has(Vector3i(x, y, z))):
					continue
				var cell := Vector3i(x, y, z) / GAP
				var one := AABB(Vector3(x, y, z), Vector3.ONE)
				cells[cell] = cells[cell].merge(one) if cells.has(cell) else one
	if cells.is_empty():
		return AABB(feet - Vector3(5, 0, 5), Vector3(10, 5, 10))
	var nearest: Vector3i = cells.keys()[0]
	for cell in cells:
		if cells[cell].get_center().distance_squared_to(feet) < cells[nearest].get_center().distance_squared_to(feet):
			nearest = cell
	var box: AABB = cells[nearest]
	var todo := [nearest]
	cells.erase(nearest)
	while not todo.is_empty():
		var cell: Vector3i = todo.pop_back()
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var next := cell + Vector3i(dx, dy, dz)
					if cells.has(next):
						box = box.merge(cells[next])
						cells.erase(next)
						todo.append(next)
	return box
