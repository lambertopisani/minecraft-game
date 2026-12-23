extends TestCase
## The day and night clock.


func _at(time: float) -> DayClock:
	var c := DayClock.new()
	c.time = time
	return c


func test_day_night_and_back() -> void:
	assert_eq(_at(DayClock.MORNING).daylight(), 1.0, "an island starts by day")
	assert_eq(_at(DayClock.SUNSET / 2).daylight(), 1.0)
	assert_eq(_at((1.0 + DayClock.SUNSET) / 2).daylight(), 0.0)
	var c := _at(0.99)
	c.advance(DayClock.DAY_SECONDS * 0.02)
	assert_true(absf(c.time - 0.01) < 0.0001, "after the night comes a new day")


func test_nothing_jumps() -> void:
	var c := _at(0.0)
	var before := [c.daylight(), c.glow()]
	for i in 961:
		c.advance(1.0)
		assert_true(absf(c.daylight() - before[0]) < 0.03 and absf(c.glow() - before[1]) < 0.03, "smooth at %f" % c.time)
		before = [c.daylight(), c.glow()]


func test_sun_and_moon() -> void:
	assert_true(_at(DayClock.SUNSET / 2).sun_direction().y > 0.9, "the sun is high at noon")
	assert_true(_at(0.85).sun_direction().y < 0.0 and _at(0.85).moon_direction().y > 0.9, "the moon at night")
	assert_true(_at(0.3).moon_direction().y < 0.0)
	assert_true(absf(_at(0.999).sun_direction().y) < 0.02 and absf(_at(0.001).sun_direction().y) < 0.02, "sunrise at 0")
