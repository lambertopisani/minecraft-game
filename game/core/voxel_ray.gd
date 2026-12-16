class_name VoxelRay
extends RefCounted
## Finds which block the player is looking at.
##
## Walks along the ray one block boundary at a time (the "DDA" method), so it
## never skips a block and costs only a few steps for a reach of 6 blocks.
## Water and air are looked through, so you can build under water.


## Returns {} if nothing is hit, otherwise
## {"pos": Vector3i of the block hit, "normal": Vector3i of the face hit,
##  "block": id}. pos + normal is where a new block would go.
static func cast(world: VoxelWorld, origin: Vector3, direction: Vector3, max_distance: float) -> Dictionary:
	var dir := direction.normalized()
	if dir.is_zero_approx():
		return {}
	var cell := Vector3i(floori(origin.x), floori(origin.y), floori(origin.z))
	var step := Vector3i(signi_or_one(dir.x), signi_or_one(dir.y), signi_or_one(dir.z))
	var t_delta := Vector3(
		INF if dir.x == 0.0 else absf(1.0 / dir.x),
		INF if dir.y == 0.0 else absf(1.0 / dir.y),
		INF if dir.z == 0.0 else absf(1.0 / dir.z))
	var t_max := Vector3(
		_first_boundary(origin.x, dir.x, cell.x),
		_first_boundary(origin.y, dir.y, cell.y),
		_first_boundary(origin.z, dir.z, cell.z))
	var normal := Vector3i.ZERO
	var t := 0.0
	while t <= max_distance:
		var id := world.get_block(cell) if cell.y >= 0 else Blocks.AIR
		if id != Blocks.AIR and id != Blocks.WATER and world.in_bounds(cell):
			return {"pos": cell, "normal": normal, "block": id}
		if t_max.x < t_max.y and t_max.x < t_max.z:
			cell.x += step.x
			t = t_max.x
			t_max.x += t_delta.x
			normal = Vector3i(-step.x, 0, 0)
		elif t_max.y < t_max.z:
			cell.y += step.y
			t = t_max.y
			t_max.y += t_delta.y
			normal = Vector3i(0, -step.y, 0)
		else:
			cell.z += step.z
			t = t_max.z
			t_max.z += t_delta.z
			normal = Vector3i(0, 0, -step.z)
	return {}


static func signi_or_one(v: float) -> int:
	return 1 if v >= 0.0 else -1


static func _first_boundary(o: float, d: float, c: int) -> float:
	if d > 0.0:
		return (float(c + 1) - o) / d
	if d < 0.0:
		return (o - float(c)) / -d
	return INF
