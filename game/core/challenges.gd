class_name Challenges
extends RefCounted
## The list of learning challenges. Each one is a file in res://challenges/, so a
## new challenge needs no code: copy a file, change it, start the game. What can
## go in a file is explained in docs/challenges.md.

const FOLDER := "res://challenges"
const AREAS: Array[String] = ["maths", "science", "engineering", "programming", "creativity", "together"]
const MAX_CANVAS := 12
const ROBOT_CARDS: Array[String] = [
	"up", "down", "left", "right", "forward", "turn_left", "turn_right", "block", "loop", "wall_turn",
]

static var _all := {}  # id (the name of the file) -> challenge


static func all() -> Dictionary:
	if _all.is_empty():
		for file in DirAccess.get_files_at(FOLDER):
			if not file.ends_with(".json"):
				continue
			var c = JSON.parse_string(FileAccess.get_file_as_string(FOLDER.path_join(file)))
			var wrong := problem(c)
			if wrong != "":
				push_warning("Challenge %s is left out: %s" % [file, wrong])
				continue
			c["id"] = file.get_basename()
			_all[c["id"]] = c
			Words.extra[c["say"]["en"]] = c["say"]["es"]
	return _all


static func get_one(id: String) -> Dictionary:
	return all().get(id, {})


## The three pages: pictures to paint, models to build, and all the rest.
static func page_of(c: Dictionary) -> String:
	return c["goal"]["type"] if c["goal"]["type"] in ["paint", "build"] else "more"


## What is on one of those pages for a "little" or a "big" player, in order.
## Everybody gets all pictures and all models; only the rest differs by age.
## Without animals on the island, the ones that need them are left out.
static func on_page(page: String, age: String, animals_here := true) -> Array:
	return for_age(age).filter(func(c): return page_of(c) == page and (animals_here or not c["goal"]["type"] in ["pet", "bring"]))


static func for_age(age: String) -> Array:
	var out := all().values().filter(func(c): return c["age"].has(age) or page_of(c) != "more")
	out.sort_custom(func(a, b): return a["order"] < b["order"])
	return out


static func is_together(c: Dictionary) -> bool:
	return c.get("together", false)


## Block with this name in a file, such as "red" or "tree trunk". -1 if there is none.
static func block(name) -> int:
	for id in Blocks.PALETTE:
		if Blocks.display_name(id).to_lower() == name:
			return id
	return -1


static func animal(name) -> int:
	for kind in Animals.KINDS.size():
		if Animals.display_name(kind).to_lower() == name:
			return kind
	return -1


## The blocks of a "build" or "paint" goal: place from the corner -> block.
static func blueprint(goal: Dictionary) -> Dictionary:
	var out := {}
	if goal["type"] == "paint":
		var size := canvas_size(goal)
		for y in size.y:
			for x in size.x:
				var letter: String = goal["picture"][size.y - 1 - y][x] if goal.has("picture") else "."
				out[Vector3i(x, y, 0)] = block(goal["colours"][letter]) if letter != "." else Blocks.WHITE
		return out
	for y in goal["layers"].size():
		for z in goal["layers"][y].size():
			var row: String = goal["layers"][y][z]
			for x in row.length():
				if goal["colours"].has(row[x]):
					out[Vector3i(x, y, z)] = block(goal["colours"][row[x]])
	return out


## Width and height of the wall to paint on.
static func canvas_size(goal: Dictionary) -> Vector2i:
	if goal.has("picture"):
		return Vector2i(goal["picture"][0].length(), goal["picture"].size())
	return Vector2i(int(goal["canvas"][0]), int(goal["canvas"][1]))


# ---------- checking a file ----------

## "" if the challenge can be used, otherwise what is wrong with it.
static func problem(c) -> String:
	if not (c is Dictionary) or not (c.get("goal") is Dictionary) or not (c.get("say") is Dictionary):
		return "it needs age, order, area, say and goal, in correct JSON"
	if not (c.get("age") is Array) or c["age"].is_empty() or c["age"].any(func(a): return not a in ProfileService.AGES):
		return "age is a list with little, big or both"
	if not (c.get("order") is float) or not c.get("area") in AREAS:
		return "order is a number, and area one of " + ", ".join(AREAS)
	if not _level_ok(c.get("level")):
		return "level is 1 to %d, or one for little and one for big" % Points.LEVELS
	for language in Words.NAMES:
		if not (c["say"].get(language) is String) or c["say"][language] == "":
			return "nothing to say in " + language
	return _goal_problem(c["goal"], is_together(c))


