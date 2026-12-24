class_name Driving
extends Node3D
## The race cars on the screen, and driving one of them.
##
## A click on a parked car asks to get in. On this PC's own island RaceCars answers at
## once; during a visit the other PC does. From then on the keys steer the car, the camera
## follows behind it, and other PCs hear where it is.
##
## The space bar brakes, and gets out once the car stands. So pressing it by
## accident, as if to jump, only slows the car down.

signal prompt(sentence: String)

const SEND_SECONDS := 1.0 / 15.0
const ANSWER_MS := 3000  # how long to wait for the other PC to give us the car
const CAMERA_BACK := 5.6
const CAMERA_UP := 2.7

var cars: RaceCars
var car: RaceCar  # the one this player drives, or null
var camera := Camera3D.new()
var view := DriveView.new()
var racing: Racing  # races, see there
var material := StandardMaterial3D.new()

var _main: Node
var _index := -1  # of that car
var _views: Array[CarView] = []
var _me: Avatar  # this player, sitting in the car
var _camera_yaw := 0.0
var _camera_far := CAMERA_BACK
var _getting_out := false
var _wanted := -1
var _asked := 0  # when
var _send_wait := 0.0


func _init(main: Node) -> void:
	_main = main
	process_priority = 2  # the camera moves after the cars and who sits in them
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	camera.fov = 70.0
	camera.far = 180.0
	add_child(camera)
	racing = Racing.new(main)
	add_child(racing)
	view.add_child(racing.view)
	view.out_pressed.connect(func(): _getting_out = car != null)


## A new island. has_track: it has a race track, and belongs to this PC.
func show_island(world: VoxelWorld, has_track: bool) -> void:
	get_out()
	racing.reset()
	_wanted = -1
	cars = RaceCars.new(world)
	if has_track:
		cars.park_all()
	_draw_cars()


func is_on() -> bool:
	return car != null


## Number of the nearest free car in this direction, or -1.
func aimed_at(eye: Vector3, direction: Vector3, reach: float) -> int:
	var best := -1
	for i in _views.size():
		var hit = _views[i].box().intersects_ray(eye, direction) if cars.cars[i]["driver"] == RaceCars.NOBODY else null
		if hit != null and eye.distance_to(hit) < reach:
			reach = eye.distance_to(hit)
			best = i
	return best


## The car that the player in this seat drives, or null.
func view_of(slot: int) -> CarView:
	var i := cars.car_of(slot) if cars else -1
	return _views[i] if i >= 0 and i < _views.size() else null


## Where cars are being driven right now, for the animals.
func moving() -> Array:
	return cars.cars.filter(func(c): return c["driver"] != RaceCars.NOBODY).map(func(c): return c["pos"])


# ---------- getting in and out ----------

func slot() -> int:
	return _main.guest.my_slot if _main.visiting and _main.guest else 0


func ask(index: int) -> void:
	if car:
		return
	if _main.visiting:
		_wanted = index
		_asked = Time.get_ticks_msec()
		_main.guest.request_ride(index)
	elif cars.sit(0, index):
		_get_in(index)


func _get_in(index: int) -> void:
	_wanted = -1
	_index = index
	_getting_out = false
	var c := cars.cars[index]
	car = RaceCar.new(cars.world, c["pos"], c["yaw"])
	car.pace = _main.profiles.settings.value("speed")
	var player: Player = _main.player
	player.riding = true
	player.flying = false
	player.velocity = Vector3.ZERO
	player.forget_target()
	_me = Avatar.new()
	_me.process_priority = 1
	_me.setup(_main.color_of(slot()))
	_me.hide_marker()
	_me.set_tint(_main._tint)
	add_child(_me)
	_me.sit_in(_views[index])
	_camera_yaw = car.yaw
	_camera_far = CAMERA_BACK
	_follow(0.0)
	camera.make_current()
	_main.show_driving(true)
	prompt.emit("Drive with the arrow keys! The long key stops the car and lets you out.")


## At once, wherever the car is.
func get_out() -> void:
	if car == null:
		return
	var player: Player = _main.player
	var at := car.pos
	player.riding = false
	player.wait_for_release = true
	player.yaw = car.yaw
	player.pitch = -0.2
	player.position = _place_beside(player, at, car.yaw)
	player._apply_look()
	player.unstick()
	car = null
	_index = -1
	_asked = Time.get_ticks_msec()
	_me.queue_free()
	_me = null
	racing.leave()
	cars.leave(slot())
	if _main.visiting and _main.guest:
		_main.guest.request_ride(RaceCars.NOBODY)
	player.camera.make_current()
	_main.show_driving(false)


