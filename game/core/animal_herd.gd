class_name AnimalHerd
extends RefCounted
## All the animals of one island: where they are and what they do.
##
## They stroll near their home, eat grass, and sleep at night. An animal that was
## petted follows that player for a while; where it stops is its new home, so
## children can bring animals to a place they built. Nothing can hurt an
## animal: it floats in water, and climbs out of a block placed on it.
##
## Only the PC that owns the island runs this. state() is what everybody draws,
## and also exactly what visitors are sent.

enum { STANDING, EATING, SLEEPING }

const STEP := 1.0 / 15.0
const FIELDS := 6  # numbers per animal in state()
const MAX_ANIMALS := 40
const GRAVITY := 22.0
const HOP_SPEED := 8.0  # just over one block
const FOLLOW_SECONDS := 40.0
const FOLLOW_SPEED := 3.6
const FOLLOW_GAP := 2.2
const FOLLOW_LOST := 28.0
const ROAM := 9.0  # how far from home they stroll
const SAFE_DROP := 3
const CAR_NEAR := 4.0  # animals run out of the way of a car
const DODGE_SPEED := 6.0

var world: VoxelWorld
var animals: Array[Dictionary] = []
## Returns where the player in a seat is (Vector3), or null if nobody is there.
var player_at: Callable = func(_slot): return null
## Returns where race cars drive right now.
var cars_at: Callable = func(): return []
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _ground: Array = []  # blocks new animals are put on


func _init(p_world: VoxelWorld, seed_value := 0) -> void:
	world = p_world
	if seed_value != 0:
		_rng.seed = seed_value


# ---------- settling in ----------

## Puts the first animals on an island: one of each kind near `start`, so nobody
## has to search for them, and the others all over the island.
func populate(start: Vector3, landscape := Landscapes.MEADOW) -> void:
	var living: Dictionary = Landscapes.DEFS[landscape]["animals"]
	_ground = Landscapes.DEFS[landscape]["ground"]
	for kind in living:
		for i in living[kind]:
			var spot = _find_spot(kind, start, 7.0, 22.0, 150) if i == 0 else null
			if spot == null:
				spot = _find_spot(kind, Vector3(world.size_x(), 0, world.size_z()) / 2.0, 0.0, world.size_x() / 2.0, 300)
			if spot != null:
				add(kind, spot, _rng.randf() * TAU)


func _find_spot(kind: int, middle: Vector3, nearest: float, farthest: float, tries: int):
	for i in tries:
		var p := middle + Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(nearest, farthest)
		var cell := Vector3i(p.floor())
		if not world.in_bounds_xyz(cell.x, 0, cell.z):
			continue
		var y := world.surface_y(cell.x, cell.z)
		var at := Vector3(cell.x + 0.5, y + 1.0, cell.z + 0.5)
		if Animals.KINDS[kind].get("in_water", false):
			if world.get_block_xyz(cell.x, y + 1, cell.z) == Blocks.WATER and _shore_near(cell, y + 1):
				return at
		elif world.get_block_xyz(cell.x, y, cell.z) in _ground and world.get_block_xyz(cell.x, y + 1, cell.z) == Blocks.AIR:
			return at
	return null


## Ducks live where children can reach them.
func _shore_near(cell: Vector3i, y: int) -> bool:
	for d in [Vector3i(5, 0, 0), Vector3i(-5, 0, 0), Vector3i(0, 0, 5), Vector3i(0, 0, -5)]:
		if world.surface_y(cell.x + d.x, cell.z + d.z) >= y:
			return true
	return false


func add(kind: int, at: Vector3, yaw := 0.0) -> void:
	animals.append({
		"kind": kind, "pos": at, "yaw": yaw, "home": at, "doing": STANDING, "fall": 0.0, "floor": true,
		"walking": false, "goal": at, "wait": _rng.randf_range(0.5, 5.0), "leader": -1, "follow": 0.0,
		"bedtime": _rng.randf_range(0.1, 0.5),  # they do not all fall asleep at once
	})


# ---------- saving ----------

## For world.json: [[kind, x, y, z, yaw], ...]
func to_list() -> Array:
	var out := []
	for a in animals:
		var p: Vector3 = a["pos"]
		out.append([a["kind"], snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), snappedf(a["yaw"], 0.01)])
	return out


## Skips anything that is not an animal of ours.
func from_list(list: Array) -> void:
	animals.clear()
	for one in list:
		if not (one is Array) or one.size() != 5 or animals.size() >= MAX_ANIMALS \
				or one.any(func(n): return not (n is float or n is int) or not is_finite(n)):
			continue
		var at := Vector3(one[1], one[2], one[3])
		if one[0] >= 0 and one[0] < Animals.KINDS.size() and world.in_bounds(Vector3i(at.floor())):
			add(int(one[0]), at, one[4])


