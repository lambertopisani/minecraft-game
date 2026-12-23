extends TestCase
## The challenges: every file is correct and can be done, and each kind of goal counts well.

var world: VoxelWorld


func before_each() -> void:
	world = VoxelWorld.new(4, 4)
	for x in 64:
		for z in 64:
			world.set_block_raw(x, 10, z, Blocks.GRASS)


func _run(goal: Dictionary) -> ChallengeRun:
	var c = JSON.parse_string(JSON.stringify({"age": ["little"], "order": 1, "area": "maths", "say": {"en": "a", "es": "b"}, "goal": goal}))
	c["id"] = "test"
	assert_eq(Challenges._goal_problem(c["goal"], false), "")
	return ChallengeRun.new(c, world)


func _put(run: ChallengeRun, pos: Vector3i, block: int, by_me := true) -> void:
	world.set_block(pos, block)
	run.on_block(pos, block, by_me)


func test_every_file_is_correct() -> void:
	var files := Array(DirAccess.get_files_at(Challenges.FOLDER)).filter(func(f): return f.ends_with(".json"))
	assert_true(files.size() > 20, "the files are there")
	for f in files:
		assert_eq(Challenges.problem(JSON.parse_string(FileAccess.get_file_as_string(Challenges.FOLDER + "/" + f))), "", f)
	for age in ProfileService.AGES:
		var all := Challenges.for_age(age)
		for area in Challenges.AREAS:
			assert_true(all.any(func(c): return c["area"] == area), "%s has something for %s" % [age, area])


func test_a_wrong_file_is_explained() -> void:
	var good: Dictionary = Challenges.get_one("three_red").duplicate(true)
	assert_eq(Challenges.problem(good), "")
	assert_ne(Challenges.problem(null), "")
	good["goal"]["blocks"] = {"rde": 3.0}
	assert_eq(Challenges.problem(good), "there is no block called rde")
	good["goal"] = {"type": "tower", "height": "5"}
	assert_ne(Challenges.problem(good), "")
	good["goal"] = {"type": "robot", "map": ["..F"], "facing": "up", "cards": ["up"]}
	assert_ne(Challenges.problem(good), "", "no robot on the map")


func test_every_robot_puzzle_can_be_solved() -> void:
	for id in Challenges.all():
		var c := Challenges.get_one(id)
		if c["goal"]["type"] != "robot":
			continue
		var g: Dictionary = c["goal"]
		assert_true(c.has("solution") and c["solution"].size() <= g.get("slots", Robot.MAX_SLOTS), id + " has a solution that fits")
		var used: Array = c["solution"] + c.get("loop", [])
		assert_true(used.all(func(card): return g["cards"].has(card)), id + " only uses its own cards")
		assert_true(c.get("loop", []).size() <= Robot.MAX_LOOP_SLOTS and int(c.get("times", 2)) in range(2, Robot.MAX_TIMES + 1), id)
		var mat := RobotMat.new(g["map"])
		var robot := Robot.new(mat, mat.start, Robot.SIDES.find(g["facing"]))
		assert_false(mat.solved(robot.pos), id + " is not solved at the start")
		var ok := true
		for s in Robot.unroll(c["solution"], c.get("loop", []), int(c.get("times", 0))):
			ok = ok and robot.do(s["card"])
		assert_true(ok and mat.solved(robot.pos), id + " can be solved")


func test_every_model_and_picture_can_be_finished() -> void:
	for id in Challenges.all():
		var c := Challenges.get_one(id)
		if not c["goal"]["type"] in ["build", "paint"] or c["goal"].has("canvas"):
			continue
		var island := VoxelWorld.new(4, 4)
		var run := ChallengeRun.new(c, island)
		run.anchor = Vector3i(20, 12, 20)
		if c["goal"]["type"] == "paint":
			assert_true(WorldCommands.new(island).put_canvas(run.anchor, Challenges.canvas_size(c["goal"])), id)
		run.check()
		assert_eq(run.progress, 0, id)
		var turns := 0
		while not run.done() and turns < 300:
			turns += 1
			var p: Vector3i = run.todo().keys()[0]
			var block: int = run.todo()[p]
			island.set_block(p, block)
			run.on_block(p, block, true)
		assert_true(run.done() and run.todo().is_empty(), id + " can be finished")
		var size := run.box().size
		assert_true(size.x <= 12 and size.y <= 12 and size.z <= 12, id + " fits on the screen")


