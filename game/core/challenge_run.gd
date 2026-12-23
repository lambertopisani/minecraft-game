class_name ChallengeRun
extends RefCounted
## One challenge that a child is doing: counts what is done and knows where on
## the island it happens. Nothing here can be failed and there is no clock; it
## only looks at what is there, so taking blocks away again is fine too.

const MAX_MINE := 600
const NEAR_FLOWER := 2.3  # an animal this close has arrived
const ON_PLATE := 1.1
const PLATE_GAP := 8
const FILL_REACH := 9.0  # a see-through block can be a little further away than others
const PAINT_REACH := 26.0  # so the whole picture is in view while painting
const STAND_BACK := 9  # blocks between a wall to paint on and the player, or more

var challenge: Dictionary
var goal: Dictionary
var world: VoxelWorld
var progress := 0
var total := 1
## Corner of the blueprint or first plate, the flower for an animal, the nearest water.
var anchor := Vector3i(-1, -1, -1)
var mine := {}  # blocks this player put down since the start: position -> block
var petted := {}  # kinds of animals
## Where the best try is: the foot of the tower, or the corner inside the fence and its size.
var best := {}
## In a shared build every player has their own part: number `rank` of `players`.
var rank := 0
var players := 1
## True: the child picks the colours. False: they copy the ones that are shown.
var free := true
var step := 0  # the layer that is being built, from 1
var steps := 1
var _wanted := {}  # of a build or a picture: position from the corner -> block
var _todo := {}


func _init(p_challenge: Dictionary, p_world: VoxelWorld) -> void:
	challenge = p_challenge
	goal = p_challenge["goal"]
	world = p_world
	match goal["type"]:
		"place":
			total = int(goal["blocks"].values().reduce(func(a, b): return a + b))
		"tower":
			total = int(goal["height"])
		"bridge":
			total = int(goal["length"])
		"pattern":
			total = row().size()
		"fence":
			total = 2 * int(goal["inside"][0] + goal["inside"][1])
		"pet":
			total = int(goal["kinds"])
		"bring":
			total = 2
		"plates":
			total = int(goal["count"])
		"build":
			_wanted = Challenges.blueprint(goal)
			total = _wanted.size() * (2 if goal.has("paint") else 1)
			steps = _size().y
		"paint":
			_wanted = Challenges.blueprint(goal)
			total = maxi(1, _wanted.values().filter(func(b): return b != Blocks.WHITE).size())


func done() -> bool:
	return progress >= total


## All blocks of a "pattern", in order.
func row() -> Array:
	var out := []
	for i in int(goal["times"]):
		for name in goal["row"]:
			out.append(Challenges.block(name))
	return out


## Of a build or a picture, in blocks.
func _size() -> Vector3i:
	var size := Vector3i.ZERO
	for p in _wanted:
		size = size.max(p + Vector3i.ONE)
	return size


## An empty canvas is ready when the child says so.
func is_free_canvas() -> bool:
	return goal.has("canvas")


## True if somebody painted something on it.
func canvas_touched() -> bool:
	return _wanted.keys().any(func(p): return not world.get_block(anchor + p) in [Blocks.WHITE, Blocks.AIR])


## The space it takes up, to look at all of it. No size if it is nowhere.
func box() -> AABB:
	return AABB(Vector3(anchor), Vector3(_size()))


# ---------- where it happens ----------

## Finds a good place near the player. `animals` is [[kind, position], ...].
func choose_place(near: Vector3, animals: Array) -> void:
	match goal["type"]:
		"build":
			anchor = flat_spot(world, near, Vector2i(_size().x, _size().z), 4.0)
		"paint":
			anchor = flat_spot(world, near, Vector2i(_size().x, _stand_back() + 2), 1.0)
		"plates":
			anchor = flat_spot(world, near, Vector2i(PLATE_GAP * (total - 1) + 1, 1), 3.0)
		"bring":
			var kind := Challenges.animal(goal["animal"])
			var avoid := animals.filter(func(a): return a[0] == kind).map(func(a): return a[1])
			anchor = flat_spot(world, near, Vector2i.ONE, 7.0, avoid)
		"bridge":
			anchor = nearest_water(world, near)
	check()


