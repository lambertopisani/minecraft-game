extends TestCase
## Driving the cars of the race track island, without a window.

const STEP := 1.0 / 60.0

static var _shared: VoxelWorld  # building a race track takes a second, so only once

var world: VoxelWorld


func before_each() -> void:
	if _shared == null:
		_shared = VoxelWorld.new(16, 16)
		TerrainGen.generate(_shared, 7, Landscapes.RACE_TRACK)
	world = _shared


func _parked(team: int) -> RaceCar:
	return RaceCar.new(world, RaceTrack.parking(world, team), RaceCars.HOME_YAW)


## The farthest it gets from the middle of the road while driving by itself.
func _drive_a_lap(car: RaceCar, seconds: float) -> Dictionary:
	var line := RaceTrack.line()
	var m := Vector2(RaceTrack.middle(world))
	var farthest := 0.0
	for i in int(seconds / STEP):
		if car.drive(STEP, 1.0, Autopilot.turn(car)):
			return {"seconds": i * STEP, "farthest": farthest}
		if i > 900:  # out of the pit lane
			farthest = maxf(farthest, (Vector2(car.pos.x, car.pos.z) - m).distance_to(line[car._nearest(line)]))
	return {}


func test_every_team_has_a_car_in_the_pit_lane() -> void:
	var cars := RaceCars.new(world)
	cars.park_all()
	assert_eq(cars.cars.size(), RaceTrack.TEAMS.size())
	for c in cars.cars:
		assert_eq(c["pos"].y, RaceTrack.HEIGHT + 1.0, "it stands on the ground")
		assert_false(RaceCar.hits(world, c["pos"]))


func test_every_car_can_drive_a_lap() -> void:
	for team in RaceTrack.TEAMS.size():
		var car := _parked(team)
		var lap := _drive_a_lap(car, 150.0)
		assert_false(lap.is_empty(), "car %d gets around the track" % team)
		if not lap.is_empty():
			print("        car %d: a lap in %.0f s, at most %.1f from the middle" % [team, lap["seconds"], lap["farthest"]])
			assert_true(lap["farthest"] < RaceTrack.WIDE / 2.0, "car %d stays on the road (%.1f)" % [team, lap["farthest"]])
		assert_eq(car.laps, 1)


func test_faster_cars_can_stay_on_the_road_too() -> void:
	var before := 0.0
	for pace in GameSettings.CHOICES["speed"]:
		var car := _parked(0)
		car.pace = pace
		var lap := _drive_a_lap(car, 150.0)
		assert_false(lap.is_empty(), "%.1f times as fast" % pace)
		if not lap.is_empty():
			print("        %.1f times as fast: a lap in %.0f s, at most %.1f from the middle" % [pace, lap["seconds"], lap["farthest"]])
			assert_true(lap["farthest"] < RaceTrack.WIDE / 2.0 + 1.5, "about on the road")
			assert_true(before == 0.0 or lap["seconds"] < before)
			before = lap["seconds"]


func test_the_other_direction_counts_too() -> void:
	var m := RaceTrack.middle(world)
	var car := RaceCar.new(world, Vector3(m.x - 10, RaceTrack.HEIGHT + 1, m.y + RaceTrack.ROAD_Z), PI / 2.0)
	assert_false(_drive_a_lap(car, 150.0).is_empty())


func test_driving_to_and_fro_over_the_line_is_no_lap() -> void:
	var m := RaceTrack.middle(world)
	var car := RaceCar.new(world, Vector3(m.x - 6, RaceTrack.HEIGHT + 1, m.y + RaceTrack.ROAD_Z), -PI / 2.0)
	for i in 6:
		for step in 120:
			car.drive(STEP, 1.0 if i % 2 == 0 else -1.0, 0.0)
	assert_eq(car.laps, 0)


func test_the_steering_belongs_to_the_child() -> void:
	var m := RaceTrack.middle(world)
	for turn in [1.0, -1.0]:
		var car := RaceCar.new(world, Vector3(m.x, RaceTrack.HEIGHT + 1, m.y + RaceTrack.ROAD_Z), -PI / 2.0)
		for step in 40:
			car.drive(STEP, 1.0, turn)
		assert_true((car.pos.z - m.y - RaceTrack.ROAD_Z) * turn < -0.2, "left is left and right is right")


