class_name Player
extends Node3D
## The child's character: walking, flying, looking, and building.
##
## Collision is done directly against the block grid instead of the physics
## engine: the body is a box 0.6 wide and 1.7 tall, moved one axis at a time,
## and stopped at the edge of any solid block. This is simple, predictable and
## very cheap, which matters on the older laptop.
##
## Kid-friendly touches: walking into a one-block step hops up it
## automatically, water slows you down and Space swims up, and falling off the
## world puts you back at the start.

signal place_requested(pos: Vector3i)
signal remove_requested(pos: Vector3i)
signal pet_requested(animal: int)
## Pick up a flower or something else that lies on the ground.
signal pick_requested(thing: int)
## Get into a race car.
signal ride_requested(car: int)
## Give the block at pos the chosen colour, or make it white again.
signal paint_requested(pos: Vector3i, white: bool)

const WIDTH := 0.6
const HEIGHT := 1.7
const EYE_HEIGHT := 1.55
const WALK_SPEED := 4.5
const FLY_SPEED := 9.0
const GRAVITY := 22.0
const JUMP_SPEED := 8.0
const SWIM_SPEED := 3.0
const REACH := 6.0
const MOUSE_SENSITIVITY := 0.0025
const KEY_TURN_SPEED := 2.2  # radians per second with the arrow keys
const NOWHERE := Vector3i(-1, -1, -1)
## From further back: how far behind the eyes and how far above them the camera goes.
const BACK := 8.0
const UP := 1.6
const REPEAT_DELAY := 0.25  # holding the mouse button keeps building

var world: VoxelWorld
var velocity := Vector3.ZERO
var flying := false
var on_floor := false
var in_water := false
var yaw := 0.0
var pitch := -0.2
var spawn_point := Vector3.ZERO
var target := {}  # what VoxelRay hit this frame
## The animal in front of the player, or -1.
var animal := -1
## Finds it: (eye, direction, reach) -> number of the animal or -1.
var find_animal: Callable
## The flower or other thing to pick in front of the player, or -1, found the same way.
var thing := -1
var find_thing: Callable
## The race car in front of the player, or -1, found the same way.
var car := -1
var find_car: Callable
## Sits in a car: the keys belong to player/driving.gd now.
var riding := false
## The place to fill in or to paint that the player looks at, or {}. See ChallengeRun.aim().
var fill := {}
## Finds it: (eye, direction) -> such a place.
var find_fill: Callable
var camera: Camera3D
## The child chose to look from further back.
var stepped_back := false
var _back := 0.0  # where the camera is now
var _up := 0.0
var _repeat_timer := 0.0
var _painted := NOWHERE  # painted last while the button is down
var _pressed := false  # the button was already down
## Set when a click only grabbed the mouse, so it does not also build.
var wait_for_release := false


func _ready() -> void:
	camera = Camera3D.new()
	camera.position = Vector3(0, EYE_HEIGHT, 0)
	camera.fov = 75.0
	camera.far = 180.0
	add_child(camera)
	_apply_look()


func setup(p_world: VoxelWorld, start: Vector3) -> void:
	world = p_world
	spawn_point = start
	position = start


func eye_position() -> Vector3:
	return position + Vector3(0, EYE_HEIGHT, 0)


func look_direction() -> Vector3:
	return -camera.global_transform.basis.z if camera else Vector3.FORWARD


## True if the player's body overlaps the given block (used so a block is
## never placed inside a child).
func occupies(cell: Vector3i) -> bool:
	return body_overlaps(position, cell)


## The same for a body standing anywhere, such as another player's.
static func body_overlaps(feet: Vector3, cell: Vector3i) -> bool:
	var half := WIDTH / 2.0
	var lo := feet - Vector3(half, 0, half)
	var hi := feet + Vector3(half, HEIGHT, half)
	return cell.x + 1 > lo.x and cell.x < hi.x and cell.y + 1 > lo.y and cell.y < hi.y and cell.z + 1 > lo.z and cell.z < hi.z


## In shared play a block can appear where you stand, because the other PC knew
## your position a moment late. Rise to the first free space above it.
func unstick() -> void:
	if not _collides():
		return
	for up in range(1, Chunk.SIZE_Y + 2):
		var before := position
		position.y = floorf(before.y) + 1.0
		velocity.y = 0.0
		if not _collides():
			return


func _unhandled_input(event: InputEvent) -> void:
	if riding:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * MOUSE_SENSITIVITY
		pitch -= event.relative.y * MOUSE_SENSITIVITY
		_apply_look()
	elif event.is_action_pressed("toggle_fly"):
		flying = not flying
		velocity.y = 0.0


