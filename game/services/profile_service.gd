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
const MAX_STARS := 200

var path: String
## [{"id", "name", "picture": a drawn face or PHOTO, "photo": its file name or "",
## "age": see AGES, "changed": seconds, "island": the island last played on this
## PC, "stars": the challenges they have done, "colours": see COLOURS}]. A photo stays available while a
## drawn face is in use.
var players: Array[Dictionary] = []
var current_id := ""
## Removed players: id -> when (seconds).
var removed := {}

var _photo_dir: String
var _round_photos := {}  # file name -> texture


func _init(root: String = "user://") -> void:
	path = "user://profiles.json" if root == "user://" else root.trim_suffix("/") + "/profiles.json"
	_photo_dir = path.get_base_dir().path_join("photos")
	_load()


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
				kept["stars"] = _clean_stars(one.get("stars"))
				players.append(kept)
		current_id = str(data.get("current", ""))
		if data.get("removed") is Dictionary:
			for id in data["removed"]:
				removed[id] = int(data["removed"][id])
		return


func save() -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_warning("Could not save " + path)
		return
	f.store_string(JSON.stringify({"current": current_id, "players": players, "removed": removed}, "  "))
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


func copies_colours(id: String) -> bool:
	return player(id).get("colours", COLOURS[0]) == "copy"


func set_colours(id: String, colours: String) -> void:
	var p := player(id)
	if not p.is_empty() and colours in COLOURS and p["colours"] != colours:
		p["colours"] = colours
		_mark_changed(p)
		save()


## Ids of the challenges this player has done, on any of the paired PCs.
func stars_of(id: String) -> Array:
	return player(id).get("stars", [])


func add_star(id: String, challenge: String) -> void:
	var p := player(id)
	if not p.is_empty() and not p["stars"].has(challenge) and _clean_stars([challenge]) != []:
		p["stars"].append(challenge)
		save()


static func _clean_stars(list) -> Array:
	var out := []
	for one in list if list is Array else []:
		if one is String and one.length() <= 32 and one.is_valid_filename() and one != "" and not out.has(one) \
				and out.size() < MAX_STARS:
			out.append(one)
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


func _forget(id: String, when: int) -> void:
	players = players.filter(func(p): return p["id"] != id)
	if current_id == id:
		current_id = ""
	removed[id] = when
	while removed.size() > REMOVED_TO_KEEP:
		var oldest: String = removed.keys()[0]
		for one in removed:
			if removed[one] < removed[oldest]:
				oldest = one
		removed.erase(oldest)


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
	players.append({"id": id, "name": n, "picture": picture, "photo": photo,
		"age": AGES[0], "colours": COLOURS[0], "stars": [], "changed": int(Time.get_unix_time_from_system())})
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


## The list as sent to a paired PC. A removed player has no name.
func to_message() -> Array:
	var out := []
	for p in players:
		out.append([p["id"], p["name"], p["picture"], p["changed"], p["photo"], p["age"], p["stars"], p["colours"]])
	for id in removed:
		out.append([id, "", "", removed[id], "", "", [], ""])
	return out


## Adds what another PC knows. Returns true if something here changed.
func merge(list: Array) -> bool:
	var news := false
	for one in list:
		if not (one is Array) or one.size() != 8 or not (one[0] is String) or not (one[1] is String) \
				or not (one[2] is String) or not (one[3] is int) or not (one[4] is String) or not (one[5] is String) or not (one[6] is Array) or not (one[7] is String):
			continue
		if one[0].length() != 16 or not one[0].is_valid_hex_number():
			continue
		if one[1] == "":
			news = _merge_removed(one[0], one[3]) or news
			continue
		if clean_name(one[1]) == "" or not one[5] in AGES or not one[7] in COLOURS or one[3] <= removed.get(one[0], -1) \
				or (one[4] != "" and not _is_photo_name(one[4])) or not _is_picture(one[2], one[4]):
			continue
		var known := false
		for p in players:
			if p["id"] == one[0]:
				known = true
				for star in _clean_stars(one[6]):  # stars add up, whoever changed what
					if not p["stars"].has(star) and p["stars"].size() < MAX_STARS:
						p["stars"].append(star)
						news = true
				if one[3] > p["changed"]:
					p["name"] = clean_name(one[1])
					p["picture"] = one[2]
					p["photo"] = one[4]
					p["age"] = one[5]
					p["colours"] = one[7]
					p["changed"] = one[3]
					news = true
		if not known and can_add():
			players.append({"id": one[0], "name": clean_name(one[1]), "picture": one[2],
				"changed": one[3], "photo": one[4], "age": one[5], "stars": _clean_stars(one[6]), "colours": one[7]})
			removed.erase(one[0])  # changed on another PC after it was removed
			news = true
	if news:
		save()
	return news


func _merge_removed(id: String, when: int) -> bool:
	if when <= removed.get(id, -1):
		return false
	for p in players:
		if p["id"] == id and p["changed"] >= when:
			return false
	_forget(id, when)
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
