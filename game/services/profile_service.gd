class_name ProfileService
extends RefCounted
## The family's players, in %APPDATA%\KidsBlocks\profiles.json: a name (a first
## name or nickname) and a picture each, which is a drawn face or a photo that a
## grown-up added. Each player is also "little" or "big" (see AGES).
##
## Paired PCs copy the list and the photos to each other whenever they meet, so
## a child can pick their own picture on any of them. Nothing goes anywhere else.
## When the same player was changed on two PCs, the later change wins. A removed
## player is remembered for a while, so another PC does not bring them back.
##
## Photos are small squares in %APPDATA%\KidsBlocks\photos, named after their
## content. Only the pixels are kept, not where or when a photo was taken.

const MAX_PLAYERS := 11
const PICTURES: Array[String] = [
	"face1", "face2", "face3", "face4", "face5", "face6",
	"face7", "face8", "face9", "face10", "face11", "face12",
]
const PHOTO := "photo"  # the picture of a player who uses their photo
const PHOTO_SIZE := 160
const PHOTO_BYTES := PHOTO_SIZE * PHOTO_SIZE * 3
const MAX_NAME := 12
## For a "little" player the game also says the names of blocks aloud. New
## players start as little; a grown-up can change it.
const AGES: Array[String] = ["little", "big"]
## In a model or a painting, a child picks the colours ("free"), or copies the
## ones that are shown ("copy", follow the leader).
const COLOURS: Array[String] = ["free", "copy"]
const REMOVED_TO_KEEP := 20
const MAX_STARS := 120
const MAX_PCS := 16  # that add to the points of one player
const MAX_POINTS := 1000000

var path: String
## [{"id", "name", "picture": a drawn face or PHOTO, "photo": its file name or "",
## "age": see AGES, "changed": seconds, "island": the island last played on this
## PC, "colours": see COLOURS, "color": the colour this child picked (a place in NetProtocol.COLORS,
## -1: none yet), "color_when": when (seconds), and three things about points:
## "round": when a grown-up last put this player back to zero (seconds, 0: never),
## "earned": challenge -> points it gave the first time (a star on its card),
## "more": PC -> all other points that were earned there,
## "today": [day, minutes played] and "again": [day, challenges done again], both only on this PC}]. A photo stays available while a drawn face is in use.
##
## PCs that meet add up what each of them knows: for every challenge and every PC the
## highest number counts. So nothing is lost and nothing counts twice, in any order.
## Back to zero starts a new round, and the later round always wins. Otherwise the old points
## would come back from the next PC.
var players: Array[Dictionary] = []
var current_id := ""
## Removed players: id -> when (seconds).
var removed := {}
## Removed because the same child was on the list twice: id -> id of the player who is left.
var joined := {}
## Name of this list on this PC, for "more". Made once.
var pc := ""
## Player -> PlayTime: how long they play each day.
var _times := {}
## Player -> PlayHours: at what times they may play.
var _hours := {}
## The settings of the game, which all linked PCs share.
var settings := GameSettings.new()

var _photo_dir: String
var _round_photos := {}  # file name -> texture


func _init(root: String = "user://") -> void:
	path = "user://profiles.json" if root == "user://" else root.trim_suffix("/") + "/profiles.json"
	_photo_dir = path.get_base_dir().path_join("photos")
	_load()
	if pc == "":
		pc = Crypto.new().generate_random_bytes(4).hex_encode()


