class_name RaceTrack
extends RefCounted
## The track of a race track island: where the road runs, and everything next to it.
##
##                 grandstand
##    ,======== start | finish ========.     cars drive to the right here,
##   ||            pit lane            ||    so clockwise as seen from above
##   ||   [garages]        pond       //
##    \\              ,====.         //
##     `=============='     `======='
##
## All of it is level, HEIGHT blocks high, and the road is WIDE blocks wide everywhere,
## with nothing standing on it. line() is the middle of the road in driving order, for
## whatever needs to follow the track. Places are counted from the middle of the island.

const HEIGHT := TerrainGen.SEA_LEVEL + 4
const WIDE := 9
const KERB := 5.6  # from the middle of the road to the outside of the kerb
const LEVEL := 13.0  # so far from the road the ground is level
const HILLS := 26.0  # and here the hills begin
const FAR := 100.0  # a distance nobody needs to know exactly
const POND := Vector2(-12, 24)
## New players stand here, between the garages and the pit lane, and look at the start line.
const START := Vector2i(-8, -10)

## The corners of the road. It runs smoothly through all of these.
const POINTS: Array[Vector2] = [
	Vector2(0, -24), Vector2(42, -24), Vector2(48, -24), Vector2(68, -17), Vector2(76, 2), Vector2(66, 20),
	Vector2(46, 26), Vector2(35, 40), Vector2(37, 60), Vector2(22, 75), Vector2(2, 70), Vector2(-12, 54),
	Vector2(-32, 48), Vector2(-52, 56), Vector2(-70, 46), Vector2(-74, 26), Vector2(-62, 12), Vector2(-58, -2),
	Vector2(-68, -14), Vector2(-62, -23), Vector2(-48, -24), Vector2(-42, -24),
]
const ROAD_Z := -24  # of the long straight
const PIT_Z := -14  # of the pit lane, 5 blocks wide
const PIT_ENDS := [Vector2(-56, -22), Vector2(-40, -14), Vector2(40, -14), Vector2(56, -21)]
const TEAMS: Array[int] = [Blocks.RED, Blocks.YELLOW, Blocks.BLUE, Blocks.GREEN, Blocks.ORANGE, Blocks.PURPLE]
const GARAGE := Vector3i(8, 5, 7)
const STAND_ROWS := 7

static var _line := PackedVector2Array()
static var _pit := PackedVector2Array()


## The middle of the road, a point about every half block, from the start line all the way around.
static func line() -> PackedVector2Array:
	if _line.is_empty():
		var curve := Curve2D.new()
		curve.bake_interval = 0.5
		var n := POINTS.size()
		for i in n + 1:
			var here := POINTS[i % n]
			var before := POINTS[(i - 1 + n) % n]
			var after := POINTS[(i + 1) % n]
			var way := (after - before).normalized() / 3.0
			curve.add_point(here, -way * here.distance_to(before), way * here.distance_to(after))
		var points := curve.get_baked_points()
		points.remove_at(points.size() - 1)  # the start again
		_line = points
	return _line


## The middle of the pit lane, also in half blocks, from where it leaves the road to where it joins it.
static func pit_line() -> PackedVector2Array:
	if _pit.is_empty():
		var points := PackedVector2Array()
		for i in PIT_ENDS.size() - 1:
			var from: Vector2 = PIT_ENDS[i]
			var to: Vector2 = PIT_ENDS[i + 1]
			var steps := roundi(from.distance_to(to) * 2.0)
			for step in steps:
				points.append(from.lerp(to, float(step) / steps))
		_pit = points
	return _pit


## Where the car of this team waits: in the pit lane, in front of its garage.
static func parking(world: VoxelWorld, team: int) -> Vector3:
	var m := middle(world)
	return Vector3(m.x + (team - TEAMS.size() / 2.0 + 0.5) * GARAGE.x + 0.5, HEIGHT + 1, m.y + PIT_Z + 1.8)


