class_name PlayTime
extends RefCounted
## How long one child played today, and how long a grown-up allows. Rules only: ProfileService
## keeps it with the player, and ParentDesk warns and stops.
##
## Linked PCs swap this. For every PC the highest number of seconds counts, so changing to
## another laptop does not start the time again. Another day than today says nothing.

const LIMITS: Array[int] = [0, 15, 30, 45, 60, 90, 120]  # minutes a day, 0: as long as they like
const WARNING := 120  # seconds before the end
const MORE := 15 * 60  # what a grown-up can add for today
const DAY := 86400
const MAX_PCS := 16

var limit := 0
var limit_when := 0
var day := ""
var pcs := {}  # PC -> seconds played there on that day
var extra := 0  # seconds that a grown-up added for that day


static func today() -> String:
	return Time.get_date_string_from_system()


func used(on: String) -> int:
	var sum := 0
	for n in pcs.values() if on == day else []:
		sum += n
	return sum


## Seconds that are left on that day, or -1 if there is no limit.
func left(on: String) -> int:
	return maxi(0, limit * 60 + (extra if on == day else 0) - used(on)) if limit > 0 else -1


func played(pc: String, seconds: int, on: String) -> void:
	_start(on)
	if pcs.has(pc) or pcs.size() < MAX_PCS:
		pcs[pc] = mini(pcs.get(pc, 0) + seconds, DAY)


## Whoever is playing now always gets the warning first, also when they already played longer than that.
func set_limit(minutes: int, on: String) -> void:
	_start(on)
	var could_play := left(on) != 0
	limit = minutes
	limit_when = maxi(int(Time.get_unix_time_from_system()), limit_when + 1)
	if could_play:
		at_least(WARNING, on)


func give_more(on: String) -> void:
	_start(on)
	extra = clampi(used(on) - limit * 60, extra, DAY - MORE) + MORE  # counts from now, also after the limit went down


## At least so many seconds are left on that day.
func at_least(seconds: int, on: String) -> void:
	_start(on)
	if limit > 0:
		extra = clampi(used(on) + seconds - limit * 60, extra, DAY)


## The same child was on the list twice: both times count, and the lower limit.
func join(other: PlayTime, on: String) -> void:
	var could_play := left(on) != 0
	_start(on)
	if other.day == on:
		for pc in other.pcs:
			played(pc, other.pcs[pc], on)
		extra = maxi(extra, other.extra)
	if other.limit > 0 and (limit == 0 or other.limit < limit):
		limit = other.limit
	limit_when = maxi(int(Time.get_unix_time_from_system()), maxi(limit_when, other.limit_when) + 1)
	if could_play:
		at_least(WARNING, on)


func _start(on: String) -> void:
	if day != on:
		day = on
		pcs = {}
		extra = 0


func to_array() -> Array:
	return [limit, limit_when, day, pcs.duplicate(), extra]


## From another PC, or as saved here. True if something changed.
func merge(from, on: String) -> bool:
	if not (from is Array) or from.size() != 5 or not _number(from[0]) or not _number(from[1]) or not (from[2] is String) \
			or not (from[3] is Dictionary) or not _number(from[4]):
		return false
	var news := false
	if from[1] > limit_when and int(from[0]) in LIMITS:
		limit = int(from[0])
		limit_when = int(from[1])
		news = true
	if from[2] != on:
		return news
	_start(on)
	for pc in from[3]:
		var n = from[3][pc]
		if ProfileService._is_pc(pc) and _number(n) and n > pcs.get(pc, 0) and n <= DAY and (pcs.has(pc) or pcs.size() < MAX_PCS):
			pcs[pc] = int(n)
			news = true
	if from[4] > extra and from[4] <= DAY:
		extra = int(from[4])
		news = true
	return news


static func _number(value) -> bool:
	return value is int or value is float
