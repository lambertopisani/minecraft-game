extends TestCase
## The rules for placing and removing blocks, and Undo.

var world: VoxelWorld
var cmds: WorldCommands


func before_each() -> void:
	world = VoxelWorld.new(2, 2)
	world.set_block_raw(5, 0, 5, Blocks.BEDROCK)
	cmds = WorldCommands.new(world)


func test_place_and_remove() -> void:
	var p := Vector3i(5, 10, 5)
	assert_true(cmds.apply(WorldCommands.place(p, Blocks.RED)))
	assert_eq(world.get_block(p), Blocks.RED)
	assert_eq(cmds.check(WorldCommands.place(p, Blocks.BLUE)), "occupied")
	assert_true(cmds.apply(WorldCommands.remove(p)))
	assert_eq(world.get_block(p), Blocks.AIR)


func test_rules_refuse_bad_commands() -> void:
	assert_eq(cmds.check(WorldCommands.place(Vector3i(-1, 5, 5), Blocks.RED)), "out_of_bounds")
	assert_eq(cmds.check(WorldCommands.place(Vector3i(5, 5, 5), Blocks.BEDROCK)), "not_placeable")
	assert_eq(cmds.check(WorldCommands.remove(Vector3i(5, 0, 5))), "unbreakable")
	assert_eq(cmds.check(WorldCommands.remove(Vector3i(6, 6, 6))), "nothing_there")
	assert_eq(cmds.check({"type": "explode", "pos": Vector3i(1, 1, 1)}), "unknown_type")
	assert_eq(cmds.check({"pos": "nonsense"}), "malformed")


func test_can_place_into_water() -> void:
	var p := Vector3i(8, 8, 8)
	world.set_block(p, Blocks.WATER)
	assert_true(cmds.apply(WorldCommands.place(p, Blocks.PLANKS)))


func test_never_place_inside_a_player() -> void:
	cmds.blockers.append(func(p): return p == Vector3i(3, 3, 3))
	assert_eq(cmds.check(WorldCommands.place(Vector3i(3, 3, 3), Blocks.RED)), "player_in_the_way")


func test_undo_reverses_in_order() -> void:
	var p := Vector3i(4, 4, 4)
	cmds.apply(WorldCommands.place(p, Blocks.RED))
	cmds.apply(WorldCommands.remove(p))
	assert_true(cmds.undo())
	assert_eq(world.get_block(p), Blocks.RED, "undo the remove")
	assert_true(cmds.undo())
	assert_eq(world.get_block(p), Blocks.AIR, "undo the place")
	assert_false(cmds.undo(), "nothing left to undo")


func test_undo_history_is_capped() -> void:
	for i in WorldCommands.MAX_UNDO + 20:
		cmds.apply(WorldCommands.place(Vector3i(i % 32, 1 + i / 32, 1), Blocks.RED))
	assert_eq(cmds.undo_stacks[0].size(), WorldCommands.MAX_UNDO)


func test_everyone_has_their_own_undo() -> void:
	var mine := Vector3i(4, 4, 4)
	var theirs := Vector3i(6, 4, 4)
	cmds.apply(WorldCommands.place(mine, Blocks.RED), 0)
	cmds.apply(WorldCommands.place(theirs, Blocks.BLUE), 1)
	assert_true(cmds.undo(0))
	assert_eq(world.get_block(mine), Blocks.AIR)
	assert_eq(world.get_block(theirs), Blocks.BLUE, "someone else's block stays")
	assert_false(cmds.undo(0))
	assert_true(cmds.undo(1))