func _place_beside(player: Player, at: Vector3, yaw: float) -> Vector3:
	for up in 3:
		for turn in [PI / 2.0, -PI / 2.0, PI, 0.0]:
			var spot := at + RaceCar.forward(yaw + turn) * 1.9 + Vector3(0, up, 0)
			if player.fits(spot):
				return spot
	return at


## The other PC says who drives what.
func on_cars(state: PackedFloat32Array) -> void:
	if not _main.visiting or cars == null:
		return
	cars.show(state, slot())
	_draw_cars()
	var mine := cars.car_of(slot())
	var waited := Time.get_ticks_msec() - _asked
	if car and mine != _index:
		get_out()  # we were gone for too long
	elif car == null and mine >= 0:
		if mine == _wanted and waited < ANSWER_MS:
			_get_in(mine)
		elif waited > 1000:  # it does not know yet that we got out
			_asked = Time.get_ticks_msec()
			_main.guest.request_ride(RaceCars.NOBODY)


# ---------- driving ----------

func _physics_process(delta: float) -> void:
	if car == null or _main._paused:
		return
	if _getting_out or Input.is_action_pressed("jump"):
		if car.stop(delta):
			get_out()
			return
	else:
		if racing.is_waiting():
			car.speed = 0.0
			return
		var gas := signf(_pressed("move_forward", "look_up") - _pressed("move_back", "look_down"))
		var turn := signf(_pressed("move_left", "turn_left") - _pressed("move_right", "turn_right"))
		if car.drive(delta, gas, turn, _others()) and not racing.on_lap(car.laps):
			view.celebrate(car.laps)
			prompt.emit("You drove a whole lap!")
	_show_car()


func _show_car() -> void:
	var player: Player = _main.player
	player.position = car.pos
	player.yaw = car.yaw
	player.pitch = 0.0
	cars.move(slot(), car.pos, car.yaw, car.steer, car.laps)
	_views[_index].set_pose(car.pos, car.yaw, car.steer, false)


## To the start of a race.
func to_grid(place: int) -> void:
	car.to_grid(place)
	_getting_out = false
	_camera_yaw = car.yaw
	_show_car()


func _pressed(one: String, other: String) -> float:
	return 1.0 if Input.is_action_pressed(one) or Input.is_action_pressed(other) else 0.0


func _others() -> Array:
	var out := []
	for i in _views.size():
		if i != _index:
			out.append(_views[i].position)
	return out


## Every frame while an island is on the screen, also when a menu is open.
func tick(delta: float) -> void:
	if cars.cars.is_empty():
		return
	if not _main.visiting:
		cars.tick(delta, func(slot): return slot == 0 or (_main.host and _main.host.guest_position(slot) != null))
	elif car:
		_send_wait -= delta
		if _send_wait <= 0.0:
			_send_wait = SEND_SECONDS
			_main.guest.send_car(car.pos, car.yaw, car.steer, car.laps)
	_draw_cars()
	racing.tick(delta)
	view.goal = racing.laps if racing.kind != Race.NONE else 0
	if car:
		_follow(delta)
		var m := Vector2(RaceTrack.middle(cars.world))
		var there := []
		for i in cars.cars.size():
			var c := cars.cars[i]
			if c["driver"] != RaceCars.NOBODY:
				there.append([Blocks.DEFS[RaceTrack.TEAMS[i]]["top"][1], Vector2(c["pos"].x, c["pos"].z) - m, c["laps"], i == _index])
		view.show_cars(there)


func _draw_cars() -> void:
	while _views.size() > cars.cars.size():
		_views.pop_back().queue_free()
	for i in cars.cars.size():
		if i >= _views.size():
			_views.append(CarView.new())
			_views[i].setup(i, material)
			add_child(_views[i])
		var c := cars.cars[i]
		if i != _index:
			_views[i].set_pose(c["pos"], c["yaw"], c["steer"])


## Behind and above the car, and closer when a wall or a tree is in the way.
func _follow(delta: float) -> void:
	var at := _views[_index].position
	_camera_yaw = lerp_angle(_camera_yaw, car.yaw, 1.0 - exp(-4.5 * delta))
	var focus := at + Vector3(0, 1.2, 0)
	var way := (-RaceCar.forward(_camera_yaw) * CAMERA_BACK + Vector3(0, CAMERA_UP, 0))
	var free := way.length()
	var hit := VoxelRay.cast(cars.world, focus, way, free + 0.4)
	if not hit.is_empty():
		var place = AABB(Vector3(hit["pos"]), Vector3.ONE).intersects_ray(focus, way.normalized())
		if place != null:
			free = clampf(focus.distance_to(place) - 0.4, 0.8, free)
	_camera_far = minf(free, _camera_far + 6.0 * delta)
	camera.look_at_from_position(focus + way.normalized() * _camera_far, focus + RaceCar.forward(_camera_yaw) * 2.0)