func _load() -> void:
	for p in [path, path + ".tmp"]:
		if not FileAccess.file_exists(p):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string(p))
		if not (data is Dictionary) or not (data.get("players") is Array):
			continue
		for one in data["players"]:
			if one is Dictionary and clean_name(str(one.get("name", ""))) != "":
				var kept: Dictionary = one.duplicate()  # keep fields a newer version added
				kept["id"] = str(one.get("id", ""))
				kept["name"] = clean_name(str(one["name"]))
				kept["photo"] = one["photo"] if _is_photo_name(one.get("photo")) else ""
				kept["picture"] = one["picture"] if _is_picture(one.get("picture"), kept["photo"]) else PICTURES[0]
				kept["age"] = one["age"] if str(one.get("age")) in AGES else AGES[0]
				kept["colours"] = one["colours"] if str(one.get("colours")) in COLOURS else COLOURS[0]
				kept["changed"] = int(one.get("changed", 0))
				kept["color"] = clampi(int(one.get("color", -1)), -1, NetProtocol.COLORS.size() - 1)
				kept["color_when"] = int(one.get("color_when", 0))
				kept["round"] = maxi(0, int(one.get("round", 0)))
				kept["earned"] = _clean_earned(one.get("earned"))
				kept["more"] = _clean_more(one.get("more"))
				for star in one["stars"] if one.get("stars") is Array else []:  # from before there were points
					var c := Challenges.get_one(str(star))
					if not c.is_empty() and not kept["earned"].has(star):
						kept["earned"][star] = Points.for_challenge(c, kept["age"], false)
				kept.erase("stars")
				time_of(kept["id"]).merge(one.get("time"), PlayTime.today())
				hours_of(kept["id"]).merge(one.get("hours"))
				players.append(kept)
		current_id = str(data.get("current", ""))
		pc = str(data.get("pc", "")) if _is_pc(data.get("pc")) else ""
		settings.merge(data.get("settings"))
		if data.get("removed") is Dictionary:
			for id in data["removed"]:
				removed[id] = int(data["removed"][id])
		if data.get("joined") is Dictionary:
			for id in data["joined"]:
				if removed.has(id) and _is_id(data["joined"][id]):
					joined[id] = data["joined"][id]
		return


func save() -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_warning("Could not save " + path)
		return
	for p in players:
		p["time"] = time_of(p["id"]).to_array()
		p["hours"] = hours_of(p["id"]).to_array()
	f.store_string(JSON.stringify({"current": current_id, "pc": pc, "players": players, "removed": removed, "joined": joined, "settings": settings.to_dict()}, "  "))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(path + ".tmp", path)
	_delete_unused_photos()


## The name of whoever is playing now, or "" if nobody typed one yet.
func current_name() -> String:
	return name_of(current_id)


## Everything about one player, or {} if there is no such player.
func player(id: String) -> Dictionary:
	for p in players:
		if p["id"] == id:
			return p
	return {}


func name_of(id: String) -> String:
	id = joined.get(id, id)
	for p in players:
		if p["id"] == id:
			return p["name"]
	return ""


func picture_of(id: String) -> String:
	for p in players:
		if p["id"] == id:
			return p["picture"]
	return ""


func photo_of(id: String) -> String:
	for p in players:
		if p["id"] == id:
			return p["photo"]
	return ""


func age_of(id: String) -> String:
	for p in players:
		if p["id"] == id:
			return p["age"]
	return AGES[0]


func set_age(id: String, age: String) -> void:
	for p in players:
		if p["id"] == id and age in AGES and p["age"] != age:
			p["age"] = age
			_mark_changed(p)
			save()


## Whose points a challenge gives this player: those for their age, or the same for all ("").
func scale_of(id: String) -> String:
	return age_of(id) if settings.value("points") == "age" else ""


func copies_colours(id: String) -> bool:
	return player(id).get("colours", COLOURS[0]) == "copy"


func set_colours(id: String, colours: String) -> void:
	var p := player(id)
	if not p.is_empty() and colours in COLOURS and p["colours"] != colours:
		p["colours"] = colours
		_mark_changed(p)
		save()


# ---------- the colour of each player ----------

