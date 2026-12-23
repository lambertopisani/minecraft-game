class_name Blocks
extends RefCounted
## Registry of every block type.
##
## A block is stored in the world as one byte: its id. Everything else about a
## block (name, colours, whether you can walk through it) lives here, so adding
## a new block means adding one constant and one entry in DEFS.

const AIR := 0
const BEDROCK := 1
const GRASS := 2
const DIRT := 3
const STONE := 4
const SAND := 5
const WATER := 6
const LOG := 7
const LEAVES := 8
const PLANKS := 9
const BRICK := 10
const RED := 11
const ORANGE := 12
const YELLOW := 13
const GREEN := 14
const BLUE := 15
const PURPLE := 16
const PINK := 17
const WHITE := 18
const SNOW := 19
const ICE := 20
const CACTUS := 21
const PALM := 22
const PINE := 23
const BLACK := 24
const ROAD := 25
const CHEQUERED := 26

const COUNT := 27

## Order of blocks in the picture bar at the bottom of the screen.
const PALETTE: Array[int] = [
	GRASS, DIRT, STONE, SAND, PLANKS, LOG, LEAVES, BRICK, WATER,
	RED, ORANGE, YELLOW, GREEN, BLUE, PURPLE, PINK, WHITE, BLACK,
	SNOW, ICE, CACTUS, PALM, PINE, ROAD, CHEQUERED,
]

## The bar shows one group at a time, so the pictures can be big. Each entry is
## the place in PALETTE where a group starts: things from nature and for
## building, then colours, then things from the snow, the beach, the desert
## and the race track. Keys 1 to 9 reach every block of a group.
const GROUPS: Array[int] = [0, 9, 18]
const COLOURS := 1  # the group to paint with

