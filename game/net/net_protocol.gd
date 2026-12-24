class_name NetProtocol
extends RefCounted
## The small language the PCs speak to each other.
##
## A message is an Array whose first item is its name, for example
##   ["place", Vector3i(10, 30, 12), Blocks.RED]
## turned into bytes by Godot. Objects are never encoded or decoded, so a
## message can only ever contain plain data, not code.
##
## Guest to host: login, name, players, need, photo, done, order, pose, place, remove, paint, canvas, undo, pet, emote, robot, challenge, ride, car, race, finish, alive, bye
## Host to guest: hello, family, list, ordered, welcome, refused, stop, blocks, state, nature, petted, robots, cars, race, places, challenge, challenge_done, roster, players, need, photo, emote, bye
##
## Raise VERSION whenever a message changes. PCs with different versions then
## say "update the other PC" instead of misunderstanding each other.

## 2: players' names and pictures, 3: ages and removed players, 4: animals and time of day,
## 5: robots, shared challenges and stars, 6: weather, new blocks and animals,
## 7: black, road and chequered blocks, a second shared model,
## 8: encryption, "time to stop", 9: race cars, 10: races, 11: points,
## 12: one family of linked PCs, pictures of shared islands, a colour for each player
const VERSION := 13
const GAME_PORT := 24680  # the shared game (UDP)
const FIND_PORT := 24681  # "is anybody hosting?" questions (UDP)
const PARENT_PORT := 24682  # a parent's PC, see ParentHost (UDP)
const PARENT_FIND_PORT := 24683  # "may I manage you?" questions (UDP)
const MAX_PLAYERS := 5  # including the host
const MAX_GUESTS := MAX_PLAYERS - 1
## Guests only send tiny messages; anything bigger is not our game.
const MAX_GUEST_MESSAGE := 4096
## Except the first one, which holds the introductions of the linked PCs (see Family).
const MAX_LOGIN_MESSAGE := 65536
## Except a player's photo and the list of players, and only from a PC that proved it is paired.
const MAX_PHOTO_MESSAGE := ProfileService.PHOTO_BYTES + 64
const NONCE_BYTES := 16
const FIND_MAGIC := "block-island"
const EMOTES: Array[String] = ["wave", "heart", "come", "look", "thumb"]
## A player keeps one of these everywhere, see ProfileService.color_of().
const COLORS: Array[Color] = [
	Color("ef4b4b"), Color("4c8dff"), Color("ffd93d"), Color("4cd08a"), Color("a06bf0"), Color("ff8a1f"),
	Color("ff8fc8"), Color("2ec4d6"), Color("9a6238"), Color("f7f7f7"), Color("3b4252"), Color("b7e334"),
]
## The picture of a shared island travels as plain pixels, so there is no picture file from elsewhere to open.
const CARD_SIZE := Vector2i(256, 144)
const CARD_BYTES := CARD_SIZE.x * CARD_SIZE.y * 3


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

# The numbers also include the fingerprint of the host's certificate, so a proof
# is worth nothing on a connection that somebody else has the key to.

static func hmac(key: PackedByteArray, text: String, nonces: PackedByteArray) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key, text.to_utf8_buffer() + nonces)


## Six digits for linking two PCs.
static func new_code() -> String:
	var random := Crypto.new().generate_random_bytes(8).decode_u64(0) & 0x7FFFFFFFFFFFFFFF
	return "%06d" % (random % 1000000)


static func key_from_code(code: String, nonces: PackedByteArray) -> PackedByteArray:
	return hmac(code.to_utf8_buffer(), "code", nonces)


## What a PC that connects says about itself. Bound to its key, so nobody else can use the proof.
static func guest_text(device: String, public_key: String, certificate: String) -> String:
	return "guest|%s|%s|%s|" % [device, public_key.sha256_text(), certificate.sha256_text()]


static func same(a: PackedByteArray, b: PackedByteArray) -> bool:
	return a.size() == b.size() and Crypto.new().constant_time_compare(a, b)


