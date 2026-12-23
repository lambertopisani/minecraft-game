class_name RobotMat
extends RefCounted
## The board of a robot puzzle, drawn as rows of letters:
##   R robot   F flower   . floor   # rock   1 2 3 build this high here   space: no floor
## x goes right and z goes down the rows.

const ROCK_HEIGHT := 2

var size := Vector2i.ZERO
var start := Vector3i.ZERO
var flower := Vector2i(-1, -1)
var tiles := {}  # Vector2i -> letter
var wanted := {}  # Vector2i -> how many blocks
var heights := {}  # Vector2i -> how many blocks are there now


func _init(map: Array) -> void:
	size = Vector2i(0, map.size())
	for z in map.size():
		size.x = maxi(size.x, map[z].length())
		for x in map[z].length():
			var letter: String = map[z][x]
			var cell := Vector2i(x, z)
			if letter == " ":
				continue
			tiles[cell] = letter
			heights[cell] = ROCK_HEIGHT if letter == "#" else 0
			if letter == "R":
				start = Vector3i(x, 0, z)
			elif letter == "F":
				flower = cell
			elif letter in ["1", "2", "3"]:
				wanted[cell] = int(letter)


func floor_at(x: int, z: int, highest: int) -> int:
	var h: int = heights.get(Vector2i(x, z), Robot.WALL)
	return h if h <= highest else Robot.WALL


func put(at: Vector3i) -> bool:
	heights[Vector2i(at.x, at.z)] = at.y + 1
	return true


## The robot is at the flower, and every number has its blocks.
func solved(robot: Vector3i) -> bool:
	for cell in wanted:
		if heights[cell] != wanted[cell]:
			return false
	return flower.x < 0 or Vector2i(robot.x, robot.z) == flower
