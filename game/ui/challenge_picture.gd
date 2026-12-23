class_name ChallengePicture
extends Control
## A picture of what a challenge asks, drawn from its file, so a new challenge
## needs no artwork.

const INK := Color("1d3557")
const ART := {
	"robot": preload("res://ui/challenges/robot.svg"), "flower": preload("res://ui/challenges/flower.svg"),
	"heart": preload("res://ui/together/heart.svg"), "figure": preload("res://ui/challenges/two.svg"),
	"brush": preload("res://ui/challenges/brush.svg"),
	"arrow": preload("res://ui/challenges/right.svg"),
}
const ANIMALS: Array[Texture2D] = [
	preload("res://ui/challenges/sheep.svg"), preload("res://ui/challenges/cow.svg"),
	preload("res://ui/challenges/pig.svg"), preload("res://ui/challenges/chicken.svg"),
	preload("res://ui/challenges/rabbit.svg"), preload("res://ui/challenges/duck.svg"),
]

var goal := {}


func _init(challenge := {}) -> void:
	goal = challenge.get("goal", {})
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


static func colour(block: int) -> Color:
	return Blocks.DEFS[block]["side" if block != Blocks.GRASS else "top"][1]


func _draw() -> void:
	match goal.get("type"):
		"place":
			var all := []
			for name in goal["blocks"]:
				for i in int(goal["blocks"][name]):
					all.append(Challenges.block(name))
			_grid(all, 3 if all.size() == 3 else ceili(all.size() / 2.0))
		"pattern":
			var row := []
			for i in int(goal["times"]):
				for name in goal["row"]:
					row.append(Challenges.block(name))
			_grid(row, row.size())
		"tower":
			_tower(int(goal["height"]))
		"build":
			_model()
		"paint":
			_canvas()
		"bridge":
			_bridge(int(goal["length"]))
		"fence":
			_fence(int(goal["inside"][1]), int(goal["inside"][0]))
		"pet":
			var n := int(goal["kinds"])
			_row(ANIMALS.slice(0, n), ceili(n / 2.0) if n > 3 else n)
		"bring":
			_row([ANIMALS[Challenges.animal(goal["animal"])], ART["arrow"], ART["flower"]], 3)
		"plates":
			for x in [0.27, 0.73]:
				var middle := Vector2(size.x * x, size.y * 0.82)
				draw_set_transform(middle, 0.0, Vector2(1.0, 0.35))
				draw_circle(Vector2.ZERO, size.y * 0.34, INK)
				draw_circle(Vector2.ZERO, size.y * 0.29, Color("ffd93d"))
				draw_set_transform(Vector2.ZERO)
				_figure(middle, size.y * 0.7, NetProtocol.COLORS[0 if x < 0.5 else 1])
		"robot":
			_board()


func _figure(foot: Vector2, height: float, color: Color) -> void:
	draw_rect(Rect2(foot - Vector2(height * 0.23, height * 0.5), Vector2(height * 0.46, height * 0.5)), INK)
	draw_rect(Rect2(foot - Vector2(height * 0.18, height * 0.46), Vector2(height * 0.36, height * 0.41)), color)
	draw_circle(foot - Vector2(0, height * 0.7), height * 0.23, INK)
	draw_circle(foot - Vector2(0, height * 0.7), height * 0.18, Color("ffe0c2"))


## Squares in rows, as large as they fit.
func _grid(blocks: Array, columns: int) -> void:
	var rows := ceili(float(blocks.size()) / columns)
	var side := minf(size.x / columns, minf(size.y / rows, 44.0))
	var corner := (size - Vector2(columns, rows) * side) / 2.0
	for i in blocks.size():
		_square(corner + Vector2(i % columns, i / columns) * side, side, colour(blocks[i]))


func _square(at: Vector2, side: float, color: Color) -> void:
	var gap := maxf(1.0, side * 0.05)
	draw_rect(Rect2(at, Vector2.ONE * side).grow(-gap), INK)
	draw_rect(Rect2(at, Vector2.ONE * side).grow(-gap - maxf(1.5, side * 0.08)), color)


func _row(pictures: Array, columns: int) -> void:
	var rows := ceili(float(pictures.size()) / columns)
	var side := minf(size.x / columns, size.y / rows)
	var corner := (size - Vector2(columns, rows) * side) / 2.0
	for i in pictures.size():
		draw_texture_rect(pictures[i], Rect2(corner + Vector2(i % columns, i / columns) * side, Vector2.ONE * side).grow(-2), false)


func _tower(height: int) -> void:
	var side := size.y / height
	var width := minf(size.x * 0.4, maxf(side, 14.0))
	var x := size.x / 2.0 - width - 4.0
	for i in height:
		var at := Vector2(x, size.y - side * (i + 1))
		draw_rect(Rect2(at, Vector2(width, side)), INK)
		draw_rect(Rect2(at, Vector2(width, side)).grow_individual(-2.5, -1.5, -2.5, -1.5), Color("ff9a3c"))
	_number(str(height), Vector2(size.x / 2.0 + 4.0, size.y / 2.0), 44)


