class_name GameSettings
extends RefCounted
## What a grown-up chose for the whole family: how fast the cars are, and so on. All linked PCs
## have the same settings. They travel with the list of players, and for each one the later choice wins.
##
## To add one: a line in CHOICES and USUAL here, and its texts in ui/settings_pages.gd.

const CHOICES := {
	"speed": [1.0, 1.5, 2.0],  # how many times as fast as a calm car, see RaceCar
	"laps": [1, 3, 5],
	"points": ["age", "same"],  # a challenge can be worth more to a younger child, or the same to all
	"night": ["on", "off"],
}
const USUAL := {"speed": 1, "laps": 1, "points": 0, "night": 0}

var _chosen := {}  # name -> [which of the choices, when (seconds)]


## Which of the choices it is.
func index(name: String) -> int:
	return _chosen[name][0] if _chosen.has(name) else USUAL[name]


func value(name: String):
	return CHOICES[name][index(name)]


func choose(name: String, which: int) -> void:
	_chosen[name] = [which, maxi(int(Time.get_unix_time_from_system()), _chosen.get(name, [0, 0])[1] + 1)]


func to_dict() -> Dictionary:
	return _chosen.duplicate(true)


## Takes over what was chosen later on another PC, or what was saved here. True if something changed.
func merge(from) -> bool:
	var news := false
	for name in CHOICES if from is Dictionary else {}:
		var one = from.get(name)
		if not (one is Array) or one.size() != 2 or not (one[0] is int or one[0] is float) or not (one[1] is int or one[1] is float):
			continue
		if one[0] < 0 or one[0] >= CHOICES[name].size() or one[1] <= _chosen.get(name, [0, 0])[1]:
			continue
		_chosen[name] = [int(one[0]), int(one[1])]
		news = true
	return news