## The corner of a level piece of land, just above the ground, not further from
## the player than needed. Away from everything in `avoid`.
static func flat_spot(island: VoxelWorld, near: Vector3, size: Vector2i, nearest: float, avoid := []) -> Vector3i:
	var heights := {}
	var best_spot := Vector3i(near.floor())
	var best_score := INF
	for ring in 16:
		var far := nearest + maxf(size.x, size.y) / 2.0 + ring * 2.0
		if best_score <= far:
			break  # further away cannot be better
		for i in 16:
			var c := near + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * far
			var corner := Vector2i(floori(c.x - size.x / 2.0), floori(c.z - size.y / 2.0))
			var low := 1000
			var high := -1
			for z in size.y:
				for x in size.x:
					var y := _ground(island, corner + Vector2i(x, z), heights)
					low = mini(low, y)
					high = maxi(high, y)
			if low < 0:
				continue
			var score := far + (high - low) * 12.0 + absf(high - near.y) * 0.5
			for a in avoid:
				if Vector2(a.x - c.x, a.z - c.z).length() < 7.0:
					score += 20.0
			if score < best_score:
				best_score = score
				best_spot = Vector3i(corner.x, high + 1, corner.y)
	return best_spot


## Height of the ground, or -1 where nobody should build: in water, in a tree, on
## something that was built before, or off the island.
static func _ground(island: VoxelWorld, at: Vector2i, known: Dictionary) -> int:
	if not known.has(at):
		var y := island.surface_y(at.x, at.y) if island.in_bounds_xyz(at.x, 0, at.y) else -1
		if y < 0 or y > Chunk.SIZE_Y - 12 or island.get_block_xyz(at.x, y + 1, at.y) == Blocks.WATER \
				or not island.get_block_xyz(at.x, y, at.y) in [Blocks.GRASS, Blocks.DIRT, Blocks.SAND, Blocks.SNOW]:
			y = -1
		known[at] = y
	return known[at]


static func nearest_water(island: VoxelWorld, near: Vector3) -> Vector3i:
	for far in range(2, 180, 3):
		for i in 24:
			var c := near + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0) * far
			var cell := Vector3i(floori(c.x), TerrainGen.SEA_LEVEL, floori(c.z))
			if island.in_bounds(cell) and island.get_block(cell) == Blocks.WATER:
				return cell
	return Vector3i(-1, -1, -1)


## Middle of a plate, on the ground.
func plate(i: int) -> Vector3:
	var x := anchor.x + i * PLATE_GAP
	return Vector3(x + 0.5, anchor.y, anchor.z + 0.5)


## What this player can fill in now: position -> block. If there is a block in
## that place already, it only needs its colour.
func todo() -> Dictionary:
	return _todo


## All that is not finished yet, whoever it is for: position -> block.
func missing() -> Dictionary:
	var out := {}
	for p in _wanted:
		if not _is_right(world.get_block(anchor + p), _wanted[p]):
			out[anchor + p] = _wanted[p]
	return out


## In a model any block will do if the colours are free, and on a wall any paint.
## When one child builds and the other paints, the paint has to be the one shown,
## because otherwise nobody could tell what was painted already.
func _is_right(there: int, wanted: int) -> bool:
	if not free or goal.has("paint"):
		return there == wanted
	return there != Blocks.WHITE and Challenges.is_paint(there) if goal["type"] == "paint" else Blocks.is_solid(there)


## Can this player build, or paint, in a build that needs both?
func builds() -> bool:
	return players < 2 or rank % 2 == 0


func paints() -> bool:
	return players < 2 or rank % 2 == 1


## Goes through the blueprint: what is done, and what comes next. A model is built
## layer by layer from the ground, like the pages of a building kit.
func _check_build() -> void:
	progress = 0
	_todo = {}
	step = steps
	for p in _wanted:
		var there := world.get_block(anchor + p)
		if goal.has("paint"):
			progress += int(Blocks.is_solid(there)) + int(there == _wanted[p])
		elif _is_right(there, _wanted[p]):
			progress += 1
		if not Blocks.is_solid(there):
			step = mini(step, p.y + 1)
	for p in _wanted:
		var solid := Blocks.is_solid(world.get_block(anchor + p))
		if _is_right(world.get_block(anchor + p), _wanted[p]):
			continue
		if (solid and paints()) or (not solid and builds() and p.y == step - 1):
			_todo[anchor + p] = _wanted[p]


func _check_paint() -> void:
	progress = 0
	_todo = {}
	for p in _wanted:
		var there := world.get_block(anchor + p)
		if _wanted[p] == Blocks.WHITE or is_free_canvas():
			continue
		if _is_right(there, _wanted[p]):
			progress += 1
		else:
			_todo[anchor + p] = _wanted[p]


