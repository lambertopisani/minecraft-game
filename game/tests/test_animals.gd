extends TestCase
## The animals: settling in, strolling, sleeping, following, and saving.

const DAY := 1.0
const NIGHT := 0.0

var world: VoxelWorld


func before_each() -> void:
	world = VoxelWorld.new(4, 4)
	for x in 64:
		for z in 64:
			world.set_block_raw(x, 10, z, Blocks.GRASS)


func _herd(kind := Animals.SHEEP, at := Vector3(32.5, 11, 32.5)) -> AnimalHerd:
	var h := AnimalHerd.new(world, 5)
	h.add(kind, at)
	return h


func _run(h: AnimalHerd, seconds: float, daylight := DAY) -> void:
	for i in int(seconds / AnimalHerd.STEP):
		h.tick(AnimalHerd.STEP + 0.00001, daylight)


func test_every_new_island_gets_its_animals_and_they_stay_safe() -> void:
	for landscape in Landscapes.ALL.filter(func(l): return not Landscapes.is_calm(l)):
		_live_on(landscape)


func _live_on(landscape: String) -> void:
	var island := VoxelWorld.new(16, 16)
	TerrainGen.generate(island, 12345, landscape)
	var start := Vector3(128.5, island.surface_y(128, 128) + 1.0, 128.5)
	var h := AnimalHerd.new(island, 3)
	h.populate(start, landscape)
	var living: Dictionary = Landscapes.DEFS[landscape]["animals"]
	for kind in living:
		assert_true(h.animals.any(func(a): return a["kind"] == kind), "%s has a %s" % [landscape, Animals.display_name(kind)])
	assert_eq(h.animals.size(), living.values().reduce(func(a, b): return a + b), landscape)
	assert_true(h.animals[0]["pos"].distance_to(start) < 30.0, "one near the start: " + landscape)
	var first := h.to_list()
	var t := Time.get_ticks_usec()
	_run(h, 120.0)
	var per_step := (Time.get_ticks_usec() - t) / (120.0 / AnimalHerd.STEP)
	assert_true(per_step < 5000.0, "quick enough for the old laptop: %d us" % per_step)
	assert_ne(h.to_list(), first, "they move")
	for a in h.animals:
		var p: Vector3 = a["pos"]
		var name := landscape + ": " + Animals.display_name(a["kind"])
		assert_true(island.in_bounds(Vector3i(p.floor())), name + " is on the island")
		assert_false(island.blocks_player(floori(p.x), floori(p.y + 0.1), floori(p.z)), name + " is not inside a block")
		if not Animals.KINDS[a["kind"]]["swims"]:
			assert_false(h._in_water(p), name + " stays dry")
		assert_true(AnimalHerd._flat(p - a["home"]).length() < 25.0, name + " stays near home")


## The challenges with animals work on every island.
func test_every_landscape_has_six_kinds_with_a_rabbit_and_a_duck() -> void:
	for landscape in Landscapes.ALL:
		if Landscapes.is_calm(landscape):
			assert_eq(Landscapes.DEFS[landscape]["animals"], {}, "nobody lives on a calm island")
			continue
		var living: Dictionary = Landscapes.DEFS[landscape]["animals"]
		assert_eq(living.size(), 6, landscape)
		assert_true(living.has(Animals.RABBIT) and living.has(Animals.DUCK), landscape)


func test_they_sleep_at_night_and_wake_up() -> void:
	var h := _herd()
	_run(h, 2.0, NIGHT)
	assert_eq(h.animals[0]["doing"], AnimalHerd.SLEEPING)
	var bed: Vector3 = h.animals[0]["pos"]
	_run(h, 30.0, NIGHT)
	assert_eq(h.animals[0]["pos"], bed, "sleeps in one place")
	_run(h, 1.0)
	assert_ne(h.animals[0]["doing"], AnimalHerd.SLEEPING)


func test_a_petted_animal_follows_and_stays_there() -> void:
	var h := _herd()
	var friend := Vector3(50.5, 11, 32.5)
	h.player_at = func(slot): return friend if slot == 2 else null
	h.pet(0, 2)
	_run(h, 10.0, NIGHT)
	var a := h.animals[0]
	assert_true(AnimalHerd._flat(a["pos"] - friend).length() < 3.0, "comes along, even at night")
	_run(h, AnimalHerd.FOLLOW_SECONDS)
	assert_true(a["home"].distance_to(friend) < 6.0, "its home is here now")
	h.pet(0, 4)  # nobody sits there
	_run(h, 1.0)
	assert_eq(a["follow"], 0.0, "does not wait for somebody who left")


