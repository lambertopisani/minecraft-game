class_name Avatar
extends Node3D
## Another player, as you see them: a blocky friend in their own colour, with a
## marker above the head that shows through hills so nobody gets lost.
## The network only sends about 15 positions a second; the avatar glides
## between them.

const EMOTE_SECONDS := 3.5
const GLIDE := 12.0

var color := Color.WHITE
var _target := Vector3.ZERO
var _yaw := 0.0
var _placed := false
var _walk := 0.0
var _emote_left := 0.0
var _seat: Node3D  # sits in this car
var _head: Node3D
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _bubble: Sprite3D
var _marker: Sprite3D
var _sleep: Sprite3D
var _name: Label3D
var _body_materials: Array[StandardMaterial3D] = []
var _colours: Array[Color] = []  # of those materials, by day


func setup(p_color: Color) -> void:
	color = p_color
	var skin := Color("ffd9b0")
	var dark := Color("1d3557")
	_box(self, Vector3(0.5, 0.6, 0.28), Vector3(0, 0.9, 0), color)
	_head = Node3D.new()
	_head.position = Vector3(0, 1.2, 0)
	add_child(_head)
	_box(_head, Vector3(0.44, 0.44, 0.44), Vector3(0, 0.23, 0), skin)
	_box(_head, Vector3(0.48, 0.14, 0.48), Vector3(0, 0.45, 0), color.darkened(0.25))  # cap
	for side in [-1, 1]:
		_box(_head, Vector3(0.07, 0.1, 0.02), Vector3(0.1 * side, 0.25, -0.225), dark)  # eyes
		_arms.append(_limb(Vector3(0.33 * side, 1.18, 0), Vector3(0.15, 0.55, 0.18), color.darkened(0.12)))
		_legs.append(_limb(Vector3(0.13 * side, 0.6, 0), Vector3(0.2, 0.6, 0.22), dark.lightened(0.15)))
	_box(_head, Vector3(0.16, 0.04, 0.02), Vector3(0, 0.09, -0.225), Color("c0563f"))  # smile
	for side in [-1, 1]:
		_box(_head, Vector3(0.04, 0.05, 0.02), Vector3(0.1 * side, 0.125, -0.225), Color("c0563f"))
	_marker = _sprite(preload("res://ui/together/badge_heart.svg"), 2.0, 0.0006)
	_marker.offset = Vector2(0, 205)  # above the name, however far away
	_marker.fixed_size = true  # same size near and far
	_marker.no_depth_test = true
	_marker.modulate = color
	_bubble = _sprite(preload("res://ui/together/wave.svg"), 2.0, 0.0012)
	_bubble.offset = Vector2(0, 230)
	_bubble.fixed_size = true
	_bubble.no_depth_test = true
	_bubble.render_priority = 1
	_bubble.visible = false
	_name = Label3D.new()
	_name.position = Vector3(0, 2.0, 0)
	_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name.fixed_size = true
	_name.no_depth_test = true
	_name.pixel_size = 0.0006
	_name.font_size = 104
	_name.outline_size = 34
	_name.outline_modulate = dark
	_name.offset = Vector2(0, 35)
	add_child(_name)
	_sleep = _sprite(preload("res://ui/together/sleep.svg"), 2.45, 0.003)
	_sleep.visible = false


func _limb(joint: Vector3, size: Vector3, color: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = joint
	add_child(pivot)
	_box(pivot, size, Vector3(0, -size.y / 2.0, 0), color)
	return pivot


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	box.material = mat
	_body_materials.append(mat)
	_colours.append(color)
	m.mesh = box
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)


func _sprite(texture: Texture2D, height: float, pixel: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = texture
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.pixel_size = pixel
	s.position = Vector3(0, height, 0)
	add_child(s)
	return s


func set_player_name(text: String) -> void:
	_name.text = text


func set_pose(p: Vector3, yaw: float, pitch: float) -> void:
	_target = p
	_yaw = yaw
	_head.rotation.x = clampf(pitch, -0.7, 0.7)
	if not _placed or position.distance_to(p) > 8.0:
		_placed = true
		position = p
		rotation.y = yaw


## Sits in this car and moves along with it, or gets out (null).
func sit_in(car: Node3D) -> void:
	if car == _seat:
		return
	_seat = car
	if car == null:
		for leg in _legs:
			leg.rotation.x = 0.0
		_placed = false  # no gliding out of the car


## Only the figure, for the driver of this PC.
func hide_marker() -> void:
	_marker.visible = false
	_name.visible = false


## A friend whose Wi-Fi dropped stands still, faded and dozing.
func set_away(away: bool) -> void:
	_sleep.visible = away
	_marker.visible = not away
	for mat in _body_materials:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if away else BaseMaterial3D.TRANSPARENCY_DISABLED
		mat.albedo_color.a = 0.45 if away else 1.0


## Colours the figure for the time of day. Its name and heart stay bright.
func set_tint(tint: Color) -> void:
	for i in _body_materials.size():
		_body_materials[i].albedo_color = Color(_colours[i] * tint, _body_materials[i].albedo_color.a)


func show_emote(texture: Texture2D) -> void:
	_bubble.texture = texture
	_bubble.visible = true
	_emote_left = EMOTE_SECONDS


func _process(delta: float) -> void:
	if is_instance_valid(_seat):
		_sit(delta)
		return
	var before := position
	var t := 1.0 - exp(-GLIDE * delta)
	position = position.lerp(_target, t)
	rotation.y = lerp_angle(rotation.y, _yaw, t)
	var step := Vector2(position.x - before.x, position.z - before.z).length()
	_walk += step * 3.2
	var swing := sin(_walk) * clampf(step / maxf(delta, 0.001) / 4.0, 0.0, 1.0) * 0.7
	_legs[0].rotation.x = swing
	_legs[1].rotation.x = -swing
	_arms[0].rotation.x = -swing
	_arms[1].rotation.x = swing
	_wave(delta)


func _sit(delta: float) -> void:
	global_transform = _seat.global_transform * Transform3D(Basis(), CarView.SEAT)
	for i in 2:
		_legs[i].rotation.x = 1.45
		_arms[i].rotation.x = 1.1  # hands on the wheel
	_wave(delta)


func _wave(delta: float) -> void:
	if _emote_left > 0.0:
		_emote_left -= delta
		_arms[1].rotation.x = PI * 0.9 + sin(_emote_left * 12.0) * 0.25  # wave an arm as well
		_bubble.visible = _emote_left > 0.0