## The see-through block or square to paint in front of the player, so it can be
## filled in directly, also in mid-air: {"pos", "distance", "paint"} or {}.
func aim(eye: Vector3, direction: Vector3) -> Dictionary:
	if goal["type"] == "paint":
		var hit = box().intersects_ray(eye, direction)
		if hit == null or eye.distance_to(hit) > PAINT_REACH:
			return {}
		var cell := Vector3i((hit + direction * 0.01).floor()).clamp(anchor, anchor + _size() - Vector3i.ONE)
		var solid := Blocks.is_solid(world.get_block(cell))
		if not solid and eye.distance_to(hit) > FILL_REACH:
			return {}
		return {"pos": cell, "distance": eye.distance_to(hit), "paint": solid}
	var found := {}
	if goal["type"] == "build":
		var nearest := FILL_REACH
		for p in _todo:
			var there := Blocks.is_solid(world.get_block(p))
			if there and not Challenges.is_paint(_todo[p]):
				continue  # paint cannot make this one: take the block away first
			var hit = AABB(Vector3(p), Vector3.ONE).intersects_ray(eye, direction)
			if hit != null and eye.distance_to(hit) < nearest:
				nearest = eye.distance_to(hit)
				found = {"pos": p, "distance": nearest, "paint": there}
	return found


## How far from the wall the whole picture is in view: tall ones need more room.
func _stand_back() -> int:
	return maxi(STAND_BACK, _size().y + 1)


## Where to stand to see all of it: [position, yaw, pitch]. A picture is looked at
## from the front. A model has four sides, and one without a tree in front is best.
func view_point() -> Array:
	var size := _size()
	var middle := Vector3(anchor) + Vector3(size) / 2.0
	var painting: bool = goal["type"] == "paint"
	var best := []
	var least := INF
	for side in 1 if painting else 4:
		var yaw := side * PI / 2.0
		var deep := (size.z if side % 2 == 0 else size.x) / 2.0
		for away in [_stand_back()] if painting else [4, 3, 5, 6, 7]:
			var at := middle + Vector3(0, 0, deep + away + 0.5).rotated(Vector3.UP, yaw)
			at.x = clampf(at.x, 1.0, world.size_x() - 1.0)
			at.z = clampf(at.z, 1.0, world.size_z() - 1.0)
			var ground := _ground(world, Vector2i(floori(at.x), floori(at.z)), {})
			at.y = maxf(world.surface_y(floori(at.x), floori(at.z)) + 1.0, anchor.y)
			var bad := side * 0.5 + absf(away - 4) + absf(at.y - anchor.y) * 3.0 + (0.0 if ground >= 0 else 30.0)
			var eye := at + Vector3(0, 1.6, 0)
			var wide := (size.x if side % 2 == 0 else size.z) * 0.45
			for part in [-1.0, -0.5, 0.0, 0.5, 1.0]:  # a tree in front of any part of it
				var goal_point := Vector3(middle.x, eye.y, middle.z) + Vector3(wide * part, 0, deep).rotated(Vector3.UP, yaw)
				for i in range(1, away * 2):
					var p := eye.lerp(goal_point, i / (away * 2.0))
					if Blocks.is_solid(world.get_block(Vector3i(p.floor()))):
						bad += 8.0
						break
			if bad < least:
				least = bad
				best = [at, yaw, 0.2 if painting else -0.15]
	return best


# ---------- what happens ----------

## A block changed. `by_me`: this player put it there.
func on_block(pos: Vector3i, id: int, by_me: bool) -> void:
	if by_me and id != Blocks.AIR and mine.size() < MAX_MINE:
		mine[pos] = id
	elif not mine.erase(pos) and not goal["type"] in ["build", "paint"]:
		return
	check()


func on_pet(kind: int) -> void:
	petted[kind] = true
	check()


## `animals`: [[kind, position], ...]. `people`: where the players stand.
func look(animals: Array, people: Array) -> void:
	if goal["type"] == "bring" and progress > 0:
		var kind := Challenges.animal(goal["animal"])
		var flower := Vector3(anchor) + Vector3(0.5, 0, 0.5)
		progress = 1
		for a in animals:
			if a[0] == kind and Vector2(a[1].x - flower.x, a[1].z - flower.z).length() < NEAR_FLOWER:
				progress = 2
	elif goal["type"] == "plates":
		progress = plates_taken(people).size()


## Numbers of the plates somebody stands on.
func plates_taken(people: Array) -> Array:
	return range(total).filter(func(i): return people.any(func(p):
		var away: Vector3 = p - plate(i)
		return Vector2(away.x, away.z).length() < ON_PLATE and absf(away.y) < 2.5))