## Six numbers per animal: kind, x, y, z, yaw, what it is doing.
func state() -> PackedFloat32Array:
	var s := PackedFloat32Array()
	for a in animals:
		var p: Vector3 = a["pos"]
		s.append_array(PackedFloat32Array([a["kind"], p.x, p.y, p.z, a["yaw"], a["doing"]]))
	return s


# ---------- living ----------

## The animal wakes up if it was asleep and follows this player for a while.
func pet(index: int, slot: int) -> void:
	var a := animals[index]
	a["leader"] = slot
	a["follow"] = FOLLOW_SECONDS
	a["doing"] = STANDING


## Returns true if anything may have moved.
func tick(delta: float, daylight: float) -> bool:
	_time = minf(_time + delta, STEP * 4)  # after a hitch, do not try to catch up
	var moved := false
	while _time >= STEP:
		_time -= STEP
		moved = true
		var people := []
		for slot in NetProtocol.MAX_PLAYERS:
			var p = player_at.call(slot)
			if p != null:
				people.append(p)
		for a in animals:
			_live(a, daylight, people)
	return moved


func _live(a: Dictionary, daylight: float, people: Array) -> void:
	_climb_out(a)
	var pos: Vector3 = a["pos"]
	var kind := Animals.KINDS[a["kind"]]
	var go := Vector3.ZERO
	var speed: float = kind["speed"]
	a["wait"] -= STEP
	var following: bool = a["follow"] > 0.0
	if following:
		go = _follow(a)
		speed = FOLLOW_SPEED
	elif daylight < a["bedtime"] and (kind["swims"] or not _in_water(pos)):
		a["doing"] = SLEEPING
		a["walking"] = false
	else:
		if a["doing"] == SLEEPING:
			a["doing"] = STANDING
			a["wait"] = _rng.randf_range(0.5, 3.0)
		go = _stroll(a, kind)
	var dodge := _dodge(pos)
	if dodge != Vector3.ZERO:
		go = dodge
		speed = DODGE_SPEED
		following = true  # off the road, whatever is there
	elif go == Vector3.ZERO and a["doing"] != SLEEPING:
		go = _make_room(a, people)
	_move(a, go, speed, kind, following)


func _follow(a: Dictionary) -> Vector3:
	a["follow"] -= STEP
	var leader = player_at.call(a["leader"])
	var way: Vector3 = _flat(leader - a["pos"]) if leader != null else Vector3.ZERO
	if leader == null or way.length() > FOLLOW_LOST or a["follow"] <= 0.0:
		a["follow"] = 0.0
		a["home"] = a["pos"]
		a["walking"] = false
		a["wait"] = 2.0
		return Vector3.ZERO
	if way.length() < FOLLOW_GAP:
		a["yaw"] = lerp_angle(a["yaw"], atan2(-way.x, -way.z), 0.2)  # looks at its friend
		return Vector3.ZERO
	return way.normalized()


func _stroll(a: Dictionary, kind: Dictionary) -> Vector3:
	if not a["walking"] and _in_water(a["pos"]) and not kind["swims"]:
		_walk_to(a, a["home"])  # fell in: swim back
	if a["walking"]:
		var way := _flat(a["goal"] - a["pos"])
		if way.length() > 0.3 and a["wait"] > 0.0:
			return way.normalized()
		a["walking"] = false
		a["wait"] = _rng.randf_range(1.0, 4.0)
	elif a["wait"] <= 0.0:
		if _rng.randf() < 0.45 and a["doing"] != EATING:
			a["doing"] = EATING
			a["wait"] = _rng.randf_range(2.5, 6.0)
		else:
			_walk_to(a, a["home"] + Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(1.0, ROAM))
	return Vector3.ZERO


func _walk_to(a: Dictionary, goal: Vector3) -> void:
	a["doing"] = STANDING
	a["walking"] = true
	a["goal"] = goal
	a["wait"] = 12.0


func _dodge(pos: Vector3) -> Vector3:
	for c in cars_at.call():
		var away := _flat(pos - c)
		if away.length() < CAR_NEAR and absf(pos.y - c.y) < 2.0:
			return away.normalized() if away.length() > 0.01 else Vector3.RIGHT
	return Vector3.ZERO


## Steps aside when a player or another animal stands in the same spot.
func _make_room(a: Dictionary, people: Array) -> Vector3:
	var pos: Vector3 = a["pos"]
	for p in people:
		var away := _flat(pos - p)
		if away.length() < 0.9 and absf(pos.y - p.y) < 1.8:
			return away.normalized() if away.length() > 0.01 else Vector3.RIGHT
	for b in animals:
		if is_same(a, b):
			continue
		var away := _flat(pos - b["pos"])
		if away.length() < 0.8 and absf(pos.y - b["pos"].y) < 1.0:
			return away.normalized() if away.length() > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU)
	return Vector3.ZERO


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