func _physics_process(delta: float) -> void:
	if world == null or riding:
		return
	_keyboard_look(delta)
	_move(delta)
	_place_camera(delta)
	_update_target()
	_building(delta)


func _keyboard_look(delta: float) -> void:
	var turn := Input.get_axis("turn_right", "turn_left")
	var tilt := Input.get_axis("look_down", "look_up")
	if turn != 0.0 or tilt != 0.0:
		yaw += turn * KEY_TURN_SPEED * delta
		pitch += tilt * KEY_TURN_SPEED * 0.7 * delta
		_apply_look()


func _apply_look() -> void:
	pitch = clampf(pitch, -1.5, 1.5)
	rotation = Vector3(0, yaw, 0)
	if camera:
		camera.rotation = Vector3(pitch, 0, 0)
		_hold_camera()


## In the eyes, or behind and above them, as far as no block is in the way. In a narrow place it
## stays in the eyes.
func _place_camera(delta: float) -> void:
	var up := 0.0
	var back := 0.0
	if stepped_back:
		var look := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
		up = _room(eye_position(), look.y, UP)
		back = _room(eye_position() + look.y * up, look.z, BACK)
		if back < 1.5:
			up = 0.0
			back = 0.0
	var glide := 1.0 - exp(-8.0 * delta)
	_back = lerpf(_back, back, glide) if back > _back or not stepped_back else back  # never inside a block
	_up = lerpf(_up, up, glide) if up > _up or not stepped_back else up
	if not stepped_back and _back < 0.05:
		_back = 0.0
		_up = 0.0
	_hold_camera()


func _hold_camera() -> void:
	camera.position = Vector3(0, EYE_HEIGHT, 0) + Basis(Vector3.RIGHT, pitch) * Vector3(0, _up, _back)


## How far there is no block in this direction, up to `far`.
func _room(from: Vector3, direction: Vector3, far: float) -> float:
	var hit := VoxelRay.cast(world, from, direction, far + 0.3)
	if hit.is_empty():
		return far
	var at = AABB(Vector3(hit["pos"]), Vector3.ONE).intersects_ray(from, direction)
	return clampf(from.distance_to(at) - 0.3, 0.0, far) if at != null else 0.0


## The camera is far enough away to see the child.
func sees_self() -> bool:
	return _back > 1.2


## Where the line through the aiming dot passes the player. Near the eyes, so the reach is the same
## from further back.
func aim_from() -> Vector3:
	return eye_position() + (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)).y * _up