## Counts again.
func check() -> void:
	match goal["type"]:
		"place":
			progress = 0
			for name in goal["blocks"]:
				progress += mini(mine.values().count(Challenges.block(name)), int(goal["blocks"][name]))
		"tower":
			_check_tower()
		"bridge":
			_check_bridge()
		"pattern":
			_check_pattern()
		"fence":
			_check_fence()
		"pet":
			progress = mini(petted.size(), total)
		"bring":
			if progress == 0 and petted.has(Challenges.animal(goal["animal"])):
				progress = 1
		"build":
			_check_build()
		"paint":
			_check_paint()


func _check_tower() -> void:
	progress = 0
	for foot in mine:
		if mine.has(foot + Vector3i.DOWN):
			continue
		var n := 1
		while mine.has(foot + Vector3i.UP * n):
			n += 1
		if n > progress:
			progress = n
			best = {"foot": foot}


## Blocks in a straight, level line with water below them, or pillars in it.
func _check_bridge() -> void:
	progress = 0
	var over := {}
	for p in mine:
		var below: Vector3i = p + Vector3i.DOWN
		while below.y > 0 and (mine.has(below) or world.get_block(below) == Blocks.AIR):
			below.y -= 1
		if world.get_block(below) == Blocks.WATER:
			over[p] = true
	for p in over:
		for way in [Vector3i(1, 0, 0), Vector3i(0, 0, 1)]:
			var n := 1
			while over.has(p + way * n):
				n += 1
			progress = maxi(progress, n)


func _check_pattern() -> void:
	progress = 0
	var wanted := row()
	for p in mine:
		for way in Robot.STEPS + [Vector3i.UP]:
			var n := 0
			while n < wanted.size() and mine.get(p + way * n, Blocks.AIR) == wanted[n]:
				n += 1
			progress = maxi(progress, n)


## Every block of the fence votes for the gardens it could belong to. Hills do not
## matter, and the corners may stay open.
func _check_fence() -> void:
	progress = 0
	var posts := {}
	for p in mine:
		posts[Vector2i(p.x, p.z)] = true
	for turned in [false, true]:
		var w := int(goal["inside"][1 if turned else 0])
		var d := int(goal["inside"][0 if turned else 1])
		var ring: Array[Vector2i] = []
		for x in w:
			ring.append_array([Vector2i(x, -1), Vector2i(x, d)])
		for z in d:
			ring.append_array([Vector2i(-1, z), Vector2i(w, z)])
		var votes := {}
		for post in posts:
			for r in ring:
				var corner: Vector2i = post - r
				votes[corner] = votes.get(corner, 0) + 1
		for corner in votes:
			var n: int = votes[corner]
			if n == total and _inside(corner, w, d).any(func(c): return posts.has(c)):
				n -= 1  # a garden needs room
			if n > progress:
				progress = n
				best = {"garden": _inside(corner, w, d)}


static func _inside(corner: Vector2i, w: int, d: int) -> Array:
	var out := []
	for z in d:
		for x in w:
			out.append(corner + Vector2i(x, z))
	return out


# ---------- saving ----------

func to_dict() -> Dictionary:
	return {"id": challenge["id"], "anchor": [anchor.x, anchor.y, anchor.z], "petted": petted.keys(),
		"mine": mine.keys().map(func(p): return [p.x, p.y, p.z])}


## Null if the challenge is not in the game any more.
static func from_dict(d, island: VoxelWorld) -> ChallengeRun:
	if not (d is Dictionary) or not (d.get("id") is String) or Challenges.get_one(d["id"]).is_empty():
		return null
	var run := ChallengeRun.new(Challenges.get_one(d["id"]), island)
	var at = _cell(d.get("anchor"))
	if at != null:
		run.anchor = at
	for one in d.get("mine") if d.get("mine") is Array else []:
		var p = _cell(one)
		if p != null and island.get_block(p) != Blocks.AIR and run.mine.size() < MAX_MINE:
			run.mine[p] = island.get_block(p)
	for kind in d.get("petted") if d.get("petted") is Array else []:
		if kind is float or kind is int:
			run.petted[int(kind)] = true
	run.check()
	return run


static func _cell(value):
	if value is Array and value.size() == 3 and value.all(func(n): return (n is float or n is int) and is_finite(n)):
		return Vector3i(int(value[0]), int(value[1]), int(value[2]))
	return null