func test_the_car_never_steers_by_itself() -> void:
	var car := RaceCar.new(world, RaceTrack.grid(world, 0), -PI / 2.0)
	for step in 300:
		car.drive(STEP, 1.0, 0.0)
	assert_eq([car.steer, car.yaw], [0.0, -PI / 2.0])


func test_a_wall_only_slows_the_car_down_and_nobody_gets_stuck() -> void:
	var w := VoxelWorld.new(16, 16)
	TerrainGen.generate(w, 7, Landscapes.RACE_TRACK)
	var m := RaceTrack.middle(w)
	for z in range(RaceTrack.ROAD_Z - 12, RaceTrack.ROAD_Z + 13):  # somebody built a wall over the road
		for y in 3:
			w.set_block(Vector3i(m.x + 30, RaceTrack.HEIGHT + 1 + y, m.y + z), Blocks.BRICK)
	var car := RaceCar.new(w, Vector3(m.x + 10, RaceTrack.HEIGHT + 1, m.y + RaceTrack.ROAD_Z), -PI / 2.0)
	for i in 600:
		car.drive(STEP, 1.0, Autopilot.turn(car))
		assert_false(RaceCar.hits(w, car.pos), "never inside a wall")
	assert_true(car.pos.x > m.x + 31, "it is put back on the road behind the wall")


func test_the_whole_island_can_be_explored() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 8:
		var car := _parked(i % 6)
		var turn := 0.0
		for step in 60 * 40:
			if step % 45 == 0:
				turn = [0.0, 0.0, 1.0, -1.0][rng.randi() % 4]
			car.drive(STEP, 1.0, turn)
			if RaceCar.hits(world, car.pos) or not car.pos.is_finite():
				assert_true(false, "inside a block at %s" % car.pos)
				break
		assert_true(car.pos.y >= TerrainGen.SEA_LEVEL, "it floats")


func test_it_climbs_one_block_but_not_two() -> void:
	var w := VoxelWorld.new(2, 2)
	for x in 32:
		for z in 32:
			w.set_block_raw(x, 9, z, Blocks.GRASS)
			if z < 16:
				w.set_block_raw(x, 10, z, Blocks.GRASS)
			if z < 6:
				w.set_block_raw(x, 11, z, Blocks.GRASS)
				w.set_block_raw(x, 12, z, Blocks.GRASS)
	var car := RaceCar.new(w, Vector3(16, 10, 24), 0.0)
	var highest := 0.0
	for i in 170:
		car.drive(STEP, 1.0, 0.0)
		highest = maxf(highest, car.pos.y)
	assert_true(absf(highest - 11.0) < 0.1, "highest %.1f" % highest)


func test_cars_push_each_other_gently() -> void:
	var m := RaceTrack.middle(world)
	var other := Vector3(m.x, RaceTrack.HEIGHT + 1, m.y + RaceTrack.ROAD_Z)
	var car := RaceCar.new(world, other + Vector3(0.3, 0, 0.3), 0.0)
	for i in 120:
		car.drive(STEP, 0.0, 0.0, [other])
	assert_true(car.pos.distance_to(other) > RaceCar.CAR_GAP * 0.9)


func test_only_one_child_gets_a_car() -> void:
	var cars := RaceCars.new(world)
	cars.park_all()
	assert_true(cars.sit(1, 2))
	assert_false(cars.sit(2, 2), "it is taken")
	assert_false(cars.sit(2, 6) or cars.sit(2, -1), "there is no such car")
	assert_true(cars.sit(1, 3), "changing cars")
	assert_eq(cars.car_of(1), 3)
	assert_true(cars.sit(2, 2), "the first one is free again")
	cars.move(2, Vector3(NAN, 0, 0), 0.0, 0.0, 0)
	assert_true(cars.cars[2]["pos"].is_finite(), "nonsense is ignored")
	cars.move(2, Vector3(100, 40, 100), 1.0, 9.0, 3)
	cars.tick(0.1, func(slot): return slot == 1)
	assert_eq(cars.car_of(2), -1, "a child who has gone leaves the car")
	assert_eq(cars.car_of(1), 3)
	assert_true(RaceCar.hits(world, cars.cars[2]["pos"] - Vector3(0, 0.1, 0)), "the empty car falls to the ground")
	cars.tick(RaceCars.HOME_SECONDS + 1.0, func(_slot): return true)
	assert_eq(cars.cars[2]["pos"], cars.cars[2]["home"], "and goes home after a while")