static func _goal_problem(g: Dictionary, together: bool) -> String:
	if together != (g.get("type") == "plates") and g.get("type") != "build":
		return "only plates and build can be together"
	match g.get("type"):
		"place":
			if not (g.get("blocks") is Dictionary) or g["blocks"].is_empty():
				return "blocks says how many of each"
			for name in g["blocks"]:
				if block(name) < 0:
					return "there is no block called %s" % name
				if not _whole(g["blocks"][name], 1, 40):
					return "1 to 40 of a block"
		"tower":
			if not _whole(g.get("height"), 2, 30):
				return "height is 2 to 30"
		"bridge":
			if not _whole(g.get("length"), 2, 30):
				return "length is 2 to 30"
		"pattern":
			if not (g.get("row") is Array) or g["row"].is_empty() or not _whole(g.get("times"), 1, 10):
				return "row is a list of blocks, times how often it repeats"
			for name in g["row"]:
				if block(name) < 0:
					return "there is no block called %s" % name
		"fence":
			if not (g.get("inside") is Array) or g["inside"].size() != 2 or g["inside"].any(func(n): return not _whole(n, 1, 12)):
				return "inside is two numbers, 1 to 12"
		"pet":
			if not _whole(g.get("kinds"), 1, Animals.KINDS.size()):
				return "kinds is 1 to %d" % Animals.KINDS.size()
		"bring":
			if animal(g.get("animal")) < 0 or Animals.KINDS[animal(g["animal"])]["swims"]:
				return "animal is one that walks"
		"plates":
			if not _whole(g.get("count"), 2, NetProtocol.MAX_PLAYERS):
				return "count is 2 to %d" % NetProtocol.MAX_PLAYERS
		"build":
			return _build_problem(g)
		"paint":
			return _paint_problem(g)
		"robot":
			return _robot_problem(g)
		_:
			return "there is no goal of type %s" % g.get("type")
	return ""


static func _build_problem(g: Dictionary) -> String:
	if not (g.get("colours") is Dictionary) or not (g.get("layers") is Array) or g["layers"].is_empty():
		return "build needs colours and layers"
	for letter in g["colours"]:
		if block(g["colours"][letter]) < 0 or not Blocks.is_solid(block(g["colours"][letter])):
			return "there is no solid block called %s" % g["colours"][letter]
	for layer in g["layers"]:
		if not (layer is Array) or layer.any(func(row): return not (row is String)):
			return "a layer is a list of rows of letters"
	return "" if not blueprint(g).is_empty() else "there is nothing to build"


static func _paint_problem(g: Dictionary) -> String:
	if g.has("canvas"):
		if not (g["canvas"] is Array) or g["canvas"].size() != 2 or g["canvas"].any(func(n): return not _whole(n, 2, MAX_CANVAS)):
			return "canvas is a width and a height, 2 to %d" % MAX_CANVAS
		return ""
	if not (g.get("colours") is Dictionary) or not (g.get("picture") is Array) or g["picture"].is_empty() \
			or g["picture"].size() > MAX_CANVAS:
		return "paint needs colours and a picture of at most %d rows, or a canvas" % MAX_CANVAS
	for letter in g["colours"]:
		if not is_paint(block(g["colours"][letter])):
			return "there is no colour called %s" % g["colours"][letter]
	for row in g["picture"]:
		if not (row is String) or row.length() != g["picture"][0].length() or row.length() > MAX_CANVAS:
			return "all rows of the picture are equally long, at most %d" % MAX_CANVAS
		for letter in row:
			if letter != "." and not g["colours"].has(letter):
				return "the letter %s has no colour" % letter
	return ""


## The coloured blocks, which are a group of the picture bar.
static func is_paint(id: int) -> bool:
	return Blocks.group_of(Blocks.PALETTE.find(id)) == Blocks.COLOURS


static func _robot_problem(g: Dictionary) -> String:
	if not (g.get("map") is Array) or g["map"].is_empty() or g["map"].any(func(row): return not (row is String)):
		return "map is a list of rows"
	var text := "".join(g["map"])
	if text.count("R") != 1:
		return "the map has one R, where the robot starts"
	if not text.contains("F") and not ["1", "2", "3"].any(func(n): return text.contains(n)):
		return "the map needs an F or numbers"
	if not g.get("facing") in Robot.SIDES:
		return "facing is up, right, down or left"
	if not (g.get("cards") is Array) or g["cards"].is_empty() or g["cards"].any(func(card): return not card in ROBOT_CARDS):
		return "cards are some of " + ", ".join(ROBOT_CARDS)
	if g.has("slots") and not _whole(g["slots"], 1, Robot.MAX_SLOTS):
		return "slots is 1 to %d" % Robot.MAX_SLOTS
	return ""


static func _level_ok(l) -> bool:
	if l is Dictionary:
		return l.size() == ProfileService.AGES.size() and ProfileService.AGES.all(func(a): return _whole(l.get(a), 1, Points.LEVELS))
	return _whole(l, 1, Points.LEVELS)


static func _whole(n, least: int, most: int) -> bool:
	return n is float and n == floorf(n) and n >= least and n <= most
