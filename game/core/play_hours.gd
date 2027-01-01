class_name PlayHours
extends RefCounted
## At what times one child may play: a week with any number of times a day, and what a grown-up
## decided for now, which ends by itself. Rules only, like PlayTime, which counts the minutes.
##
## From strong to weak: open until, closed until, the times of the week. All moments are seconds
## since 1970 (UTC), so another device may choose them too; the times of the week are minutes after
## midnight on the clock of the PC.

const MAX_A_DAY := 4
const STEP := 15  # minutes
const DAY := 1440  # minutes
const WEEK := 7 * DAY * 60  # seconds

## Without a week the child may play at any time.
var on := false
var week := _empty()  # Monday first -> [[from, to], ...], in order, never touching
var week_when := 0
var open_until := 0
var closed_until := 0
var now_when := 0  # when a grown-up last chose one of those two


static func _empty() -> Array:
	return [[], [], [], [], [], [], []]


static func now() -> float:
	return Time.get_unix_time_from_system()


## How many seconds the clock of this PC is ahead of UTC.
static func ahead() -> int:
	var clock := Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system())
	return roundi((clock - now()) / 900.0) * 900


## When the day ends on this PC.
static func midnight(at: float, zone: int) -> int:
	return (floori((at + zone) / 86400.0) + 1) * 86400 - zone


## 0 is Monday.
static func weekday(at: float, zone: int) -> int:
	return posmod(floori((at + zone) / 86400.0) + 3, 7)  # 1970 began on a Thursday


## Seconds until play has to stop: 0 if it may not go on now, -1 if there is no end in the coming week.
func left(at: float, zone: int) -> float:
	var t := at
	while t - at < WEEK:
		var until := _until(t, zone)
		if until < 0.0:
			return -1.0
		if until <= t:
			return t - at
		t = until
	return -1.0


## Until when what counts at this moment lets the child play. The moment itself: not now. -1: no end.
func _until(t: float, zone: int) -> float:
	if t < open_until:
		return open_until
	if t < closed_until:
		return t
	if not on:
		return -1.0
	var second := fposmod(t + zone, 86400.0)
	for one in week[weekday(t, zone)]:
		if second >= one[0] * 60 and second < one[1] * 60:
			return t - second + one[1] * 60
	return t


## When the child may play again, if not now. -1: not in the coming week.
func next_start(at: float, zone: int) -> float:
	if left(at, zone) != 0.0:
		return at
	var from := maxf(at, closed_until)
	if _until(from, zone) != from:
		return from
	var start := midnight(from, zone) - 86400
	for day in 8:
		for one in week[weekday(start + day * 86400, zone)]:
			var begins: float = start + day * 86400 + one[0] * 60
			if begins >= from:
				return begins
	return -1.0


## What a grown-up chose for the week. No times at all: any time is fine.
func set_week(p_week: Array) -> void:
	var clean = _clean(p_week)
	if clean == null:
		return
	week = clean
	on = week.any(func(day): return not day.is_empty())
	_week_chosen()


func switch(p_on: bool) -> void:
	on = p_on and week.any(func(day): return not day.is_empty())
	_week_chosen()


func _week_chosen() -> void:
	week_when = maxi(int(now()), week_when + 1)


## For now only. 0 and 0: what the week says.
func decide(p_open_until: int, p_closed_until: int) -> void:
	open_until = p_open_until
	closed_until = p_closed_until
	now_when = maxi(int(now()), now_when + 1)


## At least so many seconds from now, whatever the week says.
func at_least(seconds: int, at: float, zone: int) -> void:
	var has := left(at, zone)
	if has >= 0.0 and has < seconds:
		decide(int(at) + seconds, closed_until)


## The same as for somebody else, such as for a new player.
func copy(other: PlayHours) -> void:
	on = other.on
	week = other.week.duplicate(true)
	_week_chosen()
	decide(other.open_until, other.closed_until)


## Puts times that touch together. Null if it is not a week, or a day has too many.
static func _clean(p_week):
	if not (p_week is Array) or p_week.size() != 7:
		return null
	var out := []
	for day in p_week:
		if not (day is Array) or day.size() > MAX_A_DAY * 2:
			return null
		var times := []
		for one in day:
			if not (one is Array) or one.size() != 2 or not PlayTime._number(one[0]) or not PlayTime._number(one[1]) \
					or not (one[0] >= 0 and one[0] < one[1] and one[1] <= DAY):
				return null
			times.append([int(one[0]), int(one[1])])
		times.sort_custom(func(a, b): return a[0] < b[0])
		var joined := []
		for one in times:
			if not joined.is_empty() and one[0] <= joined[-1][1]:
				joined[-1][1] = maxi(joined[-1][1], one[1])
			else:
				joined.append(one)
		if joined.size() > MAX_A_DAY:
			return null
		out.append(joined)
	return out


## The week with one time added to these days. Null if a day would have too many.
static func with_time(p_week: Array, days: Array, from: int, to: int):
	var out := p_week.duplicate(true)
	for d in days:
		out[d].append([from, to])
	return _clean(out)


static func without_time(p_week: Array, days: Array, from: int, to: int) -> Array:
	var out := p_week.duplicate(true)
	for d in days:
		out[d] = out[d].filter(func(one): return one != [from, to])
	return out


## The days that have exactly this time.
static func days_with(p_week: Array, from: int, to: int) -> Array:
	return range(7).filter(func(d): return [from, to] in p_week[d])


static func clock(minute: int) -> String:
	return "%d:%02d" % [minute / 60, minute % 60]


func to_array() -> Array:
	return [on, week.duplicate(true), week_when, open_until, closed_until, now_when]


## From another PC, or as saved here. The later choice wins; of two in the same second, every PC
## takes the same one. True if something changed.
func merge(from) -> bool:
	if not (from is Array) or from.size() != 6 or not (from[0] is bool):
		return false
	for i in [2, 3, 4, 5]:
		if not PlayTime._number(from[i]) or not is_finite(from[i]) or from[i] < 0 or from[i] > 1e11:
			return false
	var clean = _clean(from[1])
	if clean == null:
		return false
	var news := false
	if from[2] > week_when or (from[2] == week_when and str([from[0], clean]) > str([on, week])):
		on = from[0]
		week = clean
		week_when = int(from[2])
		news = true
	if from[5] > now_when or (from[5] == now_when and [int(from[3]), int(from[4])] > [open_until, closed_until]):
		open_until = int(from[3])
		closed_until = int(from[4])
		now_when = int(from[5])
		news = true
	return news