# ---------- moving ----------

func _move(a: Dictionary, go: Vector3, speed: float, kind: Dictionary, brave: bool) -> void:
	var pos: Vector3 = a["pos"]
	if go != Vector3.ZERO:
		a["yaw"] = lerp_angle(a["yaw"], atan2(-go.x, -go.z), 0.35)
		var feet := floori(pos.y + 0.01)
		var tall := ceili(kind["height"])
		if _free_ahead(pos, go, kind["half"] + speed * STEP, feet, tall):
			if brave or not a["floor"] or _good_ground(pos + go * (kind["half"] + 0.3), feet, kind, _in_water(pos), _on_road(pos)):
				pos += go * speed * STEP
			else:
				a["walking"] = false  # water or a cliff: think of something else
				a["wait"] = _rng.randf_range(0.5, 2.0)
		elif a["floor"] and _free_ahead(pos, go, kind["half"] + speed * STEP, feet + 1, tall) \
				and not _solid(pos.x, feet + tall, pos.z):
			a["fall"] = HOP_SPEED
			a["floor"] = false
		elif a["floor"]:
			a["walking"] = false
			a["wait"] = minf(a["wait"], _rng.randf_range(0.5, 2.0))
	if a["fall"] <= 0.0 and _in_water(pos):
		var y := floori(pos.y + 0.2)
		while world.get_block_xyz(floori(pos.x), y + 1, floori(pos.z)) == Blocks.WATER:
			y += 1
		var deep: float = 0.15 if kind["swims"] else kind["height"] * 0.45
		pos.y = move_toward(pos.y, y + 1.0 - ChunkMesher.WATER_DROP - deep, 2.5 * STEP)
		a["fall"] = 0.0
		a["floor"] = true
	else:
		_fall(a, pos, kind)
		pos.y = a["pos"].y
	a["pos"] = pos


## Gravity. Changes the height in a["pos"].
func _fall(a: Dictionary, pos: Vector3, kind: Dictionary) -> void:
	a["fall"] = maxf(a["fall"] - GRAVITY * STEP, -20.0)
	var to: float = pos.y + a["fall"] * STEP
	a["floor"] = false
	if a["fall"] > 0.0:
		if _solid(pos.x, floori(to + kind["height"]), pos.z):
			to = pos.y
			a["fall"] = 0.0
	else:
		for y in range(floori(pos.y - 0.001), floori(to - 0.001) - 1, -1):
			if _solid(pos.x, y, pos.z):
				to = y + 1.0
				a["fall"] = 0.0
				a["floor"] = true
				break
	a["pos"].y = to


func _solid(x: float, y: int, z: float) -> bool:
	return world.blocks_player(floori(x), y, floori(z))


func _in_water(pos: Vector3) -> bool:
	return world.get_block_xyz(floori(pos.x), floori(pos.y + 0.2), floori(pos.z)) == Blocks.WATER


## Looks at three points in front of the body, so shoulders do not cut corners.
func _free_ahead(pos: Vector3, go: Vector3, reach: float, feet: int, tall: int) -> bool:
	for turn in [0.0, 0.7, -0.7]:
		var p := pos + go.rotated(Vector3.UP, turn) * reach
		for y in range(feet, feet + tall):
			if _solid(p.x, y, p.z):
				return false
	return true


## On a stroll, animals stay out of the water and off the road, and do not jump off cliffs.
func _good_ground(p: Vector3, feet: int, kind: Dictionary, swimming: bool, on_road: bool) -> bool:
	if kind["swims"] or swimming:
		return true
	for y in range(feet, feet - SAFE_DROP - 2, -1):
		if world.get_block_xyz(floori(p.x), y, floori(p.z)) == Blocks.WATER:
			return false
		if _solid(p.x, y, p.z):
			return on_road or world.get_block_xyz(floori(p.x), y, floori(p.z)) != Blocks.ROAD
	return false


func _on_road(pos: Vector3) -> bool:
	return world.get_block_xyz(floori(pos.x), floori(pos.y - 0.5), floori(pos.z)) == Blocks.ROAD


## A block was put where the animal stands: it climbs on top.
func _climb_out(a: Dictionary) -> void:
	var pos: Vector3 = a["pos"]
	var y := floori(pos.y + 0.1)
	if not _solid(pos.x, y, pos.z):
		return
	while y < Chunk.SIZE_Y and _solid(pos.x, y, pos.z):
		y += 1
	a["pos"].y = float(y)
	a["fall"] = 0.0