## Player -> colour, no two the same. Two children can pick the same colour while their
## PCs are apart; then the first one keeps it. Every PC works this out from the same list,
## so they all come to the same answer. There are more colours than players.
func colors() -> Dictionary:
	var order := players.duplicate()
	order.sort_custom(func(a, b):
		if (a["color"] < 0) != (b["color"] < 0):
			return b["color"] < 0
		if a["color_when"] != b["color_when"]:
			return a["color_when"] < b["color_when"]
		return a["id"] < b["id"])
	var out := {}
	var free := range(NetProtocol.COLORS.size())
	for p in order:
		var color: int = p["color"] if free.has(p["color"]) else free[0]
		free.erase(color)
		out[p["id"]] = color
	return out


func color_of(id: String) -> int:
	return colors().get(id, 0)


## False for a player from before there were colours to pick.
func picked_color(id: String) -> bool:
	return player(id).get("color", 0) >= 0


## Colours of the others; `id` is the one who is choosing.
func taken_colors(id: String) -> Array:
	var all := colors()
	all.erase(id)
	return all.values()


func set_color(id: String, color: int) -> void:
	var p := player(id)
	if p.is_empty() or color < 0 or color >= NetProtocol.COLORS.size() or taken_colors(id).has(color):
		return
	p["color"] = color
	p["color_when"] = maxi(int(Time.get_unix_time_from_system()), p["color_when"] + 1)
	save()


# ---------- how long they play ----------

func time_of(id: String) -> PlayTime:
	if not _times.has(id):
		_times[id] = PlayTime.new()
	return _times[id]


func set_limit(id: String, minutes: int) -> void:
	time_of(id).set_limit(minutes, PlayTime.today())
	save()


func hours_of(id: String) -> PlayHours:
	if not _hours.has(id):
		_hours[id] = PlayHours.new()
	return _hours[id]


## At least so many seconds from now, for the minutes of today and for the hours. `unsaved`: seconds
## that were played but are not in the list yet.
func leave_time(id: String, seconds: int, unsaved: int, at: float, zone: int) -> void:
	time_of(id).at_least(seconds + unsaved, PlayTime.today())
	hours_of(id).at_least(seconds, at, zone)
	save()


func played(id: String, seconds: int) -> void:
	if not player(id).is_empty():
		time_of(id).played(pc, seconds, PlayTime.today())
		save()


# ---------- points ----------

## Ids of the challenges this player has done, on any of the paired PCs.
func stars_of(id: String) -> Array:
	return player(id).get("earned", {}).keys()


func points_of(id: String) -> int:
	var p := player(id)
	var sum := 0
	for part in ["earned", "more"]:
		for n in p.get(part, {}).values():
			sum += n
	return sum


## This player finished a challenge. Returns how many points that gave: all of them the first time, half
## of them again, and that once a day. Otherwise the shortest challenge would be a machine for points.
func finish_challenge(id: String, challenge: String, day := Time.get_date_string_from_system()) -> int:
	var p := player(id)
	var c := Challenges.get_one(challenge)
	if p.is_empty() or c.is_empty():
		return 0
	var before: bool = p["earned"].has(challenge)
	var points := Points.for_challenge(c, scale_of(id), before)
	if before or p["earned"].size() >= MAX_STARS:
		var again = p.get("again")
		if not (again is Array and again.size() == 2 and again[1] is Array and str(again[0]) == day):
			again = [day, []]
		if again[1].has(challenge):
			return 0
		again[1].append(challenge)
		p["again"] = again
		return earn(id, points)
	p["earned"][challenge] = points
	save()
	return points


## Any other points: races, playing, doing something again.
func earn(id: String, points: int) -> int:
	var p := player(id)
	if p.is_empty() or points <= 0 or (not p["more"].has(pc) and p["more"].size() >= MAX_PCS):
		return 0
	p["more"][pc] = mini(p["more"].get(pc, 0) + points, MAX_POINTS)
	save()
	return points


## One more minute of play today. Returns the points for it, mostly 0.
func play_minute(id: String, day: String) -> int:
	var p := player(id)
	if p.is_empty():
		return 0
	var today = p.get("today")
	var minutes := 1
	if today is Array and today.size() == 2 and str(today[0]) == day:
		minutes += int(today[1])
	p["today"] = [day, minutes]
	save()
	return earn(id, Points.for_minute(minutes))


