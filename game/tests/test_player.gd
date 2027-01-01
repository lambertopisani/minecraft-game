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


func _look_from_behind() -> void:
	player.camera = Camera3D.new()
	player.add_child(player.camera)
	player.position = Vector3(16.5, 11.0, 12.5)
	player.stepped_back = true
	player.yaw = 0.0
	player.pitch = 0.0
	for i in 120:
		player._place_camera(1.0 / 60.0)


func test_the_camera_steps_back_as_far_as_there_is_room() -> void:
	_look_from_behind()
	assert_true(player.sees_self())
	assert_true(player.camera.position.distance_to(Vector3(0, Player.EYE_HEIGHT + Player.UP, Player.BACK)) < 0.05, str(player.camera.position))
	for x in 32:
		for y in range(11, 20):
			world.set_block_raw(x, y, 17, Blocks.STONE)
	player._place_camera(1.0 / 60.0)
	assert_true(12.5 + player.camera.position.z < 17.0, "in front of the wall at once")
	for y in range(11, 20):
		for x in 32:
			world.set_block_raw(x, y, 13, Blocks.STONE)
	player._place_camera(1.0 / 60.0)
	assert_false(player.sees_self(), "too narrow: through the eyes")
	assert_eq(player.aim_from(), player.eye_position())
	player.free()


func test_the_dot_points_near_the_player_from_further_back() -> void:
	_look_from_behind()
	world.set_block_raw(16, 14, 9, Blocks.RED)  # right behind the dot
	var hit := VoxelRay.cast(world, player.aim_from(), Vector3.FORWARD, Player.REACH)
	assert_eq(hit.get("pos"), Vector3i(16, 14, 9))
	player.stepped_back = false
	for i in 120:
		player._place_camera(1.0 / 60.0)
	assert_eq(player.camera.position, Vector3(0, Player.EYE_HEIGHT, 0), "back in the eyes")
	player.free()


func test_see_it_all_finds_what_was_built() -> void:
	var feet := Vector3(16.5, 11, 16.5)
	assert_true(BuiltThings.around(world, feet, {}).has_point(feet), "nothing built: the place itself")
	for y in range(11, 15):
		world.set_block_raw(20, y, 20, Blocks.BRICK)
	world.set_block_raw(22, 14, 20, Blocks.STONE)
	world.set_block_raw(4, 11, 4, Blocks.RED)  # something else, further away
	assert_eq(BuiltThings.around(world, feet, {}), AABB(Vector3(20, 11, 20), Vector3(1, 4, 1)))
	assert_eq(BuiltThings.around(world, feet, {Vector3i(22, 14, 20): true}), AABB(Vector3(20, 11, 20), Vector3(3, 4, 1)))
	player.free()