func test_a_visitor_sees_the_same_cars() -> void:
	var cars := RaceCars.new(world)
	cars.park_all()
	cars.sit(0, 1)
	cars.sit(3, 4)
	var there := RaceCars.new(world)
	there.show(cars.state(), 3)
	assert_eq(there.state(), cars.state())
	there.move(3, Vector3(50, 40, 50), 0.0, 0.0, 2)
	there.show(cars.state(), 3)
	assert_eq(there.cars[4]["pos"], Vector3(50, 40, 50), "my own car is where I drive it")
	there.show(PackedFloat32Array([1, 2, 3]), 3)
	assert_eq(there.cars.size(), 6, "nonsense is ignored")


func test_no_block_can_be_put_into_a_car() -> void:
	var cars := RaceCars.new(world)
	cars.park_all()
	assert_true(cars.in_the_way(Vector3i(cars.cars[0]["pos"].floor())))
	assert_false(cars.in_the_way(Vector3i(cars.cars[0]["pos"].floor()) + Vector3i(0, 3, 0)))


# ---------- races ----------

func test_the_starting_grid_is_free_and_before_the_line() -> void:
	for place in NetProtocol.MAX_PLAYERS:
		var at := RaceTrack.grid(world, place)
		assert_false(RaceCar.hits(world, at), "place %d" % place)
		assert_true(at.x < RaceTrack.middle(world).x)
		var car := RaceCar.new(world, at, 0.0)
		car.laps = 7
		car.to_grid(place)
		assert_eq(car.laps, 0)
		for step in 200:
			car.drive(STEP, 1.0, 0.0)
		assert_eq(car.laps, 0, "driving off over the line is not a lap yet")


func test_the_quickest_wins_whoever_is_heard_first() -> void:
	var race := Race.new()
	assert_false(race.start(Race.WITH_WINNER, []) or race.start(7, [0]), "nobody to race, no such race")
	assert_true(race.start(Race.WITH_WINNER, [0, 2, 3]))
	assert_false(race.start(Race.FOR_FUN, [0]), "one at a time")
	var here := func(_slot): return true
	race.finish(2, 81.5)
	race.finish(0, 80.0)
	race.finish(2, 3.0)
	race.finish(1, 5.0)
	race.finish(3, NAN)
	assert_false(race.tick(0.1, here), "a moment of patience for slower Wi-Fi")
	assert_true(race.tick(Race.PATIENCE, here), "then there is something to tell")
	assert_eq(race.places(), PackedFloat32Array([0, 80.0, 2, 81.5]), "only the first word of each racer counts")
	assert_true(race.is_on(), "the third still drives")
	race.finish(3, 200.0)
	race.tick(Race.PATIENCE, here)
	assert_false(race.is_on())
	assert_eq(race.places().size(), 6, "everybody has a place")


func test_who_gets_out_does_not_hold_up_the_race() -> void:
	var race := Race.new()
	race.start(Race.FOR_FUN, [0, 1, 2])
	race.finish(1, 90.0)
	race.tick(1.0, func(slot): return slot == 0)
	assert_true(race.is_on(), "0 still drives")
	race.tick(1.0, func(_slot): return false)
	assert_false(race.is_on())
	assert_eq(race.places(), PackedFloat32Array([1, 90.0]), "who finished keeps the place")
	race.start(Race.WITH_WINNER, [0, 1])
	race.finish(0, 60.0)
	race.tick(Race.CLOSE_SECONDS + 1.0, func(_slot): return true)
	assert_false(race.is_on(), "somebody who only looks around does not block the next race for ever")
