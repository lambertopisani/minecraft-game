class_name Basket
extends RefCounted
## What one child has collected to build with: how many of each block.
##
## The game asks for a change to the island and hears later that it happened
## (a visitor has to wait for the PC that owns the island). So a block leaves the
## basket when it is asked for, and comes back if the island never changes.
## Things only go in once they are really gone from the island.

const MOST := 999  # of one block
const WAIT_MS := 3000  # an answer that takes longer is not coming
const MAX_DEALS := WorldCommands.MAX_UNDO

## Things that turn into something else: a tree trunk gives 4 planks.
const TURNS_INTO := {Blocks.LOG: [Blocks.PLANKS, 4]}
## Nobody can pick up water, and a trunk is planks once it is in the basket.
const NEVER_HELD: Array[int] = [Blocks.AIR, Blocks.WATER, Blocks.LOG]

var blocks := {}  # block id -> how many

var _asked := {}  # position -> [block, or AIR for taking away; when]
var _undos: Array[int] = []  # when Undo was asked for
var _deals: Array[Dictionary] = []  # what this child changed, for Undo


static func holds(block: int) -> bool:
	return Blocks.is_placeable(block) and not NEVER_HELD.has(block)


## What taking this block away gives: [block, how many].
static func gives(block: int) -> Array:
	if TURNS_INTO.has(block):
		return TURNS_INTO[block]
	return [block, 1] if holds(block) else [Blocks.AIR, 0]


func count(block: int) -> int:
	return blocks.get(block, 0)


func add(block: int, how_many: int) -> void:
	blocks[block] = clampi(count(block) + how_many, 0, MOST)


## Takes one out to put it at `pos`. False if there is none, or if it is already on its way.
func ask_place(pos: Vector3i, block: int, now: int) -> bool:
	if count(block) < 1 or _asked.has(pos):
		return false
	add(block, -1)
	_asked[pos] = [block, now]
	return true


func ask_remove(pos: Vector3i, now: int) -> void:
	if not _asked.has(pos):
		_asked[pos] = [Blocks.AIR, now]


func ask_undo(now: int) -> void:
	_undos.append(now)


## Call for every block that changes on the island. Returns what went into the
## basket: [block, how many], or [].
func on_block(pos: Vector3i, old: int, new_id: int) -> Array:
	if _asked.has(pos) and _asked[pos][0] == new_id:
		_asked.erase(pos)
		var got := gives(old) if new_id == Blocks.AIR else [Blocks.AIR, 0]
		_deals.append({"pos": pos, "old": old, "new": new_id, "got": got})
		if _deals.size() > MAX_DEALS:
			_deals.pop_front()
		if got[1] == 0:
			return []
		add(got[0], got[1])
		return got
	if not _undos.is_empty():
		for i in range(_deals.size() - 1, -1, -1):
			var d := _deals[i]
			if d["pos"] == pos and d["old"] == new_id and d["new"] == old:
				_undos.pop_front()
				_deals.remove_at(i)
				if old == Blocks.AIR:
					add(d["got"][0], -d["got"][1])
				else:
					add(old, 1)
				break
	return []


## Puts back what was never placed. Returns true if the basket changed.
func tidy(now: int) -> bool:
	var changed := false
	for pos in _asked.keys():
		if now - _asked[pos][1] > WAIT_MS:
			changed = _give_back(pos) or changed
	while not _undos.is_empty() and now - _undos[0] > WAIT_MS:
		_undos.pop_front()
	return changed


## On another island nothing of this one is on its way any more.
func leave_island() -> void:
	for pos in _asked.keys():
		_give_back(pos)
	_undos.clear()
	_deals.clear()


func _give_back(pos: Vector3i) -> bool:
	var block: int = _asked[pos][0]
	_asked.erase(pos)
	if block != Blocks.AIR:
		add(block, 1)
	return block != Blocks.AIR


func to_dict() -> Dictionary:
	var out := {}
	for block in blocks:
		if blocks[block] > 0:
			out[str(block)] = blocks[block]
	return out


static func from_dict(saved) -> Basket:
	var basket := Basket.new()
	if saved is Dictionary:
		for key in saved:
			var how_many = saved[key]
			if str(key).is_valid_int() and holds(int(key)) and (how_many is float or how_many is int):
				basket.add(int(key), int(how_many))
	return basket