func test_it_climbs_steps_but_not_walls() -> void:
	for z in 64:
		world.set_block_raw(40, 11, z, Blocks.STONE)
		world.set_block_raw(46, 11, z, Blocks.STONE)
		world.set_block_raw(46, 12, z, Blocks.STONE)
	var h := _herd()
	h.player_at = func(slot): return Vector3(50.5, 11, 32.5) if slot == 0 else null
	h.pet(0, 0)
	_run(h, 15.0)
	var x: float = h.animals[0]["pos"].x
	assert_true(x > 41.0 and x < 46.0, "over one block, not over two: %f" % x)


func test_a_block_on_an_animal_does_not_bury_it() -> void:
	var h := _herd()
	world.set_block(Vector3i(32, 11, 32), Blocks.RED)
	world.set_block(Vector3i(32, 12, 32), Blocks.RED)
	h.tick(AnimalHerd.STEP + 0.001, NIGHT)
	assert_true(h.animals[0]["pos"].y >= 13.0, "stands on top")


func test_it_swims_back_to_land() -> void:
	for x in range(20, 45):
		for z in range(20, 45):
			for y in range(7, 11):
				world.set_block_raw(x, y, z, Blocks.WATER)
	var h := _herd(Animals.PIG, Vector3(32.5, 9, 32.5))
	h.animals[0]["home"] = Vector3(50, 11, 32)
	_run(h, 40.0)
	assert_false(h._in_water(h.animals[0]["pos"]), "is back on land")
	assert_true(h.animals[0]["pos"].y >= 10.9)


func test_saved_with_the_island() -> void:
	var h := _herd(Animals.COW)
	h.add(Animals.DUCK, Vector3(5, 11, 5), 1.0)
	var again := AnimalHerd.new(world)
	again.from_list(JSON.parse_string(JSON.stringify(h.to_list())))
	assert_eq(again.state(), h.state())
	again.from_list([null, [], [99, 1, 11, 1, 0], [0, 1, 11, 1], [0, -5, 11, 1, 0], ["0", 1, 11, 1, 0], [1, 3, 11, 3, 0]])
	assert_eq(again.animals.size(), 1, "skips what is not an animal")


func test_every_animal_can_be_drawn_and_aimed_at() -> void:
	var h := AnimalHerd.new(world, 1)
	for kind in Animals.KINDS.size():
		h.add(kind, Vector3(3 + kind * 5, 11, 20))
	var field := AnimalField.new()
	field.show_state(h.state())
	assert_eq(AnimalView.LOOKS.size(), Animals.KINDS.size())
	assert_eq(field.views.size(), Animals.KINDS.size())
	assert_eq(field.aimed_at(Vector3(13, 11.4, 25), Vector3.FORWARD, 6.0), 2)
	assert_eq(field.aimed_at(Vector3(13, 11.4, 25), Vector3.FORWARD, 2.0), -1, "too far")
	assert_eq(field.aimed_at(Vector3(13, 11.4, 25), Vector3.UP, 6.0), -1)
	h.animals.resize(2)
	h.animals[1]["kind"] = Animals.PIG  # a visit to another island
	field.show_state(h.state())
	assert_eq(field.views.map(func(v): return v.kind), [Animals.SHEEP, Animals.PIG])
	field.free()


func test_on_a_stroll_they_stay_off_the_road() -> void:
	for x in range(34, 64):
		for z in 64:
			world.set_block_raw(x, 10, z, Blocks.ROAD)
	var h := _herd()
	for i in 60:
		_run(h, 2.0)
		assert_true(h.animals[0]["pos"].x < 34.5, "on the grass: %s" % h.animals[0]["pos"])
	h.animals[0]["pos"] = Vector3(40.5, 11, 32.5)  # it followed somebody
	h.animals[0]["walking"] = false
	_run(h, 60.0)
	assert_true(h.animals[0]["pos"].x < 38.0, "and it can walk home")


func test_animals_run_out_of_the_way_of_a_race_car() -> void:
	var h := _herd()
	var car := [Vector3(32.8, 11, 38)]
	h.cars_at = func(): return car
	for i in 60:
		h.tick(AnimalHerd.STEP + 0.00001, DAY)
		car[0].z -= 0.4
		assert_true(AnimalHerd._flat(h.animals[0]["pos"] - car[0]).length() > 0.9, "never under the car")