## Each face is [pattern, colour]. Patterns are drawn by TextureAtlas.
## solid: you bump into it. opaque: it hides the faces of blocks behind it.
static var DEFS: Dictionary = {
	BEDROCK: {"name": "Bottom rock", "solid": true, "opaque": true, "breakable": false,
		"top": ["speckle", Color("4b4b57")], "side": ["speckle", Color("4b4b57")], "bottom": ["speckle", Color("4b4b57")]},
	GRASS: {"name": "Grass", "solid": true, "opaque": true, "breakable": true,
		"top": ["speckle", Color("6cc24a")], "side": ["grass_side", Color("8b5a3c")], "bottom": ["speckle", Color("8b5a3c")]},
	DIRT: {"name": "Dirt", "solid": true, "opaque": true, "breakable": true,
		"top": ["speckle", Color("8b5a3c")], "side": ["speckle", Color("8b5a3c")], "bottom": ["speckle", Color("8b5a3c")]},
	STONE: {"name": "Stone", "solid": true, "opaque": true, "breakable": true,
		"top": ["speckle", Color("9a9aa6")], "side": ["speckle", Color("9a9aa6")], "bottom": ["speckle", Color("9a9aa6")]},
	SAND: {"name": "Sand", "solid": true, "opaque": true, "breakable": true,
		"top": ["speckle", Color("f2dc9b")], "side": ["speckle", Color("f2dc9b")], "bottom": ["speckle", Color("f2dc9b")]},
	WATER: {"name": "Water", "solid": false, "opaque": false, "breakable": true,
		"top": ["water", Color("3f8fe0")], "side": ["water", Color("3f8fe0")], "bottom": ["water", Color("3f8fe0")]},
	LOG: {"name": "Tree trunk", "solid": true, "opaque": true, "breakable": true,
		"top": ["log_top", Color("c9995e")], "side": ["log_side", Color("7a5230")], "bottom": ["log_top", Color("c9995e")]},
	LEAVES: {"name": "Leaves", "solid": true, "opaque": true, "breakable": true,
		"top": ["leaves", Color("3f9e45")], "side": ["leaves", Color("3f9e45")], "bottom": ["leaves", Color("3f9e45")]},
	PLANKS: {"name": "Planks", "solid": true, "opaque": true, "breakable": true,
		"top": ["planks", Color("d2a26a")], "side": ["planks", Color("d2a26a")], "bottom": ["planks", Color("d2a26a")]},
	BRICK: {"name": "Brick", "solid": true, "opaque": true, "breakable": true,
		"top": ["brick", Color("c0563f")], "side": ["brick", Color("c0563f")], "bottom": ["brick", Color("c0563f")]},
	RED: {"name": "Red", "solid": true, "opaque": true, "breakable": true,
		"top": ["soft", Color("ef4b4b")], "side": ["soft", Color("ef4b4b")], "bottom": ["soft", Color("ef4b4b")]},
	ORANGE: {"name": "Orange", "solid": true, "opaque": true, "breakable": true,
		"top": ["soft", Color("ff9a3c")], "side": ["soft", Color("ff9a3c")], "bottom": ["soft", Color("ff9a3c")]},
	YELLOW: {"name": "Yellow", "solid": true, "opaque": true, "breakable": true,
		"top": ["soft", Color("ffd93d")], "side": ["soft", Color("ffd93d")], "bottom": ["soft", Color("ffd93d")]},
	GREEN: {"name": "Green", "solid": true, "opaque": true, "breakable": true,
		"top": ["soft", Color("4cd08a")], "side": ["soft", Color("4cd08a")], "bottom": ["soft", Color("4cd08a")]},
	BLUE: {"name": "Blue", "solid": true, "opaque": true, "breakable": true,
		"top": ["soft", Color("4c8dff")], "side": ["soft", Color("4c8dff")], "bottom": ["soft", Color("4c8dff")]},
	PURPLE: {"name": "Purple", "solid": true, "opaque": true, "breakable": true,
		"top": ["soft", Color("a06bf0")], "side": ["soft", Color("a06bf0")], "bottom": ["soft", Color("a06bf0")]},
	PINK: {"name": "Pink", "solid": true, "opaque": true, "breakable": true,
		"top": ["soft", Color("ff8fc8")], "side": ["soft", Color("ff8fc8")], "bottom": ["soft", Color("ff8fc8")]},
	WHITE: {"name": "White", "solid": true, "opaque": true, "breakable": true,
		"top": ["soft", Color("f5f5f0")], "side": ["soft", Color("f5f5f0")], "bottom": ["soft", Color("f5f5f0")]},
	SNOW: {"name": "Snow", "solid": true, "opaque": true, "breakable": true,
		"top": ["snow", Color("f4f9ff")], "side": ["snow", Color("f4f9ff")], "bottom": ["snow", Color("f4f9ff")]},
	ICE: {"name": "Ice", "solid": true, "opaque": true, "breakable": true,
		"top": ["ice", Color("a5dcf5")], "side": ["ice", Color("a5dcf5")], "bottom": ["ice", Color("a5dcf5")]},
	CACTUS: {"name": "Cactus", "solid": true, "opaque": true, "breakable": true,
		"top": ["cactus_top", Color("58a653")], "side": ["cactus", Color("58a653")], "bottom": ["cactus", Color("58a653")]},
	PALM: {"name": "Palm leaves", "solid": true, "opaque": true, "breakable": true,
		"top": ["palm", Color("7cc04b")], "side": ["palm", Color("7cc04b")], "bottom": ["palm", Color("7cc04b")]},
	PINE: {"name": "Pine branches", "solid": true, "opaque": true, "breakable": true,
		"top": ["snow", Color("f4f9ff")], "side": ["pine", Color("2f7358")], "bottom": ["leaves", Color("2f7358")]},
	BLACK: {"name": "Black", "solid": true, "opaque": true, "breakable": true,
		"top": ["soft", Color("35353f")], "side": ["soft", Color("35353f")], "bottom": ["soft", Color("35353f")]},
	ROAD: {"name": "Road", "solid": true, "opaque": true, "breakable": true,
		"top": ["speckle", Color("5b5c68")], "side": ["speckle", Color("5b5c68")], "bottom": ["speckle", Color("5b5c68")]},
	CHEQUERED: {"name": "Chequered", "solid": true, "opaque": true, "breakable": true,
		"top": ["chequered", Color("f5f5f0")], "side": ["chequered", Color("f5f5f0")], "bottom": ["chequered", Color("f5f5f0")]},
}

# Fast lookup tables, built once from DEFS (index = block id).
static var _solid := PackedByteArray()
static var _opaque := PackedByteArray()


static func _ensure_tables() -> void:
	if _solid.size() == COUNT:
		return
	_solid.resize(COUNT)
	_opaque.resize(COUNT)
	for id in COUNT:
		var d: Dictionary = DEFS.get(id, {})
		_solid[id] = 1 if d.get("solid", false) else 0
		_opaque[id] = 1 if d.get("opaque", false) else 0


## Number of the group that holds this place in PALETTE.
static func group_of(index: int) -> int:
	for g in range(GROUPS.size() - 1, -1, -1):
		if index >= GROUPS[g]:
			return g
	return 0


## Where a group ends in PALETTE (one past its last block).
static func group_end(group: int) -> int:
	return GROUPS[group + 1] if group + 1 < GROUPS.size() else PALETTE.size()


static func is_solid(id: int) -> bool:
	_ensure_tables()
	return _solid[id] == 1


static func is_opaque(id: int) -> bool:
	_ensure_tables()
	return _opaque[id] == 1


## Returns a copy of the opaque table, so threads can read it without locks.
static func opaque_table() -> PackedByteArray:
	_ensure_tables()
	return _opaque.duplicate()


static func is_breakable(id: int) -> bool:
	return DEFS.has(id) and DEFS[id].get("breakable", false)


static func is_placeable(id: int) -> bool:
	return PALETTE.has(id)


static func display_name(id: int) -> String:
	return DEFS[id]["name"] if DEFS.has(id) else "Air"