func test_counting_blocks() -> void:
	var run := _run({"type": "place", "blocks": {"red": 2, "blue": 1}})
	_put(run, Vector3i(5, 11, 5), Blocks.RED)
	_put(run, Vector3i(6, 11, 5), Blocks.RED)
	_put(run, Vector3i(7, 11, 5), Blocks.RED)
	assert_eq(run.progress, 2, "a third red one does not count as blue")
	_put(run, Vector3i(8, 11, 5), Blocks.BLUE, false)
	assert_eq(run.progress, 2, "somebody else's block")
	_put(run, Vector3i(9, 11, 5), Blocks.BLUE)
	assert_true(run.done())
	_put(run, Vector3i(9, 11, 5), Blocks.AIR, false)
	assert_false(run.done(), "taken away again")


func test_tower() -> void:
	var run := _run({"type": "tower", "height": 4})
	for y in [11, 12, 14]:
		_put(run, Vector3i(5, y, 5), Blocks.STONE)
	assert_eq(run.progress, 2)
	_put(run, Vector3i(5, 13, 5), Blocks.STONE)
	assert_true(run.done())
	assert_eq(run.best["foot"], Vector3i(5, 11, 5))


func test_pattern_in_any_direction() -> void:
	for way in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 1, 0)]:
		var run := _run({"type": "pattern", "row": ["red", "yellow"], "times": 2})
		for i in 4:
			assert_eq(run.progress, i)
			_put(run, Vector3i(30, 20, 30) + way * i, [Blocks.RED, Blocks.YELLOW][i % 2])
		assert_true(run.done(), str(way))


func test_bridge_needs_water_below() -> void:
	for x in range(10, 20):
		world.set_block(Vector3i(x, 10, 8), Blocks.WATER)
	var run := _run({"type": "bridge", "length": 4})
	for x in range(20, 25):
		_put(run, Vector3i(x, 11, 8), Blocks.PLANKS)
	assert_eq(run.progress, 0, "on land")
	for x in range(12, 16):
		_put(run, Vector3i(x, 12, 8), Blocks.PLANKS)
	assert_true(run.done())


func test_fence_around_a_garden() -> void:
	for turned in [false, true]:
		var run := _run({"type": "fence", "inside": [2, 3]})
		var w := 3 if turned else 2
		var d := 2 if turned else 3
		for x in range(-1, w + 1):
			for z in range(-1, d + 1):
				var side := int(x in [-1, w]) + int(z in [-1, d])
				if side == 1:
					assert_false(run.done())
					_put(run, Vector3i(30 + x, 11 + absi(x) % 2, 30 + z), Blocks.LOG)
		assert_true(run.done(), "without corners, and on a slope")
		assert_eq(run.best["garden"].size(), 6)
		_put(run, Vector3i(30, 11, 30), Blocks.LOG)
		assert_false(run.done(), "something stands in the garden")


func test_animals() -> void:
	var run := _run({"type": "pet", "kinds": 2})
	run.on_pet(Animals.SHEEP)
	run.on_pet(Animals.SHEEP)
	assert_eq(run.progress, 1)
	run.on_pet(Animals.DUCK)
	assert_true(run.done())
	run = _run({"type": "bring", "animal": "rabbit"})
	var rabbit := Vector3(32, 11, 32)
	run.choose_place(Vector3(30, 11, 30), [[Animals.RABBIT, rabbit]])
	var flower := Vector3(run.anchor) + Vector3(0.5, 0, 0.5)
	assert_true(flower.distance_to(rabbit) > 6.0, "it has to walk")
	run.look([[Animals.RABBIT, flower]], [])
	assert_eq(run.progress, 0, "nobody petted it")
	run.on_pet(Animals.RABBIT)
	run.look([[Animals.SHEEP, flower], [Animals.RABBIT, rabbit]], [])
	assert_eq(run.progress, 1)
	run.look([[Animals.RABBIT, flower]], [])
	assert_true(run.done())


func test_two_circles_need_two_people() -> void:
	var run := ChallengeRun.new(Challenges.get_one("two_circles"), world)
	run.choose_place(Vector3(32, 11, 32), [])
	run.look([], [run.plate(0), run.plate(0)])
	assert_eq(run.progress, 1)
	run.look([], [run.plate(1), run.plate(0)])
	assert_true(run.done())


