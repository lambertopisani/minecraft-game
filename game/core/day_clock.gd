class_name DayClock
extends RefCounted
## What time it is on the island. One day takes 16 minutes: 11 with the sun up and
## 5 with the moon. `time` runs from 0 (sunrise) to 1 (the next sunrise).
##
## The PC that owns the island keeps the time; visitors are told now and then.

const DAY_SECONDS := 960.0
const SUNSET := 11.0 / 16.0
const MORNING := 0.06  # new islands start here
const DUSK := 0.035  # half the length of getting dark, about 34 seconds
const GLOW := 0.05  # how long the sky is orange, before and after

var time := MORNING


func advance(delta: float) -> void:
	time = fposmod(time + delta / DAY_SECONDS, 1.0)


## 1 by day, 0 by night, in between while the sun rises or sets.
func daylight() -> float:
	return smoothstep(-DUSK, DUSK, _sun_up())


## 1 when the sun touches the horizon, 0 long before and after.
func glow() -> float:
	return maxf(0.0, 1.0 - absf(_sun_up()) / GLOW)


## Where to look for the sun. Below the horizon at night.
func sun_direction() -> Vector3:
	var t := time if time < (1.0 + SUNSET) / 2.0 else time - 1.0
	return _arc(t / SUNSET)


func moon_direction() -> Vector3:
	var t := time if time > SUNSET / 2.0 else time + 1.0
	return _arc((t - SUNSET) / (1.0 - SUNSET))


## From east (0) over the top (0.5) to west (1), leaning a little to one side.
static func _arc(part: float) -> Vector3:
	return Vector3(cos(part * PI), sin(part * PI), -0.35).normalized()


## Time since sunrise or until sunset, whichever is nearer. Negative at night.
func _sun_up() -> float:
	return minf(time, SUNSET - time) if time < SUNSET else -minf(time - SUNSET, 1.0 - time)
