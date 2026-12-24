class_name Autopilot
extends RefCounted
## Steers a race car around the track, for the tests. In the game every child steers alone.

const REACH := 9.0  # blocks from the middle of the road

static var _pit := PackedVector2Array()


## The middle of the pit lane in half blocks, like RaceTrack.line().
static func pit_line() -> PackedVector2Array:
	if _pit.is_empty():
		for i in RaceTrack.PIT_ENDS.size() - 1:
			var from: Vector2 = RaceTrack.PIT_ENDS[i]
			var to: Vector2 = RaceTrack.PIT_ENDS[i + 1]
			var steps := roundi(from.distance_to(to) * 2.0)
			for step in steps:
				_pit.append(from.lerp(to, float(step) / steps))
	return _pit


## Holds down the arrow keys that this car needs now. Call it every frame.
static func press_keys(car: RaceCar) -> void:
	var want := turn(car) if car else 0.0
	for one in [["move_left", want > 0.25], ["move_right", want < -0.25]]:
		if one[1]:
			Input.action_press(one[0])
		else:
			Input.action_release(one[0])


## Which way to turn to stay on the road or in the pit lane, whichever is nearer, in both directions.
static func turn(car: RaceCar) -> float:
	var here := car._flat()
	var points := RaceTrack.line()
	var i := car._nearest(points)
	var pit := pit_line()
	var in_pit := car._nearest(pit)
	var closed := true
	if here.distance_to(pit[in_pit]) < here.distance_to(points[i]) and in_pit < pit.size() - 12:
		points = pit
		i = in_pit
		closed = false
	if here.distance_to(points[i]) > REACH:
		return 0.0
	var n := points.size()
	var way := points[(i + 1) % n] - points[i] if closed or i < n - 1 else points[i] - points[i - 1]
	var ahead := RaceCar.forward(car.yaw)
	var nose := Vector2(ahead.x, ahead.z)
	var step := 1 if nose.dot(way) >= 0.0 else -1
	var far := i + step * int(8.0 + car.speed * 0.7)  # half blocks
	var goal := points[posmod(far, n) if closed else clampi(far, 0, n - 1)] - here
	return clampf(goal.angle_to(nose) * 2.5, -1.0, 1.0)
