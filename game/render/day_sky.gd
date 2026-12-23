class_name DaySky
extends Node3D
## The sky: its colour, the sun, the moon, stars and fireflies.
##
## The island is drawn without real lights (see ChunkMesher), so night is a colour
## that everything is multiplied with: `tint`. Night stays bright enough to build,
## and blocks keep their colours.

const FAR := 165.0  # just inside what the camera draws
const STARS := 170
const FIREFLIES := 36

const DAY_SKY := Color("8fd3ff")
const DAY_FOG := Color("a9ddff")
const NIGHT_SKY := Color("1f2f66")
const NIGHT_FOG := Color("2c3f7a")
const GLOW_SKY := Color("ffa765")
const NIGHT_TINT := Color(0.5, 0.58, 0.86)
const GLOW_TINT := Color(1.0, 0.86, 0.76)
const GREY_SKY := Color("a9bccb")
const GREY_TINT := Color(0.86, 0.89, 0.94)

## What to multiply the colours of blocks, animals and players with.
var tint := Color.WHITE
var _environment := Environment.new()
var _sun: MeshInstance3D
var _moon: MeshInstance3D
var _stars: MultiMeshInstance3D
var _fireflies: CPUParticles3D


## Everything here is on `layer`, which the islands' pictures leave out.
func setup(layer: int) -> void:
	_environment.background_mode = Environment.BG_COLOR
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color.WHITE
	_environment.fog_enabled = true
	_environment.fog_density = 0.0035
	var holder := WorldEnvironment.new()
	holder.environment = _environment
	add_child(holder)
	_sun = _disc(_sun_picture(), 34.0, layer)
	_moon = _disc(_moon_picture(), 24.0, layer)
	_make_stars(layer)
	_make_fireflies(layer)
	show_time(DayClock.new())


## `grey`: how much of the sky is hidden behind rain clouds, 0 to 1.
func show_time(clock: DayClock, grey := 0.0) -> void:
	var day := clock.daylight()
	var glow := clock.glow() * (1.0 - grey)
	var dull := GREY_SKY * Color.WHITE.lerp(NIGHT_TINT.darkened(0.45), 1.0 - day)
	_environment.background_color = _sky(NIGHT_SKY.lerp(DAY_SKY, day), day, glow).lerp(dull, grey)
	_environment.fog_light_color = _sky(NIGHT_FOG.lerp(DAY_FOG, day), day, glow).lerp(dull, grey)
	tint = NIGHT_TINT.lerp(Color.WHITE, day) * Color.WHITE.lerp(GLOW_TINT, glow) * Color.WHITE.lerp(GREY_TINT, grey * day)
	_sun.position = clock.sun_direction() * FAR
	_moon.position = clock.moon_direction() * FAR
	_sun.visible = _sun.position.y > -30.0
	_moon.visible = _moon.position.y > -30.0
	for one in [_sun, _moon]:
		(one.material_override as StandardMaterial3D).albedo_color.a = 1.0 - grey
	_stars.visible = day < 0.5  # not while the sky is still orange
	(_stars.material_override as StandardMaterial3D).albedo_color.a = maxf(0.0, 1.0 - day * 2.0) * (1.0 - grey)
	_stars.rotation.y = clock.time * TAU * 0.3
	_fireflies.emitting = day < 0.2


## Blue mixed with orange is grey, so the sky turns pink or purple in between.
static func _sky(blue: Color, day: float, glow: float) -> Color:
	var between := Color("8a5a94").lerp(Color("ffcfc4"), day)
	return blue.lerp(between, glow * 2.0) if glow < 0.5 else between.lerp(GLOW_SKY, glow * 2.0 - 1.0)


## The sky moves along with the player; fireflies stay near the ground.
func follow(eye: Vector3, ground: float) -> void:
	for one in [_sun, _moon, _stars]:
		one.get_parent().position = eye
	_fireflies.position = Vector3(eye.x, ground + 1.6, eye.z)


func _sky_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	return m


func _disc(picture: Image, size: float, layer: int) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := MeshInstance3D.new()
	m.mesh = quad
	var mat := _sky_material()
	mat.albedo_texture = ImageTexture.create_from_image(picture)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.render_priority = -1  # behind water and everything else see-through
	m.material_override = mat
	m.layers = layer
	var middle := Node3D.new()
	add_child(middle)
	middle.add_child(m)
	return m


## A round sun of 16 x 16 squares with a soft edge, like the blocks.
static func _sun_picture() -> Image:
	var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d := Vector2(x - 7.5, y - 7.5).length()
			if d < 5.2:
				image.set_pixel(x, y, Color("fff3a8") if d < 3.6 else Color("ffd93d"))
			elif d < 7.6:
				image.set_pixel(x, y, Color(1.0, 0.9, 0.5, 0.3))
	return image


## A moon with a sleeping face.
static func _moon_picture() -> Image:
	var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d := Vector2(x - 7.5, y - 7.5).length()
			if d < 6.2:
				image.set_pixel(x, y, Color("fbf6df") if x + y < 19 else Color("e6dfc4"))
			elif d < 7.6:
				image.set_pixel(x, y, Color(0.95, 0.95, 1.0, 0.18))
	for p in [Vector2i(4, 7), Vector2i(5, 7), Vector2i(10, 7), Vector2i(11, 7), Vector2i(6, 10), Vector2i(7, 11), Vector2i(8, 11), Vector2i(9, 10)]:
		image.set_pixel(p.x, p.y, Color("9a93b5"))
	return image


func _make_stars(layer: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7  # the same stars every night
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = quad
	many.instance_count = STARS
	for i in STARS:
		var at := Vector3.FORWARD.rotated(Vector3.RIGHT, asin(rng.randf_range(0.08, 0.98))).rotated(Vector3.UP, rng.randf() * TAU)
		many.set_instance_transform(i, Transform3D(Basis.looking_at(at).scaled(Vector3.ONE * rng.randf_range(0.6, 1.7)), at * (FAR + 5.0)))
	_stars = MultiMeshInstance3D.new()
	_stars.multimesh = many
	_stars.layers = layer
	var mat := _sky_material()
	mat.render_priority = -2  # behind the moon
	mat.albedo_color = Color("fffbe0")
	_stars.material_override = mat
	var middle := Node3D.new()
	add_child(middle)
	middle.add_child(_stars)


func _make_fireflies(layer: int) -> void:
	var dot := QuadMesh.new()
	dot.size = Vector2(0.07, 0.07)
	var mat := _sky_material()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	dot.material = mat
	var f := CPUParticles3D.new()
	f.mesh = dot
	f.amount = FIREFLIES
	f.lifetime = 5.0
	f.emitting = false
	f.local_coords = false
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	f.emission_box_extents = Vector3(11, 1.2, 11)
	f.gravity = Vector3.ZERO
	f.direction = Vector3.UP
	f.spread = 180.0
	f.initial_velocity_min = 0.15
	f.initial_velocity_max = 0.5
	var shine := Gradient.new()
	shine.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	shine.colors = PackedColorArray([Color(1, 1, 0.5, 0), Color(1, 1, 0.5, 1), Color(0.9, 1, 0.5, 0.35), Color(1, 1, 0.5, 1), Color(1, 1, 0.5, 0)])
	f.color_ramp = shine
	f.layers = layer
	add_child(f)
	_fireflies = f
