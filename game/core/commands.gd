class_name WorldCommands
extends RefCounted
## The one path every world change goes through.
##
## A command is a small Dictionary, for example
##   {"type": "place", "pos": Vector3i(10, 30, 12), "block": Blocks.RED}
##   {"type": "remove", "pos": Vector3i(10, 30, 12)}
##   {"type": "paint", "pos": Vector3i(10, 30, 12), "block": Blocks.RED}, gives a block another colour
## In shared play the host runs guests' requests through here too, so everybody
## plays by the same rules. `who` is the player's seat (0 = this PC's player).
##
## Rules live in validate(). apply() checks them, changes the world and records
## the change so a child can always press Undo. Everybody has their own Undo, so
## nobody can undo a sister's or brother's work.

const MAX_UNDO := 200

var world: VoxelWorld
## Seat number -> that player's changes, oldest first.
var undo_stacks := {}
## Functions that return true if a position is occupied (for example by a
## player's body), so a block is never placed inside someone.
var blockers: Array[Callable] = []


func _init(p_world: VoxelWorld) -> void:
	world = p_world


static func place(pos: Vector3i, block_id: int) -> Dictionary:
	return {"type": "place", "pos": pos, "block": block_id}


static func remove(pos: Vector3i) -> Dictionary:
	return {"type": "remove", "pos": pos}


static func paint(pos: Vector3i, block_id: int) -> Dictionary:
	return {"type": "paint", "pos": pos, "block": block_id}


func is_blocked(pos: Vector3i) -> bool:
	for b in blockers:
		if b.call(pos):
			return true
	return false


## Returns "" if the command is allowed, otherwise a short reason (for logs
## and tests; children never see an error message).
func check(cmd: Dictionary) -> String:
	if not cmd.has("type") or not cmd.has("pos") or not (cmd["pos"] is Vector3i):
		return "malformed"
	var pos: Vector3i = cmd["pos"]
	if not world.in_bounds(pos):
		return "out_of_bounds"
	var current := world.get_block(pos)
	match cmd["type"]:
		"place":
			var block: int = cmd.get("block", -1)
			if not Blocks.is_placeable(block):
				return "not_placeable"
			if current != Blocks.AIR and current != Blocks.WATER:
				return "occupied"
			if Blocks.is_solid(block) and is_blocked(pos):
				return "player_in_the_way"
			return ""
		"remove":
			if current == Blocks.AIR:
				return "nothing_there"
			if not Blocks.is_breakable(current):
				return "unbreakable"
			return ""
		"paint":
			if not (cmd.get("block") is int) or not Challenges.is_paint(cmd["block"]):
				return "not_a_colour"
			if not Blocks.is_solid(current) or not Blocks.is_breakable(current):
				return "nothing_to_paint"
			return ""
	return "unknown_type"


func validate(cmd: Dictionary) -> bool:
	return check(cmd) == ""


## Applies a command if it is allowed. Returns true if the world changed.
func apply(cmd: Dictionary, who := 0) -> bool:
	if not validate(cmd):
		return false
	var pos: Vector3i = cmd["pos"]
	var old := world.get_block(pos)
	var new_id: int = cmd["block"] if cmd["type"] != "remove" else Blocks.AIR
	if not world.set_block(pos, new_id):
		return false
	var undo_stack := _stack(who)
	undo_stack.append({"pos": pos, "old": old, "new": new_id})
	if undo_stack.size() > MAX_UNDO:
		undo_stack.pop_front()
	return true


## A white wall to paint on, all at once and not in anybody's Undo. Returns false
## if something is in the way.
func put_canvas(corner: Vector3i, size: Vector2i) -> bool:
	if not _canvas_fits(corner, size, func(id): return id == Blocks.AIR):
		return false
	for y in size.y:
		for x in size.x:
			world.set_block(corner + Vector3i(x, y, 0), Blocks.WHITE)
	return true


func take_canvas(corner: Vector3i, size: Vector2i) -> void:
	if _canvas_fits(corner, size, func(id): return id == Blocks.AIR or Challenges.is_paint(id)):
		for y in size.y:
			for x in size.x:
				world.set_block(corner + Vector3i(x, y, 0), Blocks.AIR)


func _canvas_fits(corner: Vector3i, size: Vector2i, allowed: Callable) -> bool:
	if size.x < 1 or size.y < 1 or size.x > Challenges.MAX_CANVAS or size.y > Challenges.MAX_CANVAS \
			or not world.in_bounds(corner) or not world.in_bounds(corner + Vector3i(size.x - 1, size.y - 1, 0)):
		return false
	for y in size.y:
		for x in size.x:
			if not allowed.call(world.get_block(corner + Vector3i(x, y, 0))):
				return false
	return true


func _stack(who: int) -> Array:
	if not undo_stacks.has(who):
		undo_stacks[who] = []
	return undo_stacks[who]


func can_undo(who := 0) -> bool:
	return not _stack(who).is_empty()


## Reverts that player's most recent change. Skips changes that someone has since
## overwritten, or that would trap a player inside a block.
func undo(who := 0) -> bool:
	var undo_stack := _stack(who)
	while not undo_stack.is_empty():
		var entry: Dictionary = undo_stack.pop_back()
		var pos: Vector3i = entry["pos"]
		if world.get_block(pos) != entry["new"]:
			continue
		if Blocks.is_solid(entry["old"]) and is_blocked(pos):
			continue
		world.set_block(pos, entry["old"])
		return true
	return false
