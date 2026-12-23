class_name WeatherView
extends Node3D
## Draws the weather: clouds of blocks, rain or snow, and a rainbow opposite the sun.
## What weather it is, is decided in core/weather.gd.

const DROPS := 1600
const CLOUDS := 45
const CLOUD_SHAPES := 3
const CLOUD_HEIGHT := 92.0
const FIELD := 330.0  # the clouds repeat after this many blocks
const DRIFT := 3  # how often they cross the field in one day; whole, so midnight has no jump
const RAINBOW: Array[Color] = [
	Color("ef4b4b"), Color("ff9a3c"), Color("ffd93d"), Color("4cd08a"), Color("4c8dff"), Color("5a5fd8"), Color("a06bf0"),
]

var _map: RainMap
var _clouds: Array[MultiMesh] = []
var _cloud_material: StandardMaterial3D
var _places: Array[Vector3] = []  # x, how full the sky must be for this cloud, z
var _rain: MeshInstance3D
var _rain_material := ShaderMaterial.new()
var _clock := 0.0
var _rainbow: MeshInstance3D
var _rainbow_material: StandardMaterial3D


## Everything here is on `layer`, which the islands' pictures leave out.
func setup(layer: int) -> void:
	_make_clouds(layer)
	_make_rain(layer)
	_make_rainbow(layer)


## Another island is on the screen.
func show_island(world: VoxelWorld) -> void:
	_map = RainMap.new(world)
	_rain_material.set_shader_parameter("heights", _map.texture)
	_rain_material.set_shader_parameter("island", Vector2(world.size_x(), world.size_z()))


func refresh(chunks: Array[Vector2i]) -> void:
	if _map:
		_map.refresh(chunks)


func show_weather(weather: Weather, day: DayClock, eye: Vector3, tint: Color, delta: float) -> void:
	_show_clouds(weather, day, eye, tint)
	if _map and weather.clouds > 0.5:
		_map.work(eye)
	_rain.visible = weather.wet > 0.0
	if _rain.visible:
		_clock += delta
		var colour := Color(1, 1, 1, 0.92) if weather.flakes else Color(0.66, 0.82, 1.0, 0.55)
		var values := {
			"eye": eye, "clock": _clock, "amount": weather.wet, "speed": 2.2 if weather.flakes else 17.0,
			"sway": 0.7 if weather.flakes else 0.0, "size": Vector2(0.1, 0.1) if weather.flakes else Vector2(0.04, 0.6),
			"colour": Color(colour.r * tint.r, colour.g * tint.g, colour.b * tint.b, colour.a),
		}
		for value in values:
			_rain_material.set_shader_parameter(value, values[value])
	else:
		_clock = 0.0
	var glow := weather.rainbow * day.daylight()
	_rainbow.visible = glow > 0.0
	if _rainbow.visible:
		_rainbow_material.albedo_color.a = glow
		var sun := day.sun_direction()
		var away := Vector3(-sun.x, 0, -sun.z).normalized()
		_rainbow.position = eye + away * 120.0 + Vector3.DOWN * 18.0
		_rainbow.rotation.y = atan2(-away.x, -away.z)


func _show_clouds(weather: Weather, day: DayClock, eye: Vector3, tint: Color) -> void:
	# More than white, because the undersides are dark.
	var grey := lerpf(1.7, 1.25, smoothstep(0.5, 1.0, weather.clouds))
	_cloud_material.albedo_color = Color(tint.r * grey, tint.g * grey, tint.b * grey)
	for i in CLOUDS:
		var place := _places[i]
		var x := place.x + day.time * FIELD * DRIFT
		var at := Vector2(fposmod(x - eye.x, FIELD), fposmod(place.z - eye.z, FIELD)) - Vector2(FIELD, FIELD) / 2.0
		# They grow when the sky fills, and are gone before they jump to the other side.
		var full := smoothstep(place.y - 0.12, place.y + 0.12, weather.clouds) * smoothstep(FIELD / 2.0, FIELD / 2.0 - 35.0, at.length())
		var basis := Basis.from_scale(Vector3.ONE * maxf(full, 0.0001))
		_clouds[i % CLOUD_SHAPES].set_instance_transform(i / CLOUD_SHAPES,
			Transform3D(basis, Vector3(eye.x + at.x, CLOUD_HEIGHT + place.y * 8.0, eye.z + at.y)))


func _make_clouds(layer: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11  # the same clouds on every PC
	_cloud_material = StandardMaterial3D.new()
	_cloud_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cloud_material.vertex_color_use_as_albedo = true
	for shape in CLOUD_SHAPES:
		var boxes := []
		for i in 5:
			var size := Vector3(rng.randi_range(9, 18), rng.randi_range(3, 5), rng.randi_range(8, 14))
			boxes.append([size, Vector3(rng.randf_range(-12, 12), size.y / 2.0 + i * 0.05, rng.randf_range(-8, 8)), Color.WHITE])
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = AnimalView._mesh(boxes)
		many.instance_count = CLOUDS / CLOUD_SHAPES
		_clouds.append(many)
		var m := MultiMeshInstance3D.new()
		m.multimesh = many
		m.material_override = _cloud_material
		m.layers = layer
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.custom_aabb = AABB(Vector3(-1000, 0, -1000), Vector3(3000, 200, 3000))
		add_child(m)
	for i in CLOUDS:
		_places.append(Vector3(rng.randf() * FIELD, (i + 0.5) / CLOUDS, rng.randf() * FIELD))


func _make_rain(layer: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var places := PackedVector3Array()
	var corners := PackedVector2Array()
	var numbers := PackedVector2Array()
	var order := PackedInt32Array()
	for i in DROPS:
		var first := places.size()
		var place := Vector3(rng.randf(), rng.randf(), rng.randf())
		var number := Vector2((i + 0.5) / DROPS, rng.randf())
		for corner in [Vector2(-0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, -0.5)]:
			places.append(place)
			corners.append(corner)
			numbers.append(number)
		order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = numbers
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_rain_material.shader = preload("res://render/rain.gdshader")
	_rain = MeshInstance3D.new()
	_rain.mesh = mesh
	_rain.material_override = _rain_material
	_rain.layers = layer
	_rain.custom_aabb = AABB(Vector3(-1000, -1000, -1000), Vector3(3000, 3000, 3000))
	_rain.visible = false
	add_child(_rain)


func _make_rainbow(layer: int) -> void:
	const STEPS := 48
	const INSIDE := 76.0
	const BAND := 2.2
	var corners := PackedVector3Array()
	var colours := PackedColorArray()
	var order := PackedInt32Array()
	for band in RAINBOW.size():
		var outer := INSIDE + BAND * (RAINBOW.size() - band)
		for i in STEPS + 1:
			var way := Vector3(cos(PI * i / STEPS), sin(PI * i / STEPS), 0)
			var first := corners.size()
			corners.append_array([way * outer, way * (outer - BAND)])
			colours.append_array([Color(RAINBOW[band], 0.7), Color(RAINBOW[band], 0.7)])
			if i < STEPS:
				order.append_array([first, first + 1, first + 2, first + 1, first + 3, first + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_rainbow_material = StandardMaterial3D.new()
	_rainbow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rainbow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rainbow_material.vertex_color_use_as_albedo = true
	_rainbow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rainbow_material.disable_fog = true
	_rainbow_material.render_priority = -1  # behind water
	_rainbow = MeshInstance3D.new()
	_rainbow.mesh = mesh
	_rainbow.material_override = _rainbow_material
	_rainbow.layers = layer
	_rainbow.visible = false
	add_child(_rainbow)