func _number(text: String, left_middle: Vector2, font_size: int) -> void:
	draw_string(ThemeDB.fallback_font, left_middle + Vector2(0, font_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)


func _canvas() -> void:
	var all := Challenges.blueprint(goal)
	var wide := Challenges.canvas_size(goal)
	var side := minf(size.x / wide.x, size.y / wide.y)
	var corner := (size - Vector2(wide) * side) / 2.0
	draw_rect(Rect2(corner, Vector2(wide) * side).grow(3), INK)
	for p in all:
		draw_rect(Rect2(corner + Vector2(p.x, wide.y - 1 - p.y) * side, Vector2.ONE * side).grow(-0.5), colour(all[p]))
	if goal.has("canvas"):
		draw_texture_rect(ART["brush"], Rect2(size / 2.0 - Vector2.ONE * size.y * 0.35, Vector2.ONE * size.y * 0.7), false)


## The finished model, seen from above one corner, like on the box of a building kit.
func _model() -> void:
	var all := Challenges.blueprint(goal)
	var low := Vector2.INF
	var high := -Vector2.INF
	for p in all:
		var at := _flat(p)
		low = low.min(at + Vector2(-1, -1.5))
		high = high.max(at + Vector2(1, 1))
	var side := minf(size.x / (high.x - low.x), size.y / (high.y - low.y))
	var zero := (size - (low + high) * side) / 2.0
	var order := all.keys()
	order.sort_custom(func(a, b): return a.x + a.y + a.z < b.x + b.y + b.z)
	for p in order:
		var at := zero + _flat(p) * side
		var c := colour(all[p])
		var top := PackedVector2Array([Vector2(0, -1.0), Vector2(0.9, -0.5), Vector2(0, 0), Vector2(-0.9, -0.5)])
		var left := PackedVector2Array([Vector2(-0.9, -0.5), Vector2(0, 0), Vector2(0, 1), Vector2(-0.9, 0.5)])
		var right := PackedVector2Array([Vector2(0.9, -0.5), Vector2(0, 0), Vector2(0, 1), Vector2(0.9, 0.5)])
		for face in [[top, c.lightened(0.15)], [left, c.darkened(0.12)], [right, c.darkened(0.3)]]:
			var points := PackedVector2Array()
			for corner in face[0]:
				points.append(at + corner * side)
			draw_colored_polygon(points, face[1])
			points.append(points[0])
			draw_polyline(points, Color(INK, 0.55), 1.0, true)


static func _flat(p: Vector3i) -> Vector2:
	return Vector2((p.x - p.z) * 0.9, (p.x + p.z) * 0.5 - p.y)


func _bridge(length: int) -> void:
	var side := minf(size.x / (length + 2), size.y / 2.6)
	var left := (size.x - (length + 2) * side) / 2.0
	var y := size.y * 0.3
	draw_rect(Rect2(left, y + side * 1.4, side * (length + 2), size.y - y - side * 1.4), Color("3f8fe0"))
	for x in [0, length + 1]:
		draw_rect(Rect2(left + x * side, y + side * 0.9, side, size.y - y - side * 0.9), Color("f2dc9b"))
	for i in length:
		_square(Vector2(left + (i + 1) * side, y), side, colour(Blocks.PLANKS))
	_number(str(length), Vector2(size.x / 2.0 - 8.0, size.y * 0.13), 24)


func _fence(across: int, down: int) -> void:
	var side := minf(size.x / (across + 2), size.y / (down + 2))
	var corner := (size - Vector2(across + 2, down + 2) * side) / 2.0
	draw_rect(Rect2(corner + Vector2.ONE * side * 0.5, Vector2(across + 1, down + 1) * side), Color("6cc24a"))
	for x in across + 2:
		for y in down + 2:
			if x in [0, across + 1] or y in [0, down + 1]:
				_square(corner + Vector2(x, y) * side, side, colour(Blocks.PLANKS))
			else:
				draw_rect(Rect2(corner + Vector2(x, y) * side, Vector2.ONE * side), Color(INK, 0.35), false, 1.0)


func _board() -> void:
	var mat := RobotMat.new(goal["map"])
	var side := minf(minf(size.x / mat.size.x, size.y / mat.size.y), 52.0)
	var corner := (size - Vector2(mat.size) * side) / 2.0
	for cell in mat.tiles:
		var box := Rect2(corner + Vector2(cell) * side, Vector2.ONE * side)
		draw_rect(box.grow(-1), Color("cfe3f5"))
		match mat.tiles[cell]:
			"#": _square(box.position, side, colour(Blocks.STONE))
			"F": draw_texture_rect(ART["flower"], box.grow(side * 0.06), false)
			"R": draw_texture_rect(ART["robot"], box.grow(side * 0.06), false)
			"1", "2", "3":
				for i in mat.wanted[cell]:
					var h: float = side / 3.4
					draw_rect(Rect2(box.position + Vector2(side * 0.18, side - h * (i + 1)), Vector2(side * 0.64, h)).grow(-1), Color("e0a800"))
