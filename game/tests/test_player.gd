extends TestCase
## Walking, landing and bumping into blocks (no window needed).

var world: VoxelWorld
var player: Player


func before_each() -> void:
	world = VoxelWorld.new(2, 2)
	for x in 32:
		for z in 32:
			world.set_block_raw(x, 10, z, Blocks.GRASS)
	player = Player.new()
	player.setup(world, Vector3(8.5, 15.0, 8.5))



func test_falls_and_lands_on_ground() -> void:
	for i in 120:
		player.velocity.y -= Player.GRAVITY / 60.0
		player.move_and_collide(player.velocity / 60.0)
	assert_true(absf(player.position.y - 11.0) < 0.01, "stands on top of y=10, got %f" % player.position.y)
	assert_true(player.on_floor)
	player.free()


func test_wall_stops_walking() -> void:
	player.position = Vector3(8.5, 11.0, 8.5)
	world.set_block_raw(10, 11, 8, Blocks.STONE)
	world.set_block_raw(10, 12, 8, Blocks.STONE)
	for i in 60:
		player.move_and_collide(Vector3(4.0 / 60.0, 0, 0))
	assert_true(player.position.x < 10.0 - Player.WIDTH / 2.0 + 0.01, "stopped at the wall, x=%f" % player.position.x)
	assert_true(player.position.x > 9.5)
	player.free()


func test_island_edge_is_a_wall() -> void:
	player.position = Vector3(1.0, 11.0, 8.5)
	for i in 60:
		player.move_and_collide(Vector3(-4.0 / 60.0, 0, 0))
	assert_true(player.position.x >= Player.WIDTH / 2.0, "x=%f" % player.position.x)
	player.free()


func test_occupies_blocks_it_stands_in() -> void:
	player.position = Vector3(8.5, 11.0, 8.5)
	assert_true(player.occupies(Vector3i(8, 11, 8)))
	assert_true(player.occupies(Vector3i(8, 12, 8)))
	assert_false(player.occupies(Vector3i(8, 13, 8)))
	assert_false(player.occupies(Vector3i(10, 11, 8)))
	player.free()
