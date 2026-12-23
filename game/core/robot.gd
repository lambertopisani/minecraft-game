class_name Robot
extends RefCounted
## The robot helper: follows picture cards one by one. No graphics here.
##
## `ground` says where it can stand and puts blocks down. There are two kinds:
## RobotMat, the board of a puzzle, and RobotIsland, the real island.

const SIDES: Array[String] = ["up", "right", "down", "left"]
const STEPS: Array[Vector3i] = [Vector3i(0, 0, -1), Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(-1, 0, 0)]
const WALL := 1000  # floor_at() of a place that is too high, or off the board
const MAX_SLOTS := 8
const MAX_LOOP_SLOTS := 4
const MAX_TIMES := 9

var ground
var pos: Vector3i  # the space it is in; the block below is what it stands on
var side := 0  # where it looks: a place in SIDES


func _init(p_ground, p_pos: Vector3i, p_side: int) -> void:
	ground = p_ground
	pos = p_pos
	side = p_side


## The cards in the order they are done, with every repeat written out:
## [{"card", "row": 0 for the program or 1 for the repeated row, "at": place in it}]
static func unroll(program: Array, loop: Array, times: int) -> Array:
	var out := []
	for i in program.size():
		if program[i] != "loop":
			out.append({"card": program[i], "row": 0, "at": i})
			continue
		for t in times:
			for j in loop.size():
				out.append({"card": loop[j], "row": 1, "at": j})
	return out


## Does one card. Returns false if something was in the way.
func do(card: String) -> bool:
	match card:
		"up", "right", "down", "left":
			side = SIDES.find(card)
			return _forward()
		"forward":
			return _forward()
		"turn_left":
			side = posmod(side - 1, 4)
		"turn_right":
			side = posmod(side + 1, 4)
		"wall_turn":
			if wall_ahead():
				side = posmod(side + 1, 4)
		"block":
			if not ground.put(pos):
				return false
			pos.y += 1
	return true


## It climbs one block, like the children do, and can step down from any height.
func wall_ahead() -> bool:
	var next := pos + STEPS[side]
	return ground.floor_at(next.x, next.z, pos.y + 1) == WALL


func _forward() -> bool:
	if wall_ahead():
		return false
	pos += STEPS[side]
	pos.y = ground.floor_at(pos.x, pos.z, pos.y + 1)
	return true