## Points, cups and stars of these players go back to zero, here and (when they next meet) on paired PCs.
func back_to_zero(ids: Array) -> void:
	for id in ids:
		var p := player(id)
		if not p.is_empty():
			_new_round(p, maxi(int(Time.get_unix_time_from_system()), p["round"] + 1))
	save()


func _new_round(p: Dictionary, when: int) -> void:
	p["round"] = when
	p["earned"] = {}
	p["more"] = {}
	p.erase("today")
	p.erase("again")


func _merge_points(p: Dictionary, when: int, earned: Dictionary, more: Dictionary) -> bool:
	if when < p["round"]:
		return false
	var news: bool = when > p["round"]
	if news:
		_new_round(p, when)
	for part in [["earned", _clean_earned(earned), MAX_STARS], ["more", _clean_more(more), MAX_PCS]]:
		var mine: Dictionary = p[part[0]]
		for key in part[1]:
			if part[1][key] > mine.get(key, 0) and (mine.has(key) or mine.size() < part[2]):
				mine[key] = part[1][key]
				news = true
	return news


static func _clean_earned(list) -> Dictionary:
	return _clean_numbers(list, MAX_STARS, Points.PER_LEVEL * Points.LEVELS,
		func(key): return key.length() <= 32 and key != "" and key.is_valid_filename())


static func _clean_more(list) -> Dictionary:
	return _clean_numbers(list, MAX_PCS, MAX_POINTS, _is_pc)


static func _is_id(value) -> bool:
	return value is String and value.length() == 16 and value.is_valid_hex_number()


static func _is_pc(value) -> bool:
	return value is String and value.length() == 8 and value.is_valid_hex_number()


static func _clean_numbers(list, room: int, most: int, key_ok: Callable) -> Dictionary:
	var out := {}
	for key in list if list is Dictionary else {}:
		var n = list[key]
		if key is String and key_ok.call(key) and (n is int or n is float) and n >= 1 and n <= most and out.size() < room:
			out[key] = int(n)
	return out


## The island this player was last on, on this PC. Not sent to other PCs.
func last_island(id: String) -> String:
	for p in players:
		if p["id"] == id:
			return str(p.get("island", ""))
	return ""


func set_last_island(id: String, island: String) -> void:
	for p in players:
		if p["id"] == id and p.get("island", "") != island:
			p["island"] = island
			save()


## Takes a player off the list, here and (when they next meet) on paired PCs.
## Islands they made stay.
func remove(id: String) -> void:
	for p in players:
		if p["id"] == id:
			_forget(id, maxi(int(Time.get_unix_time_from_system()), p["changed"] + 1))
			save()
			return


## Players with this name already, for somebody who types it again.
func with_name(player_name: String) -> Array:
	var n := clean_name(player_name).to_lower()
	return players.filter(func(p): return p["name"].to_lower() == n).map(func(p): return p["id"])


## The first two players with the same name, or []. Mostly that is one child: a new Windows
## account knows nobody, so they typed their name again before the PC was linked.
func twins() -> Array:
	for p in players:
		var same := with_name(p["name"])
		if same.size() > 1:
			return same.slice(0, 2)
	return []