func test_a_model_goes_layer_by_layer_in_any_colour() -> void:
	var run := _run({"type": "build", "colours": {"R": "red"}, "layers": [["RR"], [".R"]]})
	run.anchor = Vector3i(30, 11, 30)
	run.check()
	assert_eq([run.step, run.steps, run.todo().size()], [1, 2, 2])
	var hit := run.aim(Vector3(30.5, 11.5, 35), Vector3(0, 0, -1))
	assert_eq([hit["pos"], hit["paint"]], [Vector3i(30, 11, 30), false], "aim straight at a see-through block")
	_put(run, Vector3i(30, 11, 30), Blocks.BLUE)
	_put(run, Vector3i(31, 11, 30), Blocks.WATER)
	assert_eq(run.progress, 1, "water has no shape")
	world.set_block(Vector3i(31, 11, 30), Blocks.AIR)
	_put(run, Vector3i(31, 11, 30), Blocks.GREEN, false)
	assert_eq(run.step, 2, "a friend may help")
	_put(run, Vector3i(31, 12, 30), Blocks.STONE)
	assert_true(run.done())


func test_follow_the_leader_copies_the_colours() -> void:
	var run := _run({"type": "build", "colours": {"R": "red", "S": "stone"}, "layers": [["RS"]]})
	run.anchor = Vector3i(30, 11, 30)
	run.free = false
	_put(run, Vector3i(30, 11, 30), Blocks.BLUE)
	_put(run, Vector3i(31, 11, 30), Blocks.BLUE)
	assert_eq(run.progress, 0, "the shape is there, but not the colours")
	assert_true(run.aim(Vector3(30.5, 11.5, 35), Vector3(0, 0, -1))["paint"], "it can be painted")
	assert_true(run.aim(Vector3(31.5, 11.5, 35), Vector3(0, 0, -1)).is_empty(), "stone is no paint, so take it away")
	run.free = true
	run.check()
	assert_true(run.done(), "with free colours it is ready")


func test_painting_in_free_colours_or_copying() -> void:
	var run := _run({"type": "paint", "colours": {"R": "red"}, "picture": ["R."]})
	run.anchor = Vector3i(30, 11, 30)
	WorldCommands.new(world).put_canvas(run.anchor, Vector2i(2, 1))
	run.check()
	assert_eq([run.progress, run.total], [0, 1])
	_put(run, run.anchor, Blocks.GREEN)
	assert_true(run.done(), "any colour")
	run.free = false
	run.check()
	assert_false(run.done(), "copying asks for red")
	_put(run, run.anchor, Blocks.RED)
	assert_true(run.done())


func test_every_child_gets_all_pictures_and_models() -> void:
	for page in ["paint", "build"]:
		var little := Challenges.on_page(page, "little")
		assert_eq(little, Challenges.on_page(page, "big"))
		assert_true(little.size() >= 14, page)
	for name in ["plane", "submarine", "control_tower", "runway", "helicopter", "rocket", "boat", "train",
			"truck", "castle", "bridge", "robot", "race_car"]:
		assert_false(Challenges.get_one("build_" + name).is_empty(), name)
		assert_false(Challenges.get_one("paint_" + name).is_empty(), name)


func test_one_builds_and_one_paints() -> void:
	var c := Challenges.get_one("plane_together")
	var builder := ChallengeRun.new(c, world)
	var painter := ChallengeRun.new(c, world)
	for run in [builder, painter]:
		run.anchor = Vector3i(20, 12, 20)
		run.players = 2
	painter.rank = 1
	builder.check()
	painter.check()
	assert_true(painter.todo().is_empty(), "nothing to paint yet")
	var p: Vector3i = builder.todo().keys()[0]
	world.set_block(p, Blocks.STONE)
	builder.check()
	painter.check()
	assert_false(builder.todo().has(p))
	assert_true(painter.todo().has(p), "now the painter can go")
	assert_eq(painter.progress, 1)
	painter.players = 1
	painter.rank = 0
	painter.check()
	assert_true(painter.todo().size() > 1, "alone, one player does both")