func _move(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := (transform.basis * Vector3(input.x, 0, input.y))
	wish.y = 0
	wish = wish.normalized() if wish.length() > 1.0 else wish
	in_water = _touching_water()

	if flying:
		var vertical := Input.get_axis("descend", "jump")
		velocity = Vector3(wish.x * FLY_SPEED, vertical * FLY_SPEED, wish.z * FLY_SPEED)
	else:
		var speed := WALK_SPEED * (0.6 if in_water else 1.0)
		velocity.x = wish.x * speed
		velocity.z = wish.z * speed
		if in_water:
			velocity.y = move_toward(velocity.y, -2.0, GRAVITY * 0.3 * delta)
			if Input.is_action_pressed("jump"):
				velocity.y = SWIM_SPEED
		else:
			velocity.y -= GRAVITY * delta
			if on_floor and Input.is_action_pressed("jump"):
				velocity.y = JUMP_SPEED
	velocity.y = maxf(velocity.y, -40.0)

	var hit_wall := move_and_collide(velocity * delta)
	if hit_wall and on_floor and not flying and wish.length() > 0.1 and _can_step_up(wish):
		velocity.y = JUMP_SPEED  # auto-hop onto a one-block step

	if position.y < -10.0:
		respawn()


## Moves by `motion`, one axis at a time, stopping at solid blocks.
## Returns true if a horizontal move was blocked.
func move_and_collide(motion: Vector3) -> bool:
	var steps := int(ceil(motion.length() / 0.4)) if motion.length() > 0.4 else 1
	var part := motion / steps
	var blocked_side := false
	on_floor = false
	for i in steps:
		for axis in [1, 0, 2]:  # vertical first, so landing happens before sliding
			var d: float = part[axis]
			if d == 0.0:
				continue
			position[axis] += d
			if _collides():
				position[axis] = _snap(axis, d)
				if axis == 1:
					if d < 0.0:
						on_floor = true
					velocity.y = 0.0
				else:
					blocked_side = true
	if not on_floor and velocity.y <= 0.0:
		# Standing still on the ground: check just below the feet.
		position.y -= 0.01
		on_floor = _collides()
		position.y += 0.01
	return blocked_side


func _bounds() -> AABB:
	var half := WIDTH / 2.0
	return AABB(position - Vector3(half, 0, half), Vector3(WIDTH, HEIGHT, WIDTH))


func _collides() -> bool:
	var box := _bounds()
	var lo := Vector3i(floori(box.position.x), floori(box.position.y), floori(box.position.z))
	var end := box.end - Vector3(0.0001, 0.0001, 0.0001)
	var hi := Vector3i(floori(end.x), floori(end.y), floori(end.z))
	for y in range(lo.y, hi.y + 1):
		for z in range(lo.z, hi.z + 1):
			for x in range(lo.x, hi.x + 1):
				if world.blocks_player(x, y, z):
					return true
	return false


## After overlapping a block, puts the body exactly against its face.
func _snap(axis: int, d: float) -> float:
	var half := WIDTH / 2.0
	var p: float = position[axis]
	var eps := 0.001
	if axis == 1:
		return floorf(p) + 1.0 if d < 0.0 else floorf(p + HEIGHT) - HEIGHT - eps
	if d > 0.0:
		return floorf(p + half) - half - eps
	return floorf(p - half) + 1.0 + half + eps


func _can_step_up(wish: Vector3) -> bool:
	var ahead := position + wish.normalized() * (WIDTH / 2.0 + 0.3)
	var foot := Vector3i(floori(ahead.x), floori(position.y), floori(ahead.z))
	return world.blocks_player(foot.x, foot.y, foot.z) \
		and not world.blocks_player(foot.x, foot.y + 1, foot.z) \
		and not world.blocks_player(foot.x, foot.y + 2, foot.z) \
		and not world.blocks_player(floori(position.x), foot.y + 2, floori(position.z))


func _touching_water() -> bool:
	var feet := Vector3i(floori(position.x), floori(position.y + 0.3), floori(position.z))
	return world.get_block(feet) == Blocks.WATER


## Aims at nothing any more.
func forget_target() -> void:
	target = {}
	fill = {}
	animal = -1
	thing = -1
	car = -1


## True if there is room to stand here.
func fits(feet: Vector3) -> bool:
	var before := position
	position = feet
	var free := not _collides()
	position = before
	return free


func respawn() -> void:
	position = spawn_point
	velocity = Vector3.ZERO


func _update_target() -> void:
	var from := aim_from()
	target = VoxelRay.cast(world, from, look_direction(), REACH)
	var reach := REACH
	if not target.is_empty():  # animals behind a block are out of reach
		var hit = AABB(Vector3(target["pos"]), Vector3.ONE).intersects_ray(from, look_direction())
		if hit != null:
			reach = from.distance_to(hit)
	fill = find_fill.call(from, look_direction()) if find_fill.is_valid() else {}
	if not fill.is_empty():
		var before := VoxelRay.cast(world, from, look_direction(), fill["distance"])
		if not before.is_empty() and before["pos"] != fill["pos"]:
			fill = {}  # something is in front of it
	animal = find_animal.call(from, look_direction(), reach) if find_animal.is_valid() else -1
	thing = find_thing.call(from, look_direction(), reach) if find_thing.is_valid() and animal < 0 else -1
	car = find_car.call(from, look_direction(), reach) if find_car.is_valid() and animal < 0 and thing < 0 else -1


func _building(delta: float) -> void:
	_repeat_timer -= delta
	var place := Input.is_action_pressed("place")
	var remove := Input.is_action_pressed("remove")
	if not place and not remove:
		_repeat_timer = 0.0
		_pressed = false
		_painted = NOWHERE
		wait_for_release = false
		return
	if wait_for_release:
		return
	var by_key := Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_Q)
	if not by_key and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return  # the first click only grabs the mouse
	# A new click on an animal pets it. While the button is held down, animals that
	# walk by do not interrupt the building.
	if animal >= 0 and not _pressed:
		wait_for_release = true
		pet_requested.emit(animal)
		return
	if thing >= 0 and not _pressed:
		wait_for_release = true
		pick_requested.emit(thing)
		return
	if car >= 0 and not _pressed:
		wait_for_release = true
		ride_requested.emit(car)
		return
	_pressed = true
	# Painting goes on while the button is held, like with a brush.
	if not fill.is_empty() and fill["paint"]:
		if fill["pos"] != _painted:
			_painted = fill["pos"]
			paint_requested.emit(fill["pos"], remove)
		return
	if place and not fill.is_empty():
		if _repeat_timer <= 0.0:
			_repeat_timer = REPEAT_DELAY
			place_requested.emit(fill["pos"])
		return
	if _repeat_timer > 0.0 or target.is_empty():
		return
	_repeat_timer = REPEAT_DELAY
	if place:
		place_requested.emit(target["pos"] + target["normal"])
	else:
		remove_requested.emit(target["pos"])