## Makes one player of two, here and (when they next meet) on paired PCs. The one with more
## points stays, with the points and today's minutes of both.
func join(a: String, b: String) -> void:
	if a == b or player(a).is_empty() or player(b).is_empty():
		return
	var stay := a if points_of(a) >= points_of(b) else b
	var go := b if stay == a else a
	var p := player(stay)
	var other := player(go)
	for challenge in other["earned"]:
		if p["earned"].has(challenge) or p["earned"].size() < MAX_STARS:
			p["earned"][challenge] = maxi(p["earned"].get(challenge, 0), other["earned"][challenge])
	for one in other["more"]:
		if p["more"].has(one) or p["more"].size() < MAX_PCS:
			p["more"][one] = mini(p["more"].get(one, 0) + other["more"][one], MAX_POINTS)
	time_of(stay).join(time_of(go), PlayTime.today())
	if hours_of(go).on and not hours_of(stay).on:
		hours_of(stay).copy(hours_of(go))
	var when := maxi(int(Time.get_unix_time_from_system()), other["changed"] + 1)
	p["changed"] = maxi(when, p["changed"] + 1)  # joined the other way round on another PC: one of them stays
	_forget(go, when, stay)
	save()


func _forget(id: String, when: int, stay := "") -> void:
	players = players.filter(func(p): return p["id"] != id)
	if current_id == id:
		current_id = "" if player(stay).is_empty() else stay
	removed[id] = when
	_remember_joined(id, stay)
	while removed.size() > REMOVED_TO_KEEP:
		var oldest: String = removed.keys()[0]
		for one in removed:
			if removed[one] < removed[oldest]:
				oldest = one
		removed.erase(oldest)
		joined.erase(oldest)


func _remember_joined(id: String, stay: String) -> void:
	stay = joined.get(stay, stay)
	if stay == "" or stay == id:
		return
	joined[id] = stay
	for one in joined:
		if joined[one] == id and one != stay:
			joined[one] = stay


func choose(id: String) -> void:
	current_id = id
	save()


func can_add() -> bool:
	return players.size() < MAX_PLAYERS


## Adds a player and makes them the current one.
func add(player_name: String, picture: String, photo := "") -> void:
	var n := clean_name(player_name)
	if n == "" or not can_add():
		return
	var id := Crypto.new().generate_random_bytes(8).hex_encode()
	players.append({"id": id, "name": n, "picture": picture, "photo": photo, "color": -1, "color_when": 0,
		"age": AGES[0], "colours": COLOURS[0], "round": 0, "earned": {}, "more": {}, "changed": int(Time.get_unix_time_from_system())})
	# Making a new player is no way around the time.
	var limits := players.map(func(p): return time_of(p["id"]).limit).filter(func(minutes): return minutes > 0)
	if not limits.is_empty():
		time_of(id).set_limit(limits.min(), PlayTime.today())
	for p in [player(current_id)] + players:
		var hours := hours_of(p.get("id", ""))
		if hours.on or hours.closed_until > PlayHours.now():
			hours_of(id).copy(hours)
			break
	choose(id)


func change(id: String, player_name: String, picture: String, photo := "") -> void:
	var n := clean_name(player_name)
	for p in players:
		if p["id"] == id and n != "":
			p["name"] = n
			p["picture"] = picture
			if photo != "":
				p["photo"] = photo
			_mark_changed(p)
			save()


## Goes back to a drawn face. The photo is deleted here now, and on the paired
## PCs when they next meet.
func remove_photo(id: String) -> void:
	for p in players:
		if p["id"] == id and p["photo"] != "":
			p["photo"] = ""
			if p["picture"] == PHOTO:
				p["picture"] = _free_face(id)
			_mark_changed(p)
			save()


func _mark_changed(p: Dictionary) -> void:
	p["changed"] = maxi(int(Time.get_unix_time_from_system()), p["changed"] + 1)


func _free_face(id: String) -> String:
	var taken := taken_pictures(id)
	for face in PICTURES:
		if not taken.has(face):
			return face
	return PICTURES[0]


## Pictures other players already have; `id` is the one who is choosing.
func taken_pictures(id: String) -> Array[String]:
	var out: Array[String] = []
	for p in players:
		if p["id"] != id:
			out.append(p["picture"])
	return out


