class_name RaceCar
extends RefCounted
## Driving one car: speed, steering, bumps and laps. All the steering is up to the child.
##
## Made for a five year old, so nothing can go wrong. There are no crashes: a car
## slides along walls, climbs steps of one block, floats on water, and gently pushes itself
## away from other cars. Whoever is stuck for a moment is put back on the road.
##
## Like the player, the car does not use the physics engine: its body is a box
## that moves through the blocks one axis at a time.

const HALF := 0.8  # half as wide as the body that bumps into blocks
const TALL := 1.3
const TOP_SPEED := 12.0  # of a calm car: blocks per second on the road; walking is 4.5
const OFF_ROAD := 0.55  # so much of it on grass
const BACKWARDS := 4.0
const GAS := 7.0
const BRAKE := 16.0
const ROLL := 5.0  # how fast it slows down by itself
const TURN := 1.9  # radians per second
const GRAVITY := 22.0
const CAR_GAP := 2.0  # cars push themselves apart when closer than this
const STUCK_SECONDS := 2.0
const PARTS := 8  # of the track; a lap has to touch nearly all of them
const PART_REACH := 14.0
const SMOOTH: Array[int] = [Blocks.ROAD, Blocks.CHEQUERED, Blocks.WHITE, Blocks.RED, Blocks.STONE, Blocks.PLANKS, Blocks.BLACK]

var world: VoxelWorld
var pace := 1.0  # how many times as fast as a calm car, see GameSettings
var pos: Vector3  # the middle of the car, on the ground
var yaw := 0.0
var speed := 0.0
var steer := 0.0  # -1 is right, 1 is left, like the turning of yaw
var laps := 0
var fall := 0.0
var _middle: Vector2  # of the island
var _parts := {}  # of the track, seen since the last start line -> true
var _stuck := 0.0
var _stuck_at: Vector3


func _init(p_world: VoxelWorld, at: Vector3, p_yaw: float) -> void:
	world = p_world
	pos = at
	yaw = p_yaw
	_stuck_at = at
	_middle = Vector2(RaceTrack.middle(world))
	if hits(world, pos):
		pos = on_ground(world, pos)


static func forward(p_yaw: float) -> Vector3:
	return Vector3(-sin(p_yaw), 0, -cos(p_yaw))


static func body(at: Vector3) -> AABB:
	return AABB(at - Vector3(HALF, 0, HALF), Vector3(HALF * 2, TALL, HALF * 2))


## gas: 1 forwards, -1 brake and then backwards. turn: 1 left, -1 right. others: where other
## cars are. Returns true when a lap is complete.
func drive(delta: float, gas: float, turn: float, others: Array = []) -> bool:
	var top := TOP_SPEED * pace * (1.0 if _on_smooth() else OFF_ROAD)
	if gas > 0.0:
		speed = move_toward(speed, top * gas, (BRAKE if speed < 0.0 or speed > top else GAS) * pace * delta)
	elif gas < 0.0:
		speed = move_toward(speed, -BACKWARDS, (BRAKE if speed > 0.0 else GAS) * pace * delta)
	else:
		speed = move_toward(speed, 0.0, ROLL * pace * delta)
	steer = move_toward(steer, turn, 5.0 * delta)
	# Turning on the spot looks odd, so the wheels need some speed first.
	yaw = wrapf(yaw + steer * TURN * sqrt(pace) * clampf(speed / 5.0, -1.0, 1.0) * delta, -PI, PI)
	var before := pos
	_move(forward(yaw) * speed * delta + _push(others, delta), delta)
	if gas == 0.0:
		_stuck = 0.0
		_stuck_at = pos
	else:
		_watch(delta)
	return _count(before)


## Slower and slower until it stands. True once it does.
func stop(delta: float) -> bool:
	drive(delta, 0.0, 0.0)
	speed = move_toward(speed, 0.0, BRAKE * pace * delta)
	return speed == 0.0 and _floor()


# ---------- moving ----------

static func _solid(w: VoxelWorld, x: int, y: int, z: int) -> bool:
	return w.blocks_player(x, y, z) or w.get_block_xyz(x, y, z) == Blocks.WATER  # cars float


## True if a car here would be inside a block.
static func hits(w: VoxelWorld, at: Vector3) -> bool:
	for y in range(floori(at.y), floori(at.y + TALL - 0.001) + 1):
		for z in range(floori(at.z - HALF), floori(at.z + HALF - 0.001) + 1):
			for x in range(floori(at.x - HALF), floori(at.x + HALF - 0.001) + 1):
				if _solid(w, x, y, z):
					return true
	return false


