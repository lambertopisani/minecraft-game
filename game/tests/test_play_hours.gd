extends TestCase
## At what times a child may play: the week, and what a grown-up decides for now.

const MONDAY := 1798416000.0  # 2026-12-28, 0:00 UTC
const HOUR := 3600.0
const DAY := 86400.0


func _week(times: Dictionary) -> Array:
	var out := PlayHours._empty()
	for d in times:
		out[d] = times[d]
	return out


func test_several_times_a_day() -> void:
	var h := PlayHours.new()
	assert_eq(h.left(MONDAY, 0), -1.0, "any time, unless a grown-up chooses")
	h.set_week(_week({0: [[960, 1080], [480, 540]], 2: [[600, 660]]}))
	assert_true(h.on)
	assert_eq(h.week[0], [[480, 540], [960, 1080]], "in order")
	for one in [[7.99, 0.0], [8.0, 1.0], [8.5, 0.5], [9.0, 0.0], [12.0, 0.0], [17.75, 0.25], [18.0, 0.0]]:
		assert_true(absf(h.left(MONDAY + one[0] * HOUR, 0) - one[1] * HOUR) < 0.01, "Monday at %s" % one[0])
	assert_eq(h.left(MONDAY + DAY + 8 * HOUR, 0), 0.0, "nothing on Tuesday")
	assert_eq(h.left(MONDAY + 7 * DAY + 8 * HOUR, 0), HOUR, "every week again")
	assert_eq(h.left(MONDAY + 3 * HOUR, 5 * 3600), HOUR, "on the clock of the house")
	assert_eq(h.next_start(MONDAY + 10 * HOUR, 0), MONDAY + 16 * HOUR)
	assert_eq(h.next_start(MONDAY + 18 * HOUR, 0), MONDAY + 2 * DAY + 10 * HOUR)
	assert_eq(h.next_start(MONDAY + 2 * DAY + 11 * HOUR, 0), MONDAY + 7 * DAY + 8 * HOUR)
	h.switch(false)
	assert_eq(h.left(MONDAY + 10 * HOUR, 0), -1.0)
	h.switch(true)
	assert_eq(h.week[0].size(), 2, "the times are kept while it is off")


func test_over_midnight_and_the_whole_week() -> void:
	var h := PlayHours.new()
	h.set_week(_week({0: [[1380, 1440]], 1: [[0, 30]]}))
	assert_eq(h.left(MONDAY + 23 * HOUR, 0), 1.5 * HOUR)
	h.set_week(range(7).map(func(_d): return [[0, 1440]]))
	assert_eq(h.left(MONDAY + 5 * HOUR, 0), -1.0)


func test_deciding_for_today_ends_by_itself() -> void:
	var h := PlayHours.new()
	h.set_week(_week({0: [[960, 1080]], 1: [[960, 1080]]}))
	var noon := MONDAY + 12 * HOUR
	var midnight := PlayHours.midnight(noon, 0)
	assert_eq(midnight, int(MONDAY + DAY))
	h.decide(midnight, 0)
	assert_eq(h.left(noon, 0), 12 * HOUR, "all day")
	assert_eq(h.left(MONDAY + DAY + 12 * HOUR, 0), 0.0, "not tomorrow")
	h.decide(0, midnight)
	assert_eq(h.left(MONDAY + 17 * HOUR, 0), 0.0, "not today")
	assert_eq(h.next_start(MONDAY + 17 * HOUR, 0), MONDAY + DAY + 16 * HOUR)
	assert_eq(h.left(MONDAY + DAY + 17 * HOUR, 0), HOUR, "tomorrow as always")
	h.at_least(900, MONDAY + 17 * HOUR, 0)
	assert_eq(h.left(MONDAY + 17 * HOUR, 0), 900.0, "fifteen minutes after all")
	assert_eq(h.left(MONDAY + 17.5 * HOUR, 0), 0.0, "and then still not today")
	h.decide(0, 0)
	h.at_least(900, MONDAY + 15.9 * HOUR, 0)
	assert_eq(roundf(h.left(MONDAY + 15.9 * HOUR, 0)), roundf(2.1 * HOUR), "more minutes never take time away")
	h.switch(false)
	h.decide(0, midnight)
	assert_eq([h.left(noon, 0), h.next_start(noon, 0)], [0.0, float(midnight)], "also without a week")


func test_changing_the_week() -> void:
	var week = PlayHours.with_time(PlayHours._empty(), [0, 1, 2], 960, 1080)
	assert_eq(PlayHours.days_with(week, 960, 1080), [0, 1, 2])
	week = PlayHours.with_time(week, [0], 1080, 1140)
	assert_eq(week[0], [[960, 1140]], "times that touch become one")
	assert_eq(PlayHours.without_time(week, [1, 2], 960, 1080), _week({0: [[960, 1140]]}))
	for i in 4:
		week = PlayHours.with_time(week, [5], i * 120, i * 120 + 60)
	assert_eq(PlayHours.with_time(week, [5], 900, 960), null, "a fifth does not fit")


func test_linked_pcs_agree_and_nonsense_changes_nothing() -> void:
	var a := PlayHours.new()
	var b := PlayHours.new()
	a.set_week(_week({4: [[960, 1080]]}))
	b.decide(5, 6)
	assert_true(a.merge(b.to_array()))
	assert_true(b.merge(a.to_array()))
	assert_eq(a.to_array(), b.to_array(), "a week from one and a decision from the other")
	assert_false(a.merge(JSON.parse_string(JSON.stringify(b.to_array()))))
	var c := PlayHours.new()
	c.merge(a.to_array())
	a.decide(7, 0)
	c.decide(0, 9)  # in the same second
	c.switch(false)
	a.switch(true)
	assert_eq([a.now_when, a.week_when], [c.now_when, c.week_when])
	var from_a := a.to_array()
	a.merge(c.to_array())
	c.merge(from_a)
	assert_eq(a.to_array(), c.to_array(), "both end with the same choice")
	var later := a.week_when + 9
	var ok := PlayHours._empty()
	for wrong in [null, [], [true], [1, ok, later, 0, 0, later], [true, [], later, 0, 0, later], [true, _week({0: [[5, 5]]}), later, 0, 0, later],
			[true, _week({0: [[-1, 50]]}), later, 0, 0, later], [true, _week({0: [[0, 1441]]}), later, 0, 0, later], [true, _week({0: [["a", "b"]]}), later, 0, 0, later],
			[true, _week({0: 7}), later, 0, 0, later], [true, ok, INF, 0, 0, later], [true, ok, later, -4, 0, later], [true, ok, "x", 0, 0, later]]:
		assert_false(a.merge(wrong), str(wrong))


func test_it_is_saved_and_a_new_player_is_no_way_around_it() -> void:
	var root := "user://test_hours_%d" % Time.get_ticks_usec()
	var p := ProfileService.new(root)
	p.add("Leo", "face1")
	var leo := p.current_id
	p.hours_of(leo).set_week(_week({0: [[960, 1080]]}))
	p.save()
	var again := ProfileService.new(root)
	assert_eq(again.hours_of(leo).to_array(), p.hours_of(leo).to_array())
	again.add("Trick", "face2")
	assert_eq(again.hours_of(again.current_id).week, p.hours_of(leo).week)
	var other := ProfileService.new(root + "b")
	assert_true(other.merge(again.to_message()))
	assert_eq(other.hours_of(leo).to_array(), p.hours_of(leo).to_array())
	assert_false(other.merge(again.to_message()))
	for folder in [root, root + "b"]:
		DirAccess.remove_absolute(folder + "/profiles.json")
		DirAccess.remove_absolute(folder)