# ---------- encryption ----------
# Every connection is encrypted (DTLS, built into Godot). Each PC makes its own
# certificate. A PC gets to know the certificate of another one when they are
# linked, and from then on only talks to the PC that has the key to it.

const TLS_NAME := "block-island"
const MAX_CERTIFICATE := 4096


## Call right after create_server().
static func encrypt_host(peer: ENetMultiplayerPeer, store: PairingStore) -> Error:
	var mine := store.identity()
	return peer.host.dtls_server_setup(TLSOptions.server(mine[0], mine[1]))


## Call right after create_client(). Without a certificate the connection is only
## good for asking for it.
static func encrypt_guest(peer: ENetMultiplayerPeer, certificate: String) -> Error:
	if certificate == "":
		return peer.host.dtls_client_setup(TLS_NAME, TLSOptions.client_unsafe())
	return peer.host.dtls_client_setup(TLS_NAME, TLSOptions.client(read_certificate(certificate), TLS_NAME))


## Null if this is not a certificate.
static func read_certificate(text) -> X509Certificate:
	if not (text is String) or text.length() > MAX_CERTIFICATE or not text.begins_with("-----BEGIN CERTIFICATE-----"):
		return null
	var c := X509Certificate.new()
	return c if c.load_from_string(text) == OK else null


static func fingerprint(certificate: String) -> PackedByteArray:
	return certificate.sha256_buffer()


## Answers PCs that ask "is anybody there?" with the port to connect to. `more` is only
## for PCs with this version: [is an island shared here, is a code for linking on the screen, a number
## that changes with the picture of the island]. Returns the other messages for this version: [message, address, port].
static func answer_searches(socket: PacketPeerUDP, device_id: String, port: int, players: int, more := []) -> Array:
	var others := []
	for i in 20:  # never let a flood of questions slow the game down
		if socket.get_available_packet_count() == 0:
			break
		var bytes := socket.get_packet()
		var address := socket.get_packet_ip()
		if bytes.size() > 160 or not is_home_address(address):
			continue
		var m := decode(bytes)
		if m.size() < 3 or m[0] != FIND_MAGIC or not (m[1] is String) or not (m[2] is int):
			continue
		if m[1] != "ask":
			if m[2] == VERSION or m[1] == "update?":  # this one is about versions, see Updates
				others.append([m, address, socket.get_packet_port()])
			continue
		var answer := [FIND_MAGIC, "here", VERSION, device_id, port, players]
		if m[2] == VERSION:
			answer += more
		elif not more.is_empty() and not more[0]:
			continue  # an older version would take it for an open island
		socket.set_dest_address(address, socket.get_packet_port())
		socket.put_packet(encode(answer))
	return others


## ENet drops part of the "may get lost" messages when the delay wobbles, as it
## does on Wi-Fi. Ours are tiny, so always send them.
static func never_hold_back(link: ENetPacketPeer) -> void:
	link.throttle_configure(5000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)


# ---------- saying goodbye ----------

## Says "bye" and closes. When an encrypted connection ends, whatever is still on
## its way is lost with it. So the bye is repeated, because Wi-Fi may lose one, and
## `patience` is how long to wait until the others have hung up by themselves.
static func say_bye(peer: ENetMultiplayerPeer, ids: Array, patience := 0) -> void:
	var links: Array[ENetPacketPeer] = []
	for id in ids:
		var link := peer.get_peer(id)
		if link and link.get_state() == ENetPacketPeer.STATE_CONNECTED:
			links.append(link)
	var here := func(l: ENetPacketPeer): return l.is_active() and l.get_state() == ENetPacketPeer.STATE_CONNECTED
	var end := Time.get_ticks_msec() + patience
	var said := 0
	while said < 3 or (Time.get_ticks_msec() < end and links.any(here)):
		for link in links.filter(here):
			link.send(0, encode(["bye"]), ENetPacketPeer.FLAG_UNSEQUENCED)
		said += 1
		if peer.host:
			peer.host.flush()  # each copy travels on its own, or all would be lost at once
		OS.delay_msec(5)
		if patience > 0:
			peer.poll()
	for link in links.filter(here):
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
