class_name Points
extends RefCounted
## What everything is worth, and which cup a number of points brings. Only rules:
## the points themselves are kept by ProfileService, and given by player/rewards.gd.
##
## Every challenge has a level, 1 to 3, in its file (see docs/challenges.md). It can
## differ for a younger and an older child, because points reward effort.

const PER_LEVEL := 10  # so 10, 20 or 30 the first time
const AGAIN := 5  # per level, when it was done before
const RACE := 10  # for everybody who finishes
const WINNER := 5  # on top, for who wins a race against others
const PLAY := 10  # for just playing, every so many minutes...
const PLAY_MINUTES := 10
const PLAY_MOST := 30  # ...up to this many points a day, so it is no reason to sit longer
const LEVELS := 3

const CUPS: Array[String] = ["bronze", "silver", "gold"]
const CUP_POINTS: Array[int] = [50, 150, 300]
const NEXT_GOLD := 300  # after the first gold cup, another one every so many points


## age "": the same for all, which is the most that anybody gets.
static func level(challenge: Dictionary, age: String) -> int:
	var l = challenge.get("level", 1)
	if l is Dictionary:
		return int(l[age] if age != "" else l.values().max())
	return int(l)


static func for_challenge(challenge: Dictionary, age: String, done_before: bool) -> int:
	return level(challenge, age) * (AGAIN if done_before else PER_LEVEL)


static func for_race(won: bool) -> int:
	return RACE + (WINNER if won else 0)


## Points for the minute of play that just ended, if this is the `minute`-th one today.
static func for_minute(minute: int) -> int:
	return PLAY if minute % PLAY_MINUTES == 0 and minute / PLAY_MINUTES * PLAY <= PLAY_MOST else 0


## How many cups: 0 none, 1 bronze, 2 silver, 3 gold, 4 a second gold one, and so on.
static func cups(points: int) -> int:
	var n := 0
	while points >= needed(n + 1):
		n += 1
	return n


## Points that the n-th cup takes.
static func needed(n: int) -> int:
	return CUP_POINTS[n - 1] if n <= CUPS.size() else CUP_POINTS[-1] + NEXT_GOLD * (n - CUPS.size())


## The n-th cup, "" for none.
static func cup(n: int) -> String:
	return "" if n < 1 else CUPS[mini(n, CUPS.size()) - 1]


static func gold_cups(points: int) -> int:
	return maxi(0, cups(points) - CUPS.size() + 1)