static func middle(world: VoxelWorld) -> Vector2i:
	return Vector2i(world.size_x(), world.size_z()) / 2


## Where a new player stands.
static func start(world: VoxelWorld) -> Vector2i:
	return middle(world) + START


## How far every column is from the middle of the road, FAR if it is not near.
static func distances(world: VoxelWorld) -> PackedFloat32Array:
	return _around(world, line())["far"]


## For every column near the points: the distance ("far") and the number of the nearest one ("at").
static func _around(world: VoxelWorld, points: PackedVector2Array) -> Dictionary:
	var sx := world.size_x()
	var sz := world.size_z()
	var far := PackedFloat32Array()
	far.resize(sx * sz)
	far.fill(FAR)
	var at := PackedInt32Array()
	at.resize(sx * sz)
	var reach := int(HILLS)
	var m := Vector2(middle(world))
	for i in range(0, points.size(), 2):
		var p := points[i] + m
		for z in range(maxi(0, int(p.y) - reach), mini(sz, int(p.y) + reach + 1)):
			for x in range(maxi(0, int(p.x) - reach), mini(sx, int(p.x) + reach + 1)):
				var d := (x - p.x) * (x - p.x) + (z - p.y) * (z - p.y)
				var column := x + z * sx
				if d < far[column] * far[column]:
					far[column] = sqrt(d)
					at[column] = i
	return {"far": far, "at": at}


## 1 where the ground has to be level, 0 where the hills are.
static func level(x: int, z: int, m: Vector2i, far: float) -> float:
	var near := smoothstep(HILLS, LEVEL, far)
	var side := Vector2(maxf(0.0, absf(x - m.x) - 44.0), maxf(0.0, absf(z - m.y + 22.0) - 22.0)).length()
	return maxf(near, smoothstep(HILLS - LEVEL, 0.0, side))  # the grandstand and the garages


## The road and all that belongs to it, on land that TerrainGen has made level.
static func build(world: VoxelWorld, seed_value: int) -> void:
	_road(world)
	_pit_lane(world)
	_start_line(world)
	_garages(world)
	_grandstand(world, seed_value)


static func _road(world: VoxelWorld) -> void:
	var points := line()
	var near := _around(world, points)
	var m := middle(world)
	var sx := world.size_x()
	for z in world.size_z():
		for x in sx:
			var far: float = near["far"][x + z * sx]
			if far > KERB + 5.0:
				continue
			var i: int = near["at"][x + z * sx]
			if far <= WIDE / 2.0:
				_ground(world, x, z, Blocks.ROAD)
			elif far <= KERB:
				_ground(world, x, z, Blocks.RED if i / 6 % 2 == 0 else Blocks.WHITE)
			else:  # soft sand on the outside of the sharp corners
				var n := points.size()
				var before := points[i] - points[(i - 16 + n) % n]
				var after := points[(i + 16) % n] - points[i]
				var turn := before.angle_to(after)
				var side := after.cross(Vector2(x - m.x, z - m.y) - points[i])
				if absf(turn) > 0.33 and turn * side < 0.0:
					_ground(world, x, z, Blocks.SAND)


static func _pit_lane(world: VoxelWorld) -> void:
	var m := middle(world)
	for i in PIT_ENDS.size() - 1:
		var from: Vector2 = PIT_ENDS[i]
		var to: Vector2 = PIT_ENDS[i + 1]
		for x in range(int(from.x), int(to.x) + 1):
			var z := roundi(lerpf(from.y, to.y, (x - from.x) / (to.x - from.x)))
			for side in range(-2, 3):
				if absi(z + side - ROAD_Z) > WIDE / 2:  # the kerb is open here
					_ground(world, m.x + x, m.y + z + side, Blocks.ROAD)
	for x in range(-34, 35):  # a low wall between the road and the pit lane
		_put(world, x, 1, PIT_Z - 4, Blocks.WHITE if posmod(x, 6) < 3 else Blocks.BLUE)
	for x in range(-34, 35):
		_ground(world, m.x + x, m.y + PIT_Z + 3, Blocks.WHITE)


