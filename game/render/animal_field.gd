class_name AnimalField
extends Node3D
## Draws all animals of the island on the screen, from the numbers of
## AnimalHerd.state(): made on this PC, or sent by the PC that owns the island.

var views: Array[AnimalView] = []
var material := StandardMaterial3D.new()


func _init() -> void:
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true


func show_state(s: PackedFloat32Array) -> void:
	var count := s.size() / AnimalHerd.FIELDS
	while views.size() > count:
		views.pop_back().queue_free()
	for i in count:
		var at := i * AnimalHerd.FIELDS
		var kind := clampi(int(s[at]), 0, Animals.KINDS.size() - 1)
		if i < views.size() and views[i].kind != kind:
			views[i].queue_free()
			views[i] = _new_view(kind)
		elif i >= views.size():
			views.append(_new_view(kind))
		views[i].set_pose(Vector3(s[at + 1], s[at + 2], s[at + 3]), s[at + 4], int(s[at + 5]))


func _new_view(kind: int) -> AnimalView:
	var v := AnimalView.new()
	v.setup(kind, material)
	add_child(v)
	return v


## Number of the nearest animal in this direction, or -1.
func aimed_at(eye: Vector3, direction: Vector3, reach: float) -> int:
	var best := -1
	for i in views.size():
		var hit = views[i].box().intersects_ray(eye, direction)
		if hit != null and eye.distance_to(hit) < reach:
			reach = eye.distance_to(hit)
			best = i
	return best


func show_heart(index: int) -> void:
	if index >= 0 and index < views.size():
		views[index].show_heart()
