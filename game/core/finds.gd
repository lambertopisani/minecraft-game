class_name Finds
extends RefCounted
## Things that lie on the ground for a child who collects: flowers, firewood and
## piles of bricks. Each one gives a few blocks.
##
## They are not blocks and are never saved, so the island itself does not
## change. Where they are follows from a number (`salt`) and the land, so two
## children on one island see the same ones, but each picks their own.

const GIVES := 4
const CELL := 8  # at most one in every 8 x 8 blocks
const CHANCE := 0.75
const GROUND: Array[int] = [Blocks.GRASS, Blocks.SAND, Blocks.SNOW]

## What each kind gives. A flower gives blocks of its colour.
const KINDS: Array[int] = [
	Blocks.RED, Blocks.ORANGE, Blocks.YELLOW, Blocks.GREEN, Blocks.BLUE, Blocks.PURPLE, Blocks.PINK, Blocks.WHITE,
	Blocks.BLACK,
	Blocks.BRICK, Blocks.PLANKS,
]


static func is_flower(kind: int) -> bool:
	return KINDS[kind] != Blocks.BRICK and KINDS[kind] != Blocks.PLANKS


## Everywhere something could lie: [[column, kind]]. Whether it does depends on
## the ground there; see ground_at().
static func spots(size: Vector2i, salt: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var out := []
	for z in range(0, size.y - CELL + 1, CELL):
		for x in range(0, size.x - CELL + 1, CELL):
			var there := rng.randf() < CHANCE  # always roll everything, so one spot does not move the others
			var at := Vector2i(x + rng.randi_range(0, CELL - 1), z + rng.randi_range(0, CELL - 1))
			var kind := rng.randi_range(0, KINDS.size() - 1)
			if there:
				out.append([at, kind])
	return out


## Height of the free place on natural ground in this column, or -1 if there is none.
static func ground_at(world: VoxelWorld, column: Vector2i) -> int:
	var y := world.surface_y(column.x, column.y)
	if y < 0 or y + 1 >= Chunk.SIZE_Y or not GROUND.has(world.get_block_xyz(column.x, y, column.y)) \
			or world.get_block_xyz(column.x, y + 1, column.y) != Blocks.AIR:
		return -1
	return y + 1