static func _start_line(world: VoxelWorld) -> void:
	var m := middle(world)
	var half := WIDE / 2
	for z in range(ROAD_Z - half, ROAD_Z + half + 1):
		for x in [0, 1]:
			_ground(world, m.x + x, m.y + z, Blocks.CHEQUERED)
	for i in 6:  # where the cars wait
		var x := -4 - i * 7
		var z := ROAD_Z + (-2 if i % 2 == 0 else 2)
		for side in [-1, 0, 1]:
			_ground(world, m.x + x, m.y + z + side, Blocks.WHITE)
	# A bridge over the road with five red lights and a green one.
	var left := ROAD_Z - half - 2
	var right := ROAD_Z + half + 2
	for y in range(1, 8):
		for z in [left, right]:
			_put(world, 4, y, z, Blocks.BLACK)
	for z in range(left, right + 1):
		_put(world, 4, 8, z, Blocks.CHEQUERED)
		_put(world, 4, 7, z, Blocks.BLACK)
	for i in 5:
		_put(world, 3, 7, ROAD_Z - 4 + i * 2, Blocks.RED)
	_put(world, 3, 8, ROAD_Z, Blocks.GREEN)


## Six garages, one for each team, open towards the pit lane.
static func _garages(world: VoxelWorld) -> void:
	var m := middle(world)
	var left := -TEAMS.size() * GARAGE.x / 2
	var front := PIT_Z + 7
	for team in TEAMS.size() * GARAGE.x + 1:
		var x := left + team
		var colour := TEAMS[mini(team / GARAGE.x, TEAMS.size() - 1)]
		var wall := team % GARAGE.x == 0
		for z in range(front, front + GARAGE.z):
			_ground(world, m.x + x, m.y + z, Blocks.STONE)
			for y in range(1, GARAGE.y):
				if wall or z == front + GARAGE.z - 1:
					_put(world, x, y, z, Blocks.WHITE if wall else colour)
			_put(world, x, GARAGE.y, z, colour if z == front or z == front + GARAGE.z - 1 else Blocks.WHITE)
		for z in range(PIT_Z + 4, front):  # a hard floor up to the pit lane
			_ground(world, m.x + x, m.y + z, Blocks.STONE)


## Rows of colourful seats that children can climb like stairs, under a roof.
static func _grandstand(world: VoxelWorld, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 3
	var front := ROAD_Z - 9
	for x in range(-28, 29):
		var stairs := posmod(x, 14) in [0, 13]
		var post := absi(x) in [28, 14, 0]
		for row in STAND_ROWS:
			for y in range(1, row + 1):
				_put(world, x, y, front - row, Blocks.STONE)
			_put(world, x, row + 1, front - row, Blocks.WHITE if stairs else TEAMS[rng.randi() % TEAMS.size()])
		var back := front - STAND_ROWS
		for y in range(1, STAND_ROWS + 5):
			_put(world, x, y, back, Blocks.WHITE if y < STAND_ROWS + 4 else Blocks.BLUE)
			if post and y > 3:
				_put(world, x, y, front - 2, Blocks.WHITE)
		for z in range(back, front + 1):
			_put(world, x, STAND_ROWS + 5, z, Blocks.BLUE if posmod(x, 14) < 7 else Blocks.WHITE)


## Changes the top of the ground.
static func _ground(world: VoxelWorld, x: int, z: int, block: int) -> void:
	if world.in_bounds_xyz(x, HEIGHT, z):
		world.set_block_raw(x, HEIGHT, z, block)


## A block above the ground, counted from the middle of the island.
static func _put(world: VoxelWorld, x: int, up: int, z: int, block: int) -> void:
	var m := middle(world)
	if world.in_bounds_xyz(m.x + x, HEIGHT + up, m.y + z):
		world.set_block_raw(m.x + x, HEIGHT + up, m.y + z, block)