## The place to stand above or below this one.
static func on_ground(w: VoxelWorld, at: Vector3) -> Vector3:
	if hits(w, at):
		at.y = floorf(at.y)
		while hits(w, at):
			at.y += 1.0
		return at
	while not hits(w, at - Vector3(0, 0.05, 0)):
		at.y = ceilf(at.y) - 1.0
		if hits(w, at):
			at.y += 1.0
			break
	return at


func _floor() -> bool:
	return hits(world, pos - Vector3(0, 0.02, 0))


func _move(way: Vector3, delta: float) -> void:
	var steps := ceili(way.length() / 0.4)
	for i in steps:
		var blocked := 0
		for axis in [0, 2]:
			var next := pos
			next[axis] += way[axis] / steps
			if not hits(world, next):
				pos = next
			elif _floor() and not hits(world, next + Vector3.UP):
				pos = next + Vector3.UP  # up a step
				pos.y = floorf(pos.y)
			elif way[axis] != 0.0:
				blocked += 1
		if blocked > 0:  # along a wall it goes slower, but it goes on
			speed *= 0.97 if blocked == 1 else 0.7
	fall = maxf(fall - GRAVITY * delta, -30.0)
	var down := pos + Vector3(0, fall * delta, 0)
	if hits(world, down):
		pos.y = floorf(down.y) + 1.0 if not hits(world, Vector3(pos.x, floorf(down.y) + 1.0, pos.z)) else pos.y
		fall = 0.0
	else:
		pos = down


func _push(others: Array, delta: float) -> Vector3:
	var push := Vector3.ZERO
	for p in others:
		var away := Vector3(pos.x - p.x, 0, pos.z - p.z)
		if away.length() < CAR_GAP and absf(pos.y - p.y) < 1.5:
			var out := away.normalized() if away.length() > 0.05 else forward(yaw + PI / 2.0)
			push += out * (CAR_GAP - away.length()) * 5.0 * delta
	return push.limit_length(0.3)


func _on_smooth() -> bool:
	return world.get_block_xyz(floori(pos.x), floori(pos.y - 0.5), floori(pos.z)) in SMOOTH


## Gas, but it does not get anywhere: back to the road, past whatever is in the way.
func _watch(delta: float) -> void:
	_stuck += delta
	if pos.distance_to(_stuck_at) > 1.5:
		_stuck = 0.0
		_stuck_at = pos
	elif _stuck > STUCK_SECONDS:
		back_to_road()


## To this place on the starting grid of a race, with a fresh count of laps.
func to_grid(place: int) -> void:
	pos = on_ground(world, RaceTrack.grid(world, place))
	yaw = -PI / 2.0
	speed = 0.0
	steer = 0.0
	fall = 0.0
	laps = 0
	_parts.clear()
	_stuck = 0.0
	_stuck_at = pos


func back_to_road() -> void:
	var line := RaceTrack.line()
	var i := _nearest(line)
	for tries in line.size() / 6:
		i = (i + 6) % line.size()
		var at := Vector3(line[i].x + _middle.x, RaceTrack.HEIGHT + 1.0, line[i].y + _middle.y)
		if not hits(world, at) and hits(world, at - Vector3(0, 0.1, 0)):
			pos = at
			var way := line[(i + 4) % line.size()] - line[i]
			yaw = atan2(-way.x, -way.y)
			break
	speed = 0.0
	steer = 0.0
	fall = 0.0
	_stuck = 0.0
	_stuck_at = pos


# ---------- where on the track ----------

func _flat() -> Vector2:
	return Vector2(pos.x, pos.z) - _middle


## Looks at every eighth point first, then closely around the best one.
func _nearest(points: PackedVector2Array) -> int:
	var here := _flat()
	var n := points.size()
	var best := 0
	for i in range(0, n, 8):
		if here.distance_squared_to(points[i]) < here.distance_squared_to(points[best]):
			best = i
	for i in range(best - 7, best + 8):
		if i < n and here.distance_squared_to(points[posmod(i, n)]) < here.distance_squared_to(points[best]):
			best = posmod(i, n)
	return best


# ---------- laps ----------

## Every time over the start line with nearly the whole track behind it is a lap, in
## either direction, on the road or through the pit lane.
func _count(before: Vector3) -> bool:
	var line := RaceTrack.line()
	var i := _nearest(line)
	if _flat().distance_to(line[i]) < PART_REACH:
		_parts[i * PARTS / line.size()] = true
	var was := before.x - _middle.x - 1.0
	var now := pos.x - _middle.x - 1.0
	var side := pos.z - _middle.y
	if (was < 0.0) == (now < 0.0) or absf(was - now) > 3.0 or side < RaceTrack.ROAD_Z - 7 or side > RaceTrack.PIT_Z + 6:
		return false
	var whole := _parts.size() >= PARTS - 1
	_parts.clear()
	if whole:
		laps += 1
	return whole
