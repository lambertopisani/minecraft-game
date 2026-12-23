extends SceneTree
## Takes the pictures of the landscapes for the page where a child picks one.
##
##   godot --path game --windowed --resolution 1280x720 -s res://tests/landscape_shots.gd -- --shots=<folder>
##
## With "--weather" it also takes one of every kind of weather, to look at.

const SEED := 2026
const SIZE := Vector2i(864, 486)  # twice as large as on the page

var folder := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			folder = a.trim_prefix("--shots=")
	root.size = Vector2i(1280, 720)
	_go()


func _go() -> void:
	await process_frame
	var atlas := TextureAtlas.build()
	var sky := DaySky.new()
	root.add_child(sky)
	sky.setup(1)
	var drawn := WeatherView.new()
	root.add_child(drawn)
	drawn.setup(1)
	var camera := Camera3D.new()
	camera.fov = 68.0
	camera.far = 180.0
	root.add_child(camera)
	for landscape in Landscapes.ALL:
		var world := VoxelWorld.new(16, 16)
		TerrainGen.generate(world, SEED, landscape)
		var view := WorldView.new()
		root.add_child(view)
		view.setup(world, atlas)
		view.build_all_now()
		drawn.show_island(world)
		var middle := Vector3(128.5, world.surface_y(128, 128) + 1.0, 128.5)
		var field := AnimalField.new()
		root.add_child(field)
		var clock := DayClock.new()
		clock.time = 0.2
		var eye := Vector3.ZERO
		var target := Vector3.ZERO
		# The side from which the most different things are in view.
		var best := -1.0
		for i in 32:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 32.0)
			for far in [0.0, 20.0, 40.0]:
				var from: Vector3 = middle + way.rotated(Vector3.UP, 1.5) * far
				from.y = maxf(world.surface_y(int(from.x), int(from.z)), TerrainGen.SEA_LEVEL) + 7.0
				var score := _score(world, from, way)
				if score > best:
					best = score
					eye = from
					target = from + way * 12.0 + Vector3.DOWN * 4.2
		if landscape == Landscapes.RACE_TRACK:  # over the garages to the start line
			eye = Vector3(104, 39, 131)
			target = Vector3(131, 26, 101)
		elif landscape == Landscapes.PLAIN:  # a wide view
			eye = Vector3(150, 32, 146)
			target = Vector3(138, 27, 130)
		var way := (target - eye) * Vector3(1, 0, 1)
		var herd := AnimalHerd.new(world, 3)
		var side := way.normalized().rotated(Vector3.UP, -PI / 2.0)
		var kinds: Array = Landscapes.DEFS[landscape]["animals"].keys().slice(0, 2)
		if landscape == Landscapes.RACE_TRACK:
			kinds = []  # too small to see from up there
		var taken: Array[Vector3] = []
		for i in 6 if not kinds.is_empty() else 0:
			for step in 60:  # the nearest free spots on the ground, left and right in turns
				var far := 8.5 + i * 1.4 + step * 0.15
				var at: Vector3 = eye + way.normalized() * far + side * [0.17, -0.18, 0.32, -0.35, 0.0][(i * 2 + step) % 5] * far
				at.y = world.surface_y(int(at.x), int(at.z)) + 1.0
				var ground := world.get_block_xyz(int(at.x), int(at.y) - 1, int(at.z))
				if ground in Landscapes.DEFS[landscape]["ground"] and at.y > TerrainGen.SEA_LEVEL and at.y < eye.y - 3.0 \
						and [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)].all(func(d):
							return world.surface_y(int(at.x) + d.x, int(at.z) + d.z) + 1 == int(at.y)) \
						and taken.all(func(p): return p.distance_to(at) > 2.6):
					taken.append(at)
					herd.add(kinds[i % 2], at, atan2(way.x, way.z) + (i - 2) * 0.35)
					break
		field.show_state(herd.state())
		camera.look_at_from_position(eye, target)
		await _shoot(landscape, sky, drawn, clock, Weather.new(), eye, view, field, SIZE)
		if OS.get_cmdline_user_args().has("--weather"):
			for kind in ["RAIN", "SNOW", "RAINBOW"]:
				var weather := Weather.new()
				weather.show({"RAIN": Weather.RAIN, "SNOW": Weather.SNOW, "RAINBOW": Weather.RAINBOW}[kind])
				weather.glide(20.0)
				if kind == "RAINBOW":
					var sun := clock.sun_direction()
					camera.look_at_from_position(eye, eye + Vector3(-sun.x, 0.12, -sun.z))
				await _shoot(landscape + "-" + kind, sky, drawn, clock, weather, eye, view, field, Vector2i(1280, 720))
				camera.look_at_from_position(eye, target)
		view.free()
		field.free()
	quit()


func _score(world: VoxelWorld, from: Vector3, way: Vector3) -> float:
	var seen := {}
	for near: int in 5:  # nothing right in front of the camera
		for side: int in [-2, 0, 2]:
			var p: Vector3 = from + way * (near + 1) * 2.0 + way.rotated(Vector3.UP, PI / 2.0) * side
			if world.surface_y(int(p.x), int(p.z)) > from.y - 5.0:
				return -1.0
	for turn: int in range(-5, 6):
		for far: int in range(8, 60, 3):
			var p: Vector3 = from + way.rotated(Vector3.UP, turn * 0.09) * far
			if world.in_bounds_xyz(int(p.x), 0, int(p.z)):
				var y := world.surface_y(int(p.x), int(p.z))
				var block := world.get_block_xyz(int(p.x), y, int(p.z))
				if y < TerrainGen.SEA_LEVEL:
					block = Blocks.WATER
				seen[block] = minf(seen.get(block, 0.0) + 1.0, 14.0)
	return seen.values().reduce(func(a, b): return a + b, 0.0)


func _shoot(name: String, sky: DaySky, drawn: WeatherView, clock: DayClock, weather: Weather, eye: Vector3,
		view: WorldView, field: AnimalField, size: Vector2i) -> void:
	sky.show_time(clock, smoothstep(0.5, 1.0, weather.clouds) * 0.9)
	sky.follow(eye, 0.0)
	view.set_tint(sky.tint)
	field.material.albedo_color = sky.tint
	for i in 40:
		drawn.show_weather(weather, clock, eye, sky.tint, 0.1)
		if i > 34:
			await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	image.save_png("%s/%s.png" % [folder, name])