func test_painting_rules() -> void:
	var commands := WorldCommands.new(world)
	var corner := Vector3i(20, 11, 20)
	assert_true(commands.put_canvas(corner, Vector2i(3, 2)))
	assert_false(commands.put_canvas(corner, Vector2i(3, 2)), "something is there")
	assert_false(commands.put_canvas(corner, Vector2i(200, 2)), "too large")
	assert_false(commands.can_undo(), "the wall is not in Undo")
	assert_true(commands.apply(WorldCommands.paint(corner, Blocks.RED)))
	assert_false(commands.apply(WorldCommands.paint(corner, Blocks.STONE)), "not a colour")
	assert_false(commands.apply(WorldCommands.paint(corner + Vector3i(0, 5, 0), Blocks.RED)), "nothing to paint")
	commands.undo()
	assert_eq(world.get_block(corner), Blocks.WHITE)
	world.set_block(corner, Blocks.LOG)
	commands.take_canvas(corner, Vector2i(3, 2))
	assert_eq(world.get_block(corner + Vector3i(1, 0, 0)), Blocks.WHITE, "a build is never taken away")
	world.set_block(corner, Blocks.BLUE)
	commands.take_canvas(corner, Vector2i(3, 2))
	assert_eq(world.get_block(corner), Blocks.AIR)


func test_a_challenge_goes_on_after_saving() -> void:
	var run := ChallengeRun.new(Challenges.get_one("tower_five"), world)
	for y in 3:
		_put(run, Vector3i(5, 11 + y, 5), Blocks.RED)
	var saved = JSON.parse_string(JSON.stringify(run.to_dict()))
	world.set_block(Vector3i(5, 13, 5), Blocks.AIR)
	var again := ChallengeRun.from_dict(saved, world)
	assert_eq(again.progress, 2)
	assert_eq(ChallengeRun.from_dict({"id": "gone"}, world), null)
	assert_eq(ChallengeRun.from_dict("nonsense", world), null)


func test_a_good_place_on_a_real_island() -> void:
	var island := VoxelWorld.new(16, 16)
	TerrainGen.generate(island, 12345)
	var start := Vector3(128.5, island.surface_y(128, 128) + 1.0, 128.5)
	for id in Challenges.all():
		var run := ChallengeRun.new(Challenges.get_one(id), island)
		var t := Time.get_ticks_msec()
		run.choose_place(start, [])
		assert_true(Time.get_ticks_msec() - t < 1500, "%s finds a place quickly: %d ms" % [id, Time.get_ticks_msec() - t])
		if run.box().has_volume():
			var last := Vector3i(run.box().end) - Vector3i.ONE
			assert_true(island.in_bounds(run.anchor) and island.in_bounds(last), id + " is on the island")
			assert_true(run.missing().size() > 0 or run.is_free_canvas(), id + " starts empty")
			assert_true(Vector3(run.anchor).distance_to(start) < 60.0, id + " is near the player")
	assert_eq(island.get_block(ChallengeRun.nearest_water(island, start)), Blocks.WATER)


func test_robot_on_the_island() -> void:
	var commands := WorldCommands.new(world)
	var place := func(p): return commands.apply(WorldCommands.place(p, Blocks.PLANKS))
	var robot := Robot.new(RobotIsland.new(world, Vector3i(30, 11, 30), place), Vector3i(30, 11, 28), 0)
	for s in Robot.unroll(["loop"], ["forward", "block"], 3):
		robot.do(s["card"])
	assert_eq([world.get_block(Vector3i(30, 11, 25)), world.get_block(Vector3i(30, 11, 27))], [Blocks.PLANKS, Blocks.PLANKS], "a wall of three")
	for i in 12:
		robot.do("forward")
	assert_eq(robot.pos, Vector3i(30, 11, 30 - RobotIsland.LEASH), "it stays near the player")
	assert_true(robot.wall_ahead())
	robot.do("wall_turn")
	assert_eq(robot.side, 1)
	commands.undo()
	assert_eq(world.get_block(Vector3i(30, 11, 25)), Blocks.AIR, "Undo takes its blocks back")


func test_an_island_without_animals_has_no_animal_challenges() -> void:
	for age in ProfileService.AGES:
		var all := Challenges.on_page("more", age)
		var calm := Challenges.on_page("more", age, false)
		assert_true(calm.size() < all.size() and calm.size() > 5, age)
		assert_false(calm.any(func(c): return c["goal"]["type"] in ["pet", "bring"]), age)