## The list as sent to a paired PC. A removed player has no name; instead of the picture comes
## who they were joined with, or "".
func to_message() -> Array:
	var out := []
	for p in players:
		out.append([p["id"], p["name"], p["picture"], p["changed"], p["photo"], p["age"], p["colours"],
			p["round"], p["earned"], p["more"], p["color"], p["color_when"], time_of(p["id"]).to_array(), hours_of(p["id"]).to_array()])
	for id in removed:
		out.append([id, "", joined.get(id, ""), removed[id], "", "", "", 0, {}, {}, -1, 0, [], []])
	out.append(["settings", settings.to_dict()])
	return out


## Adds what another PC knows. Returns true if something here changed.
func merge(list: Array) -> bool:
	var news := false
	for one in list:
		if one is Array and one.size() == 2 and one[0] is String and one[0] == "settings":
			news = settings.merge(one[1]) or news
			continue
		if not (one is Array) or one.size() != 14 or not (one[0] is String) or not (one[1] is String) \
				or not (one[2] is String) or not (one[3] is int) or not (one[4] is String) or not (one[5] is String) or not (one[6] is String) \
				or not (one[7] is int) or not (one[8] is Dictionary) or not (one[9] is Dictionary) \
				or not (one[10] is int) or not (one[11] is int) or one[10] < -1 or one[10] >= NetProtocol.COLORS.size():
			continue
		if not _is_id(one[0]):
			continue
		if one[1] == "":
			news = _merge_removed(one[0], one[3], one[2] if _is_id(one[2]) and one[2] != one[0] else "") or news
			continue
		if clean_name(one[1]) == "" or not one[5] in AGES or not one[6] in COLOURS or one[3] <= removed.get(one[0], -1) \
				or (one[4] != "" and not _is_photo_name(one[4])) or not _is_picture(one[2], one[4]):
			continue
		var known := false
		for p in players:
			if p["id"] == one[0]:
				known = true
				news = _merge_points(p, one[7], one[8], one[9]) or news  # whoever changed what
				news = time_of(one[0]).merge(one[12], PlayTime.today()) or news
				news = hours_of(one[0]).merge(one[13]) or news
				if one[11] > p["color_when"]:
					p["color"] = one[10]
					p["color_when"] = one[11]
					news = true
				if one[3] > p["changed"]:
					p["name"] = clean_name(one[1])
					p["picture"] = one[2]
					p["photo"] = one[4]
					p["age"] = one[5]
					p["colours"] = one[6]
					p["changed"] = one[3]
					news = true
		if not known and can_add():
			players.append({"id": one[0], "name": clean_name(one[1]), "picture": one[2],
				"changed": one[3], "photo": one[4], "age": one[5], "colours": one[6],
				"round": maxi(0, one[7]), "earned": _clean_earned(one[8]), "more": _clean_more(one[9]),
				"color": one[10], "color_when": one[11]})
			time_of(one[0]).merge(one[12], PlayTime.today())
			hours_of(one[0]).merge(one[13])
			joined.erase(one[0])
			removed.erase(one[0])  # changed on another PC after it was removed
			news = true
	if news:
		save()
	return news


func _merge_removed(id: String, when: int, stay: String) -> bool:
	if when <= removed.get(id, -1):
		if stay == "" or when != removed[id] or joined.has(id):
			return false
		_remember_joined(id, stay)  # heard first from a PC that does not know about joining
		return true
	for p in players:
		if p["id"] == id and p["changed"] >= when:
			return false
	_forget(id, when, stay)
	return removed.has(id)  # false if it was too old to keep


# ---------- photos ----------

static func _is_photo_name(value) -> bool:
	return value is String and value.length() == 32 and value.is_valid_hex_number() and value == value.to_lower()


static func _is_picture(value, photo: String) -> bool:
	return value is String and (PICTURES.has(value) or (value == PHOTO and photo != ""))


func _photo_path(photo: String) -> String:
	return _photo_dir.path_join(photo + ".png")


