class_name RobotIsland
extends RefCounted
## The robot on the real island. It puts down real blocks, the same way as the
## player does, so Undo and the rules for visitors work for them too.

const LEASH := 9  # blocks from the player, because visitors can only build nearby

var world: VoxelWorld
var middle: Vector3i  # where the player stands
var place: Callable  # (position) -> true if a block may go there


func _init(p_world: VoxelWorld, p_middle: Vector3i, p_place: Callable) -> void:
	world = p_world
	middle = p_middle
	place = p_place


func floor_at(x: int, z: int, highest: int) -> int:
	if absi(x - middle.x) > LEASH or absi(z - middle.z) > LEASH or world.blocks_player(x, highest, z):
		return Robot.WALL
	var y := highest
	# It wades through the topmost layer of water, so it can build a bridge there.
	while y > 0 and not world.blocks_player(x, y - 1, z) and world.get_block_xyz(x, y, z) != Blocks.WATER:
		y -= 1
	return y


func put(at: Vector3i) -> bool:
	return absi(at.y - middle.y) <= LEASH and place.call(at)
