class_name Weather
extends RefCounted
## The weather on an island. Always gentle: no thunder, no storms, and nothing on
## the island ever changes because of it.
##
##   clear --> clouds --> rain --> rainbow --> clear      (or snow, without a rainbow)
##                 \--> clear
##
## The PC that owns the island decides (advance); visitors are told the kind. The
## three levels then change slowly on every PC by themselves (glide).

enum { CLEAR, CLOUDY, RAIN, SNOW, RAINBOW }

## Seconds: shortest and longest.
const LASTS := {
	CLEAR: [150.0, 300.0], CLOUDY: [30.0, 50.0], RAIN: [60.0, 100.0], SNOW: [80.0, 140.0], RAINBOW: [70.0, 90.0],
}
## How much of the sky is covered.
const CLOUDS := {CLEAR: 0.25, CLOUDY: 0.8, RAIN: 1.0, SNOW: 0.9, RAINBOW: 0.4}
const CHANGE_SECONDS := 10.0

var kind := CLEAR
var left := 200.0  # until something else comes
var falls := RAIN  # what this island's clouds bring
var often := 0.7
# What is drawn, each 0 to 1.
var clouds: float = CLOUDS[CLEAR]
var wet := 0.0  # rain or snow in the air
var rainbow := 0.0
var flakes := false  # it is snow
var _shown := false
var _rng := RandomNumberGenerator.new()


## `saved` is what to_list() gave, or anything else for a new start.
func _init(landscape := Landscapes.MEADOW, saved = null, seed_value := 0) -> void:
	var plan: Dictionary = Landscapes.DEFS[landscape]["weather"]
	falls = plan["falls"]
	often = plan["often"]
	if seed_value != 0:
		_rng.seed = seed_value
	left = _rng.randf_range(LASTS[CLEAR][0], LASTS[CLEAR][1])
	if saved is Array and saved.size() == 2 and saved.all(func(n): return (n is float or n is int) and is_finite(n)) \
			and is_kind(int(saved[0])):
		show(int(saved[0]))
		left = clampf(saved[1], 0.0, LASTS[kind][1])


static func is_kind(n: int) -> bool:
	return n >= CLEAR and n <= RAINBOW


func to_list() -> Array:
	return [kind, snappedf(left, 0.1)]


## Only on the PC that owns the island.
func advance(delta: float) -> void:
	left -= delta
	if left > 0.0:
		return
	match kind:
		CLEAR: show(CLOUDY)
		CLOUDY: show(falls if _rng.randf() < often else CLEAR)
		RAIN: show(RAINBOW)
		_: show(CLEAR)
	left = _rng.randf_range(LASTS[kind][0], LASTS[kind][1])


## From now on it is this kind of weather. The first time it is there at once.
func show(new_kind: int) -> void:
	kind = new_kind
	if not _shown:
		_shown = true
		glide(CHANGE_SECONDS)


## Clouds come slowly, and rain waits for them.
func glide(delta: float) -> void:
	_shown = true
	var step := delta / CHANGE_SECONDS
	clouds = move_toward(clouds, CLOUDS[kind], step)
	var falling := kind in [RAIN, SNOW]
	if falling and wet == 0.0:
		flakes = kind == SNOW
	wet = move_toward(wet, 1.0 if falling and clouds > 0.7 else 0.0, step)
	rainbow = move_toward(rainbow, 1.0 if kind == RAINBOW else 0.0, step)
