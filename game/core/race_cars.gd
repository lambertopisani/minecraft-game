class_name RaceCars
extends RefCounted
## The cars of a race track island: where each one is and who sits in it.
##
## The PC that owns the island decides who gets which car, so two children can
## never sit in the same one. The PC of the child who drives says where that car
## is, so it reacts at once to the keys. state() is what visitors are sent, and
## show() puts it into the RaceCars of their PC.
##
## A car that nobody uses any more drives home to its garage by itself, so there is always
## one to find in the pit lane.

const FIELDS := 7  # numbers per car in state()
const NOBODY := -1
const HOME_SECONDS := 30.0
const HOME_YAW := -1.15  # pointing out of the pit lane
const MAX_LAPS := 999

## "driver" (a seat number or NOBODY), "pos" (on the ground), "yaw", "steer" (-1 to 1), "laps",
## "idle" (seconds since somebody sat in it), "home"
var cars: Array[Dictionary] = []
var world: VoxelWorld


func _init(p_world: VoxelWorld) -> void:
	world = p_world


## One car per team, each in front of its garage.
func park_all() -> void:
	cars.clear()
	for team in RaceTrack.TEAMS.size():
		var home := RaceTrack.parking(world, team)
		cars.append({"driver": NOBODY, "pos": home, "yaw": HOME_YAW, "steer": 0.0, "laps": 0, "idle": 0.0, "home": home})
		_settle(cars[team])


## The car this player drives, or -1.
func car_of(slot: int) -> int:
	for i in cars.size():
		if cars[i]["driver"] == slot:
			return i
	return -1


## False if somebody else was faster.
func sit(slot: int, car: int) -> bool:
	if car < 0 or car >= cars.size() or cars[car]["driver"] != NOBODY:
		return false
	leave(slot)
	cars[car]["driver"] = slot
	cars[car]["laps"] = 0
	return true


func leave(slot: int) -> void:
	var car := car_of(slot)
	if car >= 0:
		cars[car]["driver"] = NOBODY
		cars[car]["idle"] = 0.0
		cars[car]["steer"] = 0.0
		_settle(cars[car])


## The driver's PC says where the car is now.
func move(slot: int, pos: Vector3, yaw: float, steer: float, laps: int) -> void:
	var car := car_of(slot)
	if car < 0 or not pos.is_finite() or not is_finite(yaw) or not is_finite(steer) \
			or not AABB(Vector3.ZERO, Vector3(world.size_x(), Chunk.SIZE_Y * 2.0, world.size_z())).has_point(pos):
		return
	cars[car]["pos"] = pos
	cars[car]["yaw"] = yaw
	cars[car]["steer"] = clampf(steer, -1.0, 1.0)
	cars[car]["laps"] = clampi(laps, 0, MAX_LAPS)


## Only on the PC that owns the island. is_here: seat number -> true if that player is there.
func tick(delta: float, is_here: Callable) -> void:
	for c in cars:
		if c["driver"] != NOBODY:
			if not is_here.call(c["driver"]):
				leave(c["driver"])
			continue
		c["idle"] += delta
		if c["idle"] > HOME_SECONDS and c["pos"].distance_to(c["home"]) > 1.0:
			c["pos"] = c["home"]
			c["yaw"] = HOME_YAW
			c["laps"] = 0
		_settle(c)


## An empty car stands on the ground, also after somebody dug or built there.
func _settle(c: Dictionary) -> void:
	c["pos"] = RaceCar.on_ground(world, c["pos"])


func anybody_drives() -> bool:
	return cars.any(func(c): return c["driver"] != NOBODY)


func state() -> PackedFloat32Array:
	var s := PackedFloat32Array()
	for c in cars:
		var p: Vector3 = c["pos"]
		s.append_array(PackedFloat32Array([c["driver"], p.x, p.y, p.z, c["yaw"], c["steer"], c["laps"]]))
	return s


## On a visitor's PC. my_slot: that player's own car is where this PC says it is.
func show(s: PackedFloat32Array, my_slot: int) -> void:
	if s.size() % FIELDS != 0 or s.size() / FIELDS > RaceTrack.TEAMS.size():
		return
	for n in s:
		if not is_finite(n):
			return
	cars.resize(s.size() / FIELDS)
	for i in cars.size():
		var at := i * FIELDS
		var mine: bool = int(s[at]) == my_slot and cars[i].get("driver", NOBODY) == my_slot
		cars[i]["driver"] = int(s[at])
		if mine:
			continue
		cars[i]["pos"] = Vector3(s[at + 1], s[at + 2], s[at + 3])
		cars[i]["yaw"] = s[at + 4]
		cars[i]["steer"] = clampf(s[at + 5], -1.0, 1.0)
		cars[i]["laps"] = clampi(int(s[at + 6]), 0, MAX_LAPS)


## True if a block here would end up inside a car.
func in_the_way(cell: Vector3i) -> bool:
	var box := AABB(Vector3(cell), Vector3.ONE)
	return cars.any(func(c): return RaceCar.body(c["pos"]).intersects(box))
