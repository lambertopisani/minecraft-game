extends TestCase
## Minutes a day for each child, on all linked PCs together.

const DAY := "2026-12-24"
const A := "aaaaaaaa"
const B := "bbbbbbbb"


func test_thirty_minutes_on_two_pcs_together() -> void:
	var one := PlayTime.new()
	var two := PlayTime.new()
	one.played(A, 1200, DAY)
	assert_eq(one.left(DAY), -1, "no limit, unless a grown-up chooses one")
	one.set_limit(30, DAY)
	assert_eq(one.left(DAY), 600)
	assert_true(two.merge(one.to_array(), DAY))
	two.played(B, 540, DAY)
	assert_eq(two.left(DAY), 60, "another laptop does not start again")
	assert_true(one.merge(two.to_array(), DAY))
	assert_false(one.merge(two.to_array(), DAY), "and nothing counts twice")
	one.played(A, 100, DAY)
	assert_eq(one.left(DAY), 0)
	assert_eq(one.left("2026-12-25"), 1800, "tomorrow is a new day")


func test_a_new_limit_still_leaves_time_for_the_warning() -> void:
	var t := PlayTime.new()
	t.played(A, 3000, DAY)
	t.set_limit(30, DAY)
	assert_eq(t.left(DAY), PlayTime.WARNING)
	t.played(A, 120, DAY)
	t.set_limit(15, DAY)
	assert_eq(t.left(DAY), 0, "but not again and again")
	t.at_least(600, DAY)
	assert_eq(t.left(DAY), 600, "a grown-up gave ten minutes, counted from now")
	t.set_limit(0, DAY)
	assert_eq(t.left(DAY), -1)


func test_nonsense_and_other_days_change_nothing() -> void:
	var t := PlayTime.new()
	t.set_limit(30, DAY)
	var later := t.limit_when + 9
	for wrong in [null, [], [7, later, DAY, {}, 0], [30, 0, "2030-01-01", {A: 50}, 0], [30, 0, DAY, {"x": 50, A: -3, B: "9"}, -5], [30, 0, DAY, {A: 999999}, 999999]]:
		assert_false(t.merge(wrong, DAY), str(wrong))
	assert_eq(t.left(DAY), 1800)


func test_it_is_saved_and_a_new_player_is_no_way_around_it() -> void:
	var root := "user://test_time_%d" % Time.get_ticks_usec()
	var p := ProfileService.new(root)
	p.add("Leo", "face1")
	var leo := p.current_id
	p.set_limit(leo, 30)
	p.played(leo, 300)
	p.back_to_zero([leo])  # points only
	var again := ProfileService.new(root)
	assert_eq([again.time_of(leo).limit, again.time_of(leo).used(PlayTime.today())], [30, 300])
	again.add("Trick", "face2")
	assert_eq(again.time_of(again.current_id).limit, 30)
	var other := ProfileService.new(root + "b")
	assert_true(other.merge(again.to_message()))
	assert_eq(other.time_of(leo).left(PlayTime.today()), 1500)
	for folder in [root, root + "b"]:
		DirAccess.remove_absolute(folder + "/profiles.json")
		DirAccess.remove_absolute(folder)


class Quiet extends Node:
	var said := []
	func say(text: String) -> void: said.append(text)
	func spread() -> void: pass
	func get_out() -> void: pass


class PC extends Node:
	var profiles: ProfileService
	var _ready_to_play := true
	var visiting := false
	var smoke := false
	var voice := Quiet.new()
	var sharing := Quiet.new()
	var driving := Quiet.new()
	func _share_players() -> void: pass
	func freeze() -> void: pass
	func _close_panel() -> void: pass
	func _update_pause() -> void: pass


var _roots := []


func _pc(name := "") -> ParentDesk:
	var pc := PC.new()
	_roots.append("user://test_desk_%d_%d" % [Time.get_ticks_usec(), _roots.size()])
	pc.profiles = ProfileService.new(_roots[-1])
	if name != "":
		pc.profiles.add(name, "face1")
	return ParentDesk.new(pc)