## Keeps a PHOTO_SIZE square picture and returns its name, for add() or change().
func save_photo(image: Image) -> String:
	image.convert(Image.FORMAT_RGB8)
	var photo := _name_for(image.get_data())
	DirAccess.make_dir_recursive_absolute(_photo_dir)
	if image.save_png(_photo_path(photo)) != OK:
		push_warning("Could not save " + _photo_path(photo))
		return ""
	return photo


static func _name_for(pixels: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(pixels)
	return h.finish().hex_encode().left(32)


## Photos in the list that this PC does not have yet.
func missing_photos() -> Array:
	var out := []
	for p in players:
		if p["photo"] != "" and not out.has(p["photo"]) and not FileAccess.file_exists(_photo_path(p["photo"])):
			out.append(p["photo"])
	return out


## The plain pixels of a photo, to send to a paired PC. Empty if it is not here.
func photo_pixels(photo) -> PackedByteArray:
	for p in players:
		if photo is String and photo != "" and p["photo"] == photo:
			var image := _load_photo(photo)
			return image.get_data() if image else PackedByteArray()
	return PackedByteArray()


## Keeps a photo from a paired PC. True if it was missing and arrived whole.
## Plain pixels, so there is no picture file from elsewhere to open.
func receive_photo(pixels) -> bool:
	if not (pixels is PackedByteArray) or pixels.size() != PHOTO_BYTES or not missing_photos().has(_name_for(pixels)):
		return false
	return save_photo(Image.create_from_data(PHOTO_SIZE, PHOTO_SIZE, false, Image.FORMAT_RGB8, pixels)) != ""


func _load_photo(photo: String) -> Image:
	if not FileAccess.file_exists(_photo_path(photo)):
		return null
	var image := Image.load_from_file(_photo_path(photo))
	if image == null or image.get_size() != Vector2i(PHOTO_SIZE, PHOTO_SIZE):
		return null
	image.convert(Image.FORMAT_RGB8)
	return image


## The photo cut to a circle with a dark edge, or null if it is not here (yet).
func round_photo(photo: String) -> Texture2D:
	if photo == "":
		return null
	if not _round_photos.has(photo):
		var image := _load_photo(photo)
		if image == null:
			return null
		image.convert(Image.FORMAT_RGBA8)
		var middle := Vector2.ONE * (PHOTO_SIZE - 1) / 2.0
		for y in PHOTO_SIZE:
			for x in PHOTO_SIZE:
				var d := middle.distance_to(Vector2(x, y))
				if d > PHOTO_SIZE / 2.0 - 6.0:
					image.set_pixel(x, y, Color(Color("1d3557"), clampf(PHOTO_SIZE / 2.0 - d, 0.0, 1.0)))
		image.generate_mipmaps()
		_round_photos[photo] = ImageTexture.create_from_image(image)
	return _round_photos[photo]


func _delete_unused_photos() -> void:
	if not DirAccess.dir_exists_absolute(_photo_dir):
		return
	var used := {}
	for p in players:
		used[p["photo"]] = true
	for file in DirAccess.get_files_at(_photo_dir):
		var photo := file.get_basename()
		if file.get_extension() == "png" and _is_photo_name(photo) and not used.has(photo):
			DirAccess.remove_absolute(_photo_path(photo))
			_round_photos.erase(photo)


## Letters of any language, digits, spaces, - and '. Also used for names that
## arrive from other PCs, so nothing odd can appear on screen.
static func clean_name(text: String) -> String:
	var out := ""
	for ch in text.left(100):
		if is_name_letter(ch):
			out += ch
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges().left(MAX_NAME).strip_edges()


static func is_name_letter(ch: String) -> bool:
	var c := ch.unicode_at(0)
	if ch in [" ", "-", "'"] or (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
		return true
	# Accented and non-Latin letters, but no symbols or invisible characters.
	return (c >= 0xC0 and c < 0x2000 and c != 0xD7 and c != 0xF7 and c != 0x061C and c != 0x180E) or (c >= 0x3040 and c < 0xD7A4)
