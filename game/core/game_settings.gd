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

## The phone page on the NAS, see PhoneLink: address, key and when it was chosen. "" for none.
var phone := ["", "", 0]

var _chosen := {}  # name -> [which of the choices, when (seconds)]


## Which of the choices it is.
func index(name: String) -> int:
	return _chosen[name][0] if _chosen.has(name) else USUAL[name]


func value(name: String):
	return CHOICES[name][index(name)]


func choose(name: String, which: int) -> void:
	_chosen[name] = [which, maxi(int(Time.get_unix_time_from_system()), _chosen.get(name, [0, 0])[1] + 1)]


func choose_phone(address: String, key: String) -> void:
	phone = [address, key, maxi(int(Time.get_unix_time_from_system()), phone[2] + 1)]


static func is_phone_key(key) -> bool:
	return key is String and key.length() == 64 and key.is_valid_hex_number()


func to_dict() -> Dictionary:
	var out := _chosen.duplicate(true)
	if phone[2] > 0:
		out["phone"] = phone.duplicate()
	return out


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
	var p = from.get("phone") if from is Dictionary else null
	if p is Array and p.size() == 3 and p[0] is String and (p[2] is int or p[2] is float) and p[2] > phone[2] and p[2] < 1e11 \
			and ((p[0] == "" and p[1] is String and p[1] == "") or (is_phone_key(p[1]) and not PhoneLink.read_address(p[0]).is_empty())):
		phone = [p[0], p[1], int(p[2])]
		news = true
	return news