## Plays until the time is up, or so many seconds. Returns how long that took.
func _play(desk: ParentDesk, seconds: float, busy := true) -> float:
	var t := 0.0
	while t < seconds and not desk._time_up:
		desk._last_input = Time.get_ticks_msec() - (0 if busy else ParentDesk.IDLE_MS + 1)
		desk._count_time(1.0 / 30.0)
		t += 1.0 / 30.0
	return t


func _clean(desks: Array) -> void:
	for desk in desks:
		for one in [desk.main.voice, desk.main.sharing, desk.main.driving, desk.main, desk]:
			one.free()
	for root in _roots:
		DirAccess.remove_absolute(root + "/profiles.json")
		DirAccess.remove_absolute(root)
	_roots.clear()


func test_fifteen_minutes_are_fifteen_minutes() -> void:
	var desk := _pc("Leo")
	var p: ProfileService = desk.main.profiles
	p.set_limit(p.current_id, 15)
	_play(desk, 1200, false)
	assert_eq(p.time_of(p.current_id).used(PlayTime.today()), 0, "nobody plays")
	_play(desk, 770)
	assert_eq(desk.main.voice.said.size(), 0)
	var rest := _play(desk, 300)
	assert_eq(desk.main.voice.said.size(), 2, "a warning, and the end")
	assert_true(absf(770 + rest - 900) < 2.0, "it took %f s" % (770 + rest))
	_clean([desk])


## The clock of the wall goes on while this child plays.
func _play_at(desk: ParentDesk, start: float, seconds: float) -> float:
	var t := [0.0]
	desk.clock = func(): return start + t[0]
	desk.zone = func(): return 0
	while t[0] < seconds and not desk._time_up:
		desk._last_input = Time.get_ticks_msec()
		desk._count_time(1.0)
		t[0] += 1.0
	return t[0]


func test_the_clock_wins_from_the_minutes() -> void:
	var desk := _pc("Leo")
	var p: ProfileService = desk.main.profiles
	var leo := p.current_id
	var monday := 1798416000.0
	p.set_limit(leo, 45)
	p.hours_of(leo).set_week([[[960, 1080]], [], [], [], [], [], [[600, 660]]])
	desk._playing = leo
	desk._rules_when = desk._rules()
	var played := _play_at(desk, monday + 17.0 * 3600 + 40 * 60, 3600)
	assert_true(absf(played - 1200) < 3.0, "from 17:40 to 18:00, not 45 minutes: %f s" % played)
	assert_eq(desk.main.voice.said.size(), 2, "with the warning")
	var words := Words.language
	Words.language = "en"
	assert_eq(desk._again(), "You can play again on Sunday at 10:00")
	Words.language = words
	desk._played = 0.0
	desk.more_time(10)
	var start: float = desk.clock.call()
	desk._count_time(0.0)
	assert_false(desk._time_up, "a grown-up gave ten minutes")
	played = _play_at(desk, start, 3600)
	assert_true(absf(played - 600) < 3.0, "%f s" % played)
	p.hours_of(leo).decide(PlayHours.midnight(start, 0), 0)
	desk._count_time(0.0)
	played = _play_at(desk, start + 601, 3600)
	assert_true(absf(played - 900) < 5.0, "all day is open, but 45 minutes are 45 minutes: %f s" % played)
	desk.more_time(5)
	desk._count_time(0.0)
	played = _play_at(desk, start + 1600, 3600)
	assert_true(absf(played - 300) < 3.0, "%f s" % played)
	_clean([desk])


func test_new_hours_give_the_whole_warning() -> void:
	var desk := _pc("Leo")
	var p: ProfileService = desk.main.profiles
	var monday := 1798416000.0
	_play_at(desk, monday + 12 * 3600, 60)
	p.hours_of(p.current_id).set_week([[[960, 1080]], [], [], [], [], [], []])
	var rest := _play_at(desk, monday + 12 * 3600 + 60, 600)
	assert_true(absf(rest - PlayTime.WARNING) < 3.0, "%f s" % rest)
	_clean([desk])


