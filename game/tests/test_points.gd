extends TestCase
## What things are worth, and that points survive any order of PCs meeting.

var root := "user://test_points_%d" % randi()


func _pc(name: String) -> ProfileService:
	return ProfileService.new(root + name)


func _finish(names: Array) -> void:
	for name in names:
		DirAccess.remove_absolute(root + name + "/profiles.json")
		DirAccess.remove_absolute(root + name)


func test_levels_and_repeats() -> void:
	var castle := Challenges.get_one("build_castle")
	assert_eq(Points.for_challenge(castle, "little", false), 30)
	assert_eq(Points.for_challenge(castle, "big", false), 20)
	assert_eq(Points.for_challenge(castle, "little", true), 15, "again gives half")
	assert_eq(Points.for_challenge(Challenges.get_one("paint_heart"), "little", false), 10)
	assert_eq(Points.for_challenge(Challenges.get_one("build_boat"), "little", false), 20)
	assert_eq([Points.for_race(false), Points.for_race(true)], [10, 15])
	for id in Challenges.all():
		var c := Challenges.get_one(id)
		assert_true(Points.level(c, "little") >= Points.level(c, "big"), id + ": never less for the younger child")
	for wrong in [null, 0.0, 4.0, 1.5, {"little": 1.0}, {"little": 1.0, "big": 9.0}]:
		var c := castle.duplicate()
		c["level"] = wrong
		assert_true(Challenges.problem(c).contains("level"), str(wrong))


func test_cups() -> void:
	var at := [0, 49, 50, 149, 150, 299, 300, 599, 600, 900]
	assert_eq(at.map(Points.cups), [0, 0, 1, 1, 2, 2, 3, 3, 4, 5])
	assert_eq(at.map(func(p): return Points.cup(Points.cups(p))),
		["", "", "bronze", "bronze", "silver", "silver", "gold", "gold", "gold", "gold"])
	assert_eq([299, 300, 600].map(Points.gold_cups), [0, 1, 2])


func test_earning_and_keeping() -> void:
	var a := _pc("a")
	a.add("Leo", "face1")
	var leo := a.current_id
	assert_eq(a.finish_challenge(leo, "paint_heart"), 10)
	assert_eq(a.finish_challenge(leo, "build_boat"), 20)
	assert_eq(a.earn(leo, Points.for_race(false)), 10)
	assert_eq(a.points_of(leo), 40)
	assert_eq(a.finish_challenge(leo, "paint_heart", "2026-12-23"), 5, "again")
	assert_eq(a.finish_challenge(leo, "paint_heart", "2026-12-23"), 0, "but only once a day")
	assert_eq(a.finish_challenge(leo, "no_such_thing"), 0)
	assert_eq(a.finish_challenge("nobody", "paint_heart"), 0)
	a.set_age(leo, "big")
	assert_eq(a.points_of(leo), 45, "another age takes nothing away")
	var again := _pc("a")
	assert_eq(again.points_of(leo), 45, "still there after a restart")
	assert_eq(again.pc, a.pc)
	assert_eq(again.finish_challenge(leo, "paint_heart", "2026-12-23"), 0, "also after a restart")
	assert_eq(again.finish_challenge(leo, "paint_heart", "2026-12-24"), 5, "tomorrow again")
	var stars := again.stars_of(leo)
	stars.sort()
	assert_eq(stars, ["build_boat", "paint_heart"])
	_finish(["a"])


func test_playing_gives_points_up_to_a_limit() -> void:
	var a := _pc("a")
	a.add("Leo", "face1")
	var leo := a.current_id
	for i in 9:
		assert_eq(a.play_minute(leo, "2026-12-23"), 0)
	a = _pc("a")
	assert_eq(a.play_minute(leo, "2026-12-23"), 10, "ten minutes, also with a restart in between")
	for i in 90:
		a.play_minute(leo, "2026-12-23")
	assert_eq(a.points_of(leo), Points.PLAY_MOST)
	for i in 10:
		a.play_minute(leo, "2026-12-24")
	assert_eq(a.points_of(leo), Points.PLAY_MOST + 10, "a new day")
	_finish(["a"])


