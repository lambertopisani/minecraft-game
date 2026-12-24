class_name Race
extends RefCounted
## One race: who takes part, who has finished, and who was quickest.
##
## Only the PC that owns the island runs this. Each racer's own PC measures the time from its
## green light to the finish. So a child with slow Wi-Fi is not at a disadvantage: the
## start arrives later there, but the clock starts later too.

enum { NONE, FOR_FUN, WITH_WINNER }

const LAPS := 3
const LIGHTS := 5  # red ones, one more every second
const GO_SECONDS := 5.5  # from the first moment on the grid to green
const PATIENCE := 0.5  # a quicker time may still be on its way
const CLOSE_SECONDS := 120.0  # after the first one finished
const LONGEST := 900.0

var kind := NONE
var grid: Array = []  # seat numbers, first place first
var _times := {}  # seat number -> seconds
var _gone := {}
var _untold := -1.0  # seconds since news that nobody was told yet
var _waited := 0.0
var _all := 0.0


## slots: everybody who sits in a car. False if a race is on already.
func start(p_kind: int, slots: Array) -> bool:
	if is_on() or slots.is_empty() or not p_kind in [FOR_FUN, WITH_WINNER]:
		return false
	kind = p_kind
	grid = slots.duplicate()
	_times.clear()
	_gone.clear()
	_untold = -1.0
	_waited = 0.0
	_all = 0.0
	return true


func is_on() -> bool:
	return kind != NONE


func finish(slot: int, seconds: float) -> void:
	if not is_on() or not slot in grid or _gone.has(slot) or _times.has(slot) or not is_finite(seconds) or seconds <= 0.0:
		return
	_times[slot] = seconds
	_untold = maxf(_untold, 0.0)


## True if there is something new to tell: another place, or the end (is_on() is false then).
func tick(delta: float, is_driving: Callable) -> bool:
	if not is_on():
		return false
	_all += delta
	if not _times.is_empty():
		_waited += delta
	for slot in grid:
		if not _times.has(slot) and not is_driving.call(slot):
			_gone[slot] = true
	if _untold >= 0.0:
		_untold += delta
		if _untold < PATIENCE:
			return false
	var over := _times.size() + _gone.size() >= grid.size() or _waited > CLOSE_SECONDS or _all > LONGEST
	var news := _untold >= 0.0 or over
	_untold = -1.0
	if over:
		kind = NONE
	return news


## Seat number and seconds of everybody who finished, the quickest first.
func places() -> PackedFloat32Array:
	var order := _times.keys()
	order.sort_custom(func(a, b): return _times[a] < _times[b])
	var out := PackedFloat32Array()
	for slot in order:
		out.append_array(PackedFloat32Array([slot, _times[slot]]))
	return out