func test_a_limit_from_a_pc_that_is_behind_still_gives_the_whole_warning() -> void:
	var desk := _pc("Leo")
	var here: ProfileService = desk.main.profiles
	var parent := _pc()
	var there: ProfileService = parent.main.profiles
	_play(desk, 1000)
	there.merge(here.to_message())
	_play(desk, 110)
	there.set_limit(here.current_id, 15)
	here.merge(there.to_message())
	var rest := _play(desk, 300)
	assert_true(absf(rest - PlayTime.WARNING) < 2.0, "it took %f s" % rest)
	there.set_limit(here.current_id, 30)
	there.set_limit(here.current_id, 15)
	here.merge(there.to_message())
	desk._count_time(0.03)
	assert_true(desk._time_up, "but nothing for who has no time left")
	_clean([desk, parent])


func test_the_same_child_twice_becomes_one() -> void:
	var a := _pc("Leo")
	var b := _pc("leo")  # a new Windows account, before it was linked
	var one: ProfileService = a.main.profiles
	var two: ProfileService = b.main.profiles
	var leo := one.current_id
	var again := two.current_id
	one.set_limit(leo, 30)
	one.played(leo, 1200)
	one.earn(leo, 50)
	two.played(again, 120)
	two.earn(again, 7)
	assert_eq(one.twins(), [])
	one.merge(two.to_message())
	two.merge(one.to_message())
	assert_eq(one.twins().size(), 2)
	assert_eq(two.with_name("LEO").size(), 2)
	one.join(leo, again)
	two.merge(one.to_message())
	one.merge(two.to_message())
	for p in [one, two, ProfileService.new(_roots[1])]:
		assert_eq(p.players.size(), 1)
		assert_eq(p.current_id, leo, "whoever plays goes on as the one who is left")
		assert_eq(p.name_of(again), "Leo", "also as the maker of an island")
		assert_eq(p.points_of(leo), 57)
		assert_eq([p.time_of(leo).limit, p.time_of(leo).used(PlayTime.today())], [30, 1320])
	assert_false(two.merge(one.to_message()), "nothing counts twice")
	_clean([a, b])


func test_joined_on_two_pcs_at_once_keeps_the_child() -> void:
	var a := _pc("Leo")
	var b := _pc("Leo")
	var one: ProfileService = a.main.profiles
	var two: ProfileService = b.main.profiles
	one.earn(one.current_id, 5)
	two.earn(two.current_id, 9)
	var from_one := one.to_message()
	one.merge(two.to_message())
	two.merge(from_one)
	two.earn(one.current_id, 20)  # so each PC keeps another one
	one.join(one.players[0]["id"], one.players[1]["id"])
	two.join(two.players[0]["id"], two.players[1]["id"])
	for i in 3:
		one.merge(two.to_message())
		two.merge(one.to_message())
	for p in [one, two]:
		assert_true(p.players.size() >= 1, "never both gone")
	assert_eq(one.players.map(func(p): return p["id"]).size(), two.players.size())
	_clean([a, b])


func test_two_baskets_become_one() -> void:
	var root := "user://test_baskets_%d" % Time.get_ticks_usec()
	var baskets := BasketService.new(root)
	for id in ["a", "b"]:
		var basket := Basket.new()
		basket.add(Blocks.PLANKS, 5)
		baskets.keep(id, id == "b", basket, ["a", "b"])
	baskets.joined["b"] = "a"
	baskets.keep("c", false, Basket.new(), ["a", "c"])
	assert_eq(baskets.basket_of("a").count(Blocks.PLANKS), 10)
	assert_eq(BasketService.new(root).basket_of("a").count(Blocks.PLANKS), 10, "once")
	assert_true(baskets.is_on("a"))
	DirAccess.remove_absolute(root + "/baskets.json")
	DirAccess.remove_absolute(root)
