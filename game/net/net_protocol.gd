class_name NetProtocol
extends RefCounted
## The small language the PCs speak to each other.
##
## A message is an Array whose first item is its name, for example
##   ["place", Vector3i(10, 30, 12), Blocks.RED]
## turned into bytes by Godot. Objects are never encoded or decoded, so a
## message can only ever contain plain data, not code.
##
## Guest to host: login, name, players, need, photo, done, pose, place, remove, paint, canvas, undo, pet, emote, robot, challenge, alive, bye
## Host to guest: hello, welcome, refused, blocks, state, nature, petted, robots, challenge, challenge_done, roster, players, need, photo, emote, bye
##
## Raise VERSION whenever a message changes. PCs with different versions then
## say "update the other PC" instead of misunderstanding each other.

## 2: players' names and pictures, 3: ages and removed players, 4: animals and time of day,
## 5: robots, shared challenges and stars, 6: weather, new blocks and animals,
## 7: black, road and chequered blocks, a second shared model
const VERSION := 7
const GAME_PORT := 24680  # the shared game (UDP)
const FIND_PORT := 24681  # "is anybody hosting?" questions (UDP)
const MAX_PLAYERS := 5  # including the host
const MAX_GUESTS := MAX_PLAYERS - 1
## Guests only send tiny messages; anything bigger is not our game.
const MAX_GUEST_MESSAGE := 4096
## Except a player's photo and the list of players, and only from a PC that proved it is paired.
const MAX_PHOTO_MESSAGE := ProfileService.PHOTO_BYTES + 64
const NONCE_BYTES := 16
const FIND_MAGIC := "block-island"
const EMOTES: Array[String] = ["wave", "heart", "come", "look", "thumb"]
## One colour per seat: the host first, then guests 1 to 4.
const COLORS: Array[Color] = [
	Color("ef4b4b"), Color("4c8dff"), Color("ffd93d"), Color("4cd08a"), Color("a06bf0"),
]


static func encode(message: Array) -> PackedByteArray:
	return var_to_bytes(message)


## Returns [] for anything that is not one of our messages.
static func decode(bytes: PackedByteArray) -> Array:
	if bytes.size() < 8 or bytes.decode_u32(0) & 0xFF != TYPE_ARRAY:
		return []
	var value = bytes_to_var(bytes)
	if value is Array and not value.is_empty() and value[0] is String:
		return value
	return []


## True for addresses that only exist inside a home network (or this PC).
static func is_home_address(address: String) -> bool:
	var a := address.trim_prefix("::ffff:")
	var parts := a.split(".")
	if parts.size() != 4:
		return false
	for p in parts:
		if not p.is_valid_int() or int(p) < 0 or int(p) > 255:
			return false
	var first := int(parts[0])
	var second := int(parts[1])
	return first == 10 or first == 127 or (first == 192 and second == 168) \
		or (first == 172 and second >= 16 and second <= 31) or (first == 169 and second == 254)


## This PC's addresses on the home network, for example ["192.168.1.20"].
static func my_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if is_home_address(a) and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out


# ---------- proving who you are ----------
# Both sides know a shared secret (the pairing code the first time, a long
# random-looking token afterwards). Neither side ever sends the secret: each
# sends a fingerprint of it mixed with fresh random numbers from both PCs.

static func hmac(key: PackedByteArray, text: String, nonces: PackedByteArray) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key, text.to_utf8_buffer() + nonces)


static func key_from_code(code: String, nonces: PackedByteArray) -> PackedByteArray:
	return hmac(code.to_utf8_buffer(), "code", nonces)


static func same(a: PackedByteArray, b: PackedByteArray) -> bool:
	return a.size() == b.size() and Crypto.new().constant_time_compare(a, b)


## ENet drops part of the "may get lost" messages when the delay wobbles, as it
## does on Wi-Fi. Ours are tiny, so always send them.
static func never_hold_back(link: ENetPacketPeer) -> void:
	link.throttle_configure(5000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)


# ---------- saying goodbye ----------

## Says "bye" and closes without waiting. ENet's own hang-up would throw away
## a message that is still on its way, so the links are cut silently instead.
## Three copies, because on Wi-Fi one may get lost.
static func say_bye(peer: ENetMultiplayerPeer, ids: Array) -> void:
	var links: Array[ENetPacketPeer] = []
	for id in ids:
		var link := peer.get_peer(id)
		if link and link.get_state() == ENetPacketPeer.STATE_CONNECTED:
			links.append(link)
	for i in 3:
		for link in links:
			link.send(0, encode(["bye"]), ENetPacketPeer.FLAG_UNSEQUENCED)
		if peer.host:
			peer.host.flush()  # each copy travels on its own, or all three would be lost at once
		OS.delay_msec(5)
	for link in links:
		link.reset()
	peer.close()


# ---------- the whole island in one message ----------

static func pack_world(world: VoxelWorld) -> PackedByteArray:
	var all := PackedByteArray()
	for c in world.chunks:
		all.append_array(c.data)
	return all.compress(FileAccess.COMPRESSION_ZSTD)


## Returns one byte array per chunk, or [] if the data is damaged.
static func unpack_world(bytes: PackedByteArray, chunk_count: int) -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	var all := bytes.decompress(chunk_count * Chunk.VOLUME, FileAccess.COMPRESSION_ZSTD)
	if all.size() != chunk_count * Chunk.VOLUME:
		return out
	for i in chunk_count:
		out.append(all.slice(i * Chunk.VOLUME, (i + 1) * Chunk.VOLUME))
	return out


## A block position as one number (x and z up to 1023, y up to 255).
static func pack_pos(p: Vector3i) -> int:
	return p.x | (p.z << 10) | (p.y << 20)


static func unpack_pos(n: int) -> Vector3i:
	return Vector3i(n & 1023, (n >> 20) & 255, (n >> 10) & 1023)
