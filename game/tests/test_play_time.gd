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
	t.give_more(DAY)
	assert_eq(t.left(DAY), PlayTime.MORE)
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