func test_stars_from_before_count() -> void:
	DirAccess.make_dir_recursive_absolute(root + "a")
	var f := FileAccess.open(root + "a/profiles.json", FileAccess.WRITE)
	f.store_string('{"players": [{"id": "0123456789abcdef", "name": "Mia", "age": "little", "stars": ["paint_heart", "build_castle", "gone", 7]}], "current": "0123456789abcdef"}')
	f.close()
	var a := _pc("a")
	assert_eq(a.points_of("0123456789abcdef"), 40)
	assert_eq(a.stars_of("0123456789abcdef").size(), 2)
	a.back_to_zero(["0123456789abcdef"])
	assert_eq(_pc("a").points_of("0123456789abcdef"), 0, "and do not come back after a reset")
	_finish(["a"])


func test_points_of_two_pcs_add_up() -> void:
	var a := _pc("a")
	a.add("Leo", "face1")
	var leo := a.current_id
	a.earn(leo, 10)
	var b := _pc("b")
	b.merge(a.to_message())
	assert_eq(b.points_of(leo), 10)
	# Apart from each other: both do the heart, each also something else.
	a.finish_challenge(leo, "paint_heart")
	a.earn(leo, 15)
	b.finish_challenge(leo, "paint_heart")
	b.earn(leo, 10)
	assert_true(a.merge(b.to_message()))
	assert_true(b.merge(a.to_message()))
	assert_eq([a.points_of(leo), b.points_of(leo)], [45, 45], "10 + 15 + 10, and the heart once")
	assert_false(a.merge(b.to_message()), "no news the second time")
	_finish(["a", "b"])


func test_back_to_zero_reaches_every_pc() -> void:
	var a := _pc("a")
	a.add("Leo", "face1")
	var leo := a.current_id
	a.add("Anna", "face2")
	var anna := a.current_id
	for id in [leo, anna]:
		a.finish_challenge(id, "build_boat")
		a.earn(id, 10)
	var b := _pc("b")
	b.merge(a.to_message())
	var c := _pc("c")
	c.merge(a.to_message())
	var old := b.to_message()
	a.back_to_zero([leo])
	assert_eq([a.points_of(leo), a.points_of(anna)], [0, 30], "only this child")
	assert_true(a.stars_of(leo).is_empty())
	assert_false(a.merge(old), "the other PC does not bring the old points back")
	assert_eq(a.points_of(leo), 0)
	assert_true(b.merge(a.to_message()))
	assert_eq([b.points_of(leo), b.points_of(anna)], [0, 30], "gone there too")
	assert_true(c.merge(b.to_message()), "and it travels on")
	assert_eq(c.points_of(leo), 0)
	assert_eq(a.finish_challenge(leo, "build_boat"), 20, "a new start: full points again")
	b.merge(a.to_message())
	assert_eq(b.points_of(leo), 20)
	a.back_to_zero([leo, anna])
	b.merge(a.to_message())
	assert_eq([b.points_of(leo), b.points_of(anna)], [0, 0], "twice in the same second, and everybody")
	assert_eq(_pc("b").points_of(anna), 0, "kept after a restart")
	_finish(["a", "b", "c"])


func test_nonsense_from_elsewhere() -> void:
	var a := _pc("a")
	a.add("Leo", "face1")
	var leo := a.current_id
	var m := a.to_message()
	m[0][8] = {"../x": 10, "paint_heart": 9999, "paint_fish": -5, 3: 3, "paint_star": "x"}
	m[0][9] = {"zz": 5, "0123abcd": -1, "0123abce": NAN, "0123abcf": 1 << 40}
	assert_false(a.merge(m))
	assert_eq(a.points_of(leo), 0)
	m[0][9] = {}
	for i in 100:
		m[0][9]["%08x" % i] = 1
	a.merge(m)
	assert_eq(a.points_of(leo), ProfileService.MAX_PCS)
	_finish(["a"])


func test_the_longest_list_fits_in_a_message() -> void:
	var a := _pc("a")
	for i in ProfileService.MAX_PLAYERS:
		a.add("ああああああああああああ", ProfileService.PHOTO, "0123456789abcdef0123456789abcdef")
	for p in a.players:
		for i in ProfileService.MAX_STARS:
			p["earned"]["x".repeat(28) + "%04d" % i] = 30
		for i in ProfileService.MAX_PCS:
			p["more"]["%08x" % i] = ProfileService.MAX_POINTS
	for i in ProfileService.REMOVED_TO_KEEP + 5:
		a._forget("%016x" % i, i)
	assert_eq(a.players.size(), ProfileService.MAX_PLAYERS)
	assert_true(NetProtocol.encode(["players", a.to_message()]).size() <= NetProtocol.MAX_PHOTO_MESSAGE)
	_finish(["a"])
