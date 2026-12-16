class_name Chunk
extends RefCounted
## A 16 x 64 x 16 column of blocks, stored as one byte per block.
##
## Index layout: x + 16 * (z + 16 * y). Keeping one flat byte array makes the
## chunk cheap to copy, save and send over the network (16 KB raw).

const SIZE_X := 16
const SIZE_Y := 64
const SIZE_Z := 16
const LAYER := SIZE_X * SIZE_Z
const VOLUME := SIZE_X * SIZE_Y * SIZE_Z

var data := PackedByteArray()


func _init() -> void:
	data.resize(VOLUME)  # resize fills with zeros, and 0 is AIR


static func index(x: int, y: int, z: int) -> int:
	return x + SIZE_X * (z + SIZE_Z * y)


static func in_range(x: int, y: int, z: int) -> bool:
	return x >= 0 and x < SIZE_X and y >= 0 and y < SIZE_Y and z >= 0 and z < SIZE_Z


func get_block(x: int, y: int, z: int) -> int:
	return data[index(x, y, z)]


func set_block(x: int, y: int, z: int, id: int) -> void:
	data[index(x, y, z)] = id


## Highest layer that contains any non-air block, or -1 if the chunk is empty.
## The mesher uses it to skip the empty sky above the ground.
func top_y() -> int:
	for y in range(SIZE_Y - 1, -1, -1):
		var start := y * LAYER
		if data.slice(start, start + LAYER).count(0) != LAYER:
			return y
	return -1


func to_bytes() -> PackedByteArray:
	return data.duplicate()


func load_bytes(bytes: PackedByteArray) -> bool:
	if bytes.size() != VOLUME:
		return false
	data = bytes.duplicate()
	return true
