class_name ChunkMesher
extends RefCounted
## Turns one chunk of block data into triangles the graphics card can draw.
##
## Only faces that touch something see-through (air or water) are drawn, so the
## thousands of hidden faces underground cost nothing. Each face gets a fixed
## brightness (top brightest, bottom darkest), which gives the blocks shape
## without real-time lighting: cheap enough for a 2016 laptop.
##
## build_arrays() only reads data, so it is safe to run on background threads.

## The six directions. Corners are listed clockwise as seen from outside the
## block, which is what Godot treats as the front of a triangle.
const FACES := [
	{"dir": Vector3i(1, 0, 0), "shade": 0.80, "tile": 1,
		"corners": [Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(1, 0, 0)]},
	{"dir": Vector3i(-1, 0, 0), "shade": 0.80, "tile": 1,
		"corners": [Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(0, 0, 1)]},
	{"dir": Vector3i(0, 1, 0), "shade": 1.00, "tile": 0,
		"corners": [Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1)]},
	{"dir": Vector3i(0, -1, 0), "shade": 0.55, "tile": 2,
		"corners": [Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, 0)]},
	{"dir": Vector3i(0, 0, 1), "shade": 0.90, "tile": 1,
		"corners": [Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 0, 1)]},
	{"dir": Vector3i(0, 0, -1), "shade": 0.90, "tile": 1,
		"corners": [Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0), Vector3(0, 0, 0)]},
]

## Texture corners matching the corner order above (bottom, top, top, bottom).
const UV_CORNERS := [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]

## Water surface sits a little below the block top, which looks calmer.
const WATER_DROP := 0.12


## Returns {"opaque": Array or null, "water": Array or null}. Each Array is in
## Godot's Mesh.ARRAY_* layout, ready for ArrayMesh.add_surface_from_arrays().
static func build_arrays(world: VoxelWorld, cx: int, cz: int, atlas: TextureAtlas, opaque_table: PackedByteArray) -> Dictionary:
	var chunk := world.get_chunk(cx, cz)
	var solid := _Surface.new()
	var water := _Surface.new()
	var data := chunk.data
	var top := chunk.top_y()
	var ox := cx * Chunk.SIZE_X
	var oz := cz * Chunk.SIZE_Z
	var uv_rects: Array[Rect2] = []
	for t in atlas.tile_count:
		uv_rects.append(atlas.tile_uv_rect(t))

	for y in top + 1:
		for z in Chunk.SIZE_Z:
			for x in Chunk.SIZE_X:
				var id := data[x + 16 * (z + 16 * y)]
				if id == Blocks.AIR:
					continue
				# Most blocks are buried on all six sides: skip those quickly.
				if x > 0 and x < 15 and z > 0 and z < 15 and y > 0 and y < Chunk.SIZE_Y - 1:
					var i := x + 16 * (z + 16 * y)
					if opaque_table[data[i + 256]] == 1 and opaque_table[data[i - 256]] == 1 \
							and opaque_table[data[i + 1]] == 1 and opaque_table[data[i - 1]] == 1 \
							and opaque_table[data[i + 16]] == 1 and opaque_table[data[i - 16]] == 1:
						continue
				var is_water := id == Blocks.WATER
				for f in FACES:
					var d: Vector3i = f["dir"]
					var nx := x + d.x
					var ny := y + d.y
					var nz := z + d.z
					var n: int
					if nx >= 0 and nx < 16 and nz >= 0 and nz < 16 and ny >= 0 and ny < Chunk.SIZE_Y:
						n = data[nx + 16 * (nz + 16 * ny)]
					else:
						n = world.get_block_xyz(ox + nx, ny, oz + nz)
					if is_water:
						if n != Blocks.AIR:
							continue  # only draw water where it meets air
					elif opaque_table[n] == 1:
						continue
					var tile: int = atlas.tiles[id][f["tile"]]
					var target := water if is_water else solid
					var drop := WATER_DROP if is_water and _is_water_top(world, data, ox, oz, x, y, z) else 0.0
					target.add_face(Vector3(ox + x, y, oz + z), f, uv_rects[tile], drop)
	return {"opaque": solid.to_arrays(), "water": water.to_arrays()}


static func _is_water_top(world: VoxelWorld, data: PackedByteArray, ox: int, oz: int, x: int, y: int, z: int) -> bool:
	if y + 1 >= Chunk.SIZE_Y:
		return true
	return data[x + 16 * (z + 16 * (y + 1))] != Blocks.WATER


## Collects vertices for one material.
class _Surface:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func add_face(origin: Vector3, f: Dictionary, uv: Rect2, drop: float) -> void:
		var start := verts.size()
		var shade: float = f["shade"]
		var col := Color(shade, shade, shade)
		var normal := Vector3(f["dir"])
		var corners: Array = f["corners"]
		for i in 4:
			var c: Vector3 = corners[i]
			if drop > 0.0 and c.y > 0.5:
				c.y -= drop
			verts.append(origin + c)
			normals.append(normal)
			var u: Vector2 = ChunkMesher.UV_CORNERS[i]
			uvs.append(uv.position + u * uv.size)
			colors.append(col)
		indices.append_array([start, start + 1, start + 2, start, start + 2, start + 3])

	func face_count() -> int:
		return verts.size() / 4

	func to_arrays():
		if verts.is_empty():
			return null
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		return arrays
