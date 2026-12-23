extends TestCase
## The weather, and where rain stops.


func _seen(landscape: String) -> Dictionary:
	var w := Weather.new(landscape, null, 9)
	var out := {}
	for i in 40000:
		var before := w.kind
		w.advance(1.0)
		if w.kind != before:
			out[[before, w.kind]] = out.get([before, w.kind], 0) + 1
	return out


func test_what_comes_after_what() -> void:
	var meadow := _seen(Landscapes.MEADOW)
	for change in meadow:
		assert_true(change in [[Weather.CLEAR, Weather.CLOUDY], [Weather.CLOUDY, Weather.CLEAR], [Weather.CLOUDY, Weather.RAIN],
			[Weather.RAIN, Weather.RAINBOW], [Weather.RAINBOW, Weather.CLEAR]], str(change))
	assert_true(meadow.has([Weather.RAIN, Weather.RAINBOW]), "a rainbow after the rain")
	var snow := _seen(Landscapes.SNOW)
	assert_true(snow.has([Weather.CLOUDY, Weather.SNOW]) and not snow.has([Weather.CLOUDY, Weather.RAIN]), "it snows in the snow")
	var desert := _seen(Landscapes.DESERT)
	assert_true(desert.has([Weather.CLOUDY, Weather.RAIN]), "now and then it rains in the desert")
	assert_true(desert[[Weather.CLOUDY, Weather.RAIN]] < meadow[[Weather.CLOUDY, Weather.RAIN]], "but not often")


func test_it_changes_slowly() -> void:
	var w := Weather.new()
	w.glide(0.1)
	w.show(Weather.RAIN)
	var last := [w.clouds, w.wet, w.rainbow]
	for i in 600:
		w.glide(0.1)
		if i == 300:
			assert_eq(w.wet, 1.0)
			w.show(Weather.RAINBOW)
		var now := [w.clouds, w.wet, w.rainbow]
		for n in 3:
			assert_true(absf(now[n] - last[n]) < 0.011, "no jump")
		last = now
	assert_eq([w.wet, w.rainbow], [0.0, 1.0])


func test_a_visitor_arrives_in_the_rain() -> void:
	var w := Weather.new()
	w.show(Weather.RAIN)
	assert_eq(w.clouds, 1.0, "at once")


func test_saved_with_the_island() -> void:
	var w := Weather.new(Landscapes.SNOW, [Weather.SNOW, 40.0])
	assert_eq([w.kind, w.left, w.flakes], [Weather.SNOW, 40.0, true])
	var again := Weather.new(Landscapes.SNOW, JSON.parse_string(JSON.stringify(w.to_list())))
	assert_eq([again.kind, again.left], [w.kind, w.left])
	for broken in [null, [], [9, 1], ["a", 1], {}]:
		assert_eq(Weather.new(Landscapes.MEADOW, broken).kind, Weather.CLEAR)
	assert_eq(Landscapes.of({}), Landscapes.MEADOW, "islands from before")
	assert_eq(Landscapes.of({"landscape": "moon"}), Landscapes.MEADOW)


func test_rain_stops_on_roofs() -> void:
	var world := VoxelWorld.new(2, 2)
	for x in 32:
		for z in 32:
			world.set_block_raw(x, 10, z, Blocks.GRASS)
	var map := RainMap.new(world)
	for i in 4:
		map.work(Vector3(5, 11, 5))
	assert_eq(map.height(20, 20), 11)
	world.set_block(Vector3i(20, 15, 20), Blocks.PLANKS)
	assert_eq(map.height(20, 20), 16, "a roof")
	world.set_block(Vector3i(20, 15, 20), Blocks.AIR)
	assert_eq(map.height(20, 20), 11, "taken away again")
