extends TestCase
## Collecting things to build with: what goes in the basket, and what comes out.

const P := Vector3i(5, 10, 5)

var world: VoxelWorld
var cmds: WorldCommands
var basket: Basket


func before_each() -> void:
	world = VoxelWorld.new(2, 2)
	cmds = WorldCommands.new(world)
	basket = Basket.new()
	world.block_changed.connect(func(pos, old, new_id): basket.on_block(pos, old, new_id))


func _take(pos: Vector3i) -> void:
	basket.ask_remove(pos, 0)
	cmds.apply(WorldCommands.remove(pos))


func _put(pos: Vector3i, block: int) -> bool:
	return basket.ask_place(pos, block, 0) and cmds.apply(WorldCommands.place(pos, block))


func _undo() -> void:
	basket.ask_undo(0)
	cmds.undo()


func test_taking_a_block_away_puts_it_in_the_basket() -> void:
	world.set_block_raw(5, 10, 5, Blocks.STONE)
	_take(P)
	assert_eq(basket.count(Blocks.STONE), 1)
	assert_true(_put(P, Blocks.STONE))
	assert_eq(basket.count(Blocks.STONE), 0)
	assert_false(basket.ask_place(Vector3i(6, 10, 5), Blocks.STONE, 0), "it is used up")


func test_a_trunk_gives_four_planks() -> void:
	world.set_block_raw(5, 10, 5, Blocks.LOG)
	_take(P)
	assert_eq(basket.count(Blocks.PLANKS), 4)
	assert_eq(basket.count(Blocks.LOG), 0)


func test_only_my_own_work_counts() -> void:
	world.set_block(P, Blocks.STONE)
	cmds.apply(WorldCommands.remove(P), 1)
	assert_eq(basket.count(Blocks.STONE), 0, "somebody else took it")


func test_undo_gives_back_and_takes_back() -> void:
	world.set_block_raw(5, 10, 5, Blocks.LOG)
	_take(P)
	_put(P, Blocks.PLANKS)
	assert_eq(basket.count(Blocks.PLANKS), 3)
	_undo()
	assert_eq(basket.count(Blocks.PLANKS), 4, "the block that was placed is back in the basket")
	_undo()
	assert_eq(world.get_block(P), Blocks.LOG)
	assert_eq(basket.count(Blocks.PLANKS), 0, "and the tree has its wood back")


func test_undo_of_free_building_leaves_the_basket_alone() -> void:
	cmds.apply(WorldCommands.place(P, Blocks.RED))
	_undo()
	assert_eq(basket.count(Blocks.RED), 0)


func test_a_block_that_never_arrives_comes_back() -> void:
	basket.add(Blocks.RED, 1)
	assert_true(basket.ask_place(P, Blocks.RED, 1000))
	assert_eq(basket.count(Blocks.RED), 0)
	assert_false(basket.tidy(1000 + Basket.WAIT_MS), "still waiting for the other PC")
	assert_true(basket.tidy(1001 + Basket.WAIT_MS))
	assert_eq(basket.count(Blocks.RED), 1)
	basket.ask_place(P, Blocks.RED, 0)
	basket.leave_island()
	assert_eq(basket.count(Blocks.RED), 1, "also when the island is left")


func test_every_block_can_be_collected_somehow() -> void:
	var in_nature := {}
	for landscape in Landscapes.ALL:
		var land := VoxelWorld.new(16, 16)
		TerrainGen.generate(land, 4242, landscape)
		for chunk in land.chunks:
			for id in Blocks.COUNT:
				if not in_nature.has(id) and chunk.data.has(id):
					in_nature[id] = true
		for block in BasketView.FROM:
			if BasketView.FROM[block] == landscape:
				assert_true(land.chunks.any(func(c): return c.data.has(block)), "%s on %s" % [Blocks.display_name(block), landscape])
	for block in Blocks.PALETTE:
		if not Basket.holds(block):
			assert_true(Basket.NEVER_HELD.has(block))
			continue
		assert_true(Finds.KINDS.has(block) or in_nature.has(block), Blocks.display_name(block))
	for block in Finds.KINDS:
		assert_true(Basket.holds(block), "something to pick that no basket holds")


func test_saving() -> void:
	var root := "user://test_baskets_%d" % Time.get_ticks_usec()
	basket.add(Blocks.RED, 7)
	basket.add(Blocks.SNOW, 5000)
	var service := BasketService.new(root)
	assert_false(service.is_on("anna"), "a new player has all blocks")
	service.keep("anna", true, basket, ["anna", "leo"])
	service.keep("leo", false, Basket.new(), ["anna", "leo"])
	var again := BasketService.new(root)
	assert_true(again.is_on("anna"))
	assert_eq(again.basket_of("anna").count(Blocks.RED), 7)
	assert_eq(again.basket_of("anna").count(Blocks.SNOW), Basket.MOST)
	assert_eq(again.basket_of("leo").blocks.size(), 0)
	again.keep("leo", false, Basket.new(), ["leo"])
	assert_false(BasketService.new(root).is_on("anna"), "the basket of a removed player is gone")
	DirAccess.remove_absolute(root + "/baskets.json")
	DirAccess.remove_absolute(root)


func test_a_damaged_file_does_no_harm() -> void:
	var b := Basket.from_dict({"11": "many", "x": 3, "1": 5, "7": 2, "14": -4, "12": 3.0, "900": 1})
	assert_eq(b.to_dict(), {"12": 3})
	assert_eq(Basket.from_dict(null).to_dict(), {})


func test_flowers_are_the_same_for_everybody() -> void:
	var size := Vector2i(256, 256)
	assert_eq(Finds.spots(size, 5), Finds.spots(size, 5))
	assert_ne(Finds.spots(size, 5), Finds.spots(size, 6))


func test_flowers_only_grow_on_natural_ground() -> void:
	world.set_block_raw(3, 10, 3, Blocks.GRASS)
	assert_eq(Finds.ground_at(world, Vector2i(3, 3)), 11)
	world.set_block_raw(3, 11, 3, Blocks.WATER)
	assert_eq(Finds.ground_at(world, Vector2i(3, 3)), -1, "not under water")
	world.set_block_raw(3, 11, 3, Blocks.PLANKS)
	assert_eq(Finds.ground_at(world, Vector2i(3, 3)), -1, "not on a floor somebody built")
	assert_eq(Finds.ground_at(world, Vector2i(4, 4)), -1, "not in the air")


func test_every_landscape_has_enough_near_the_start() -> void:
	for landscape in Landscapes.ALL:
		var land := VoxelWorld.new(16, 16)
		TerrainGen.generate(land, 4242, landscape)
		var kinds := {}
		for spot in Finds.spots(Vector2i(256, 256), 77):
			if Vector2(spot[0]).distance_to(Vector2(128, 128)) < 60.0 and Finds.ground_at(land, spot[0]) >= 0:
				kinds[spot[1]] = true
		assert_eq(kinds.size(), Finds.KINDS.size(), landscape)
