class_name NetProtocol
extends RefCounted
## Shared constants and small helpers for home-network play.
##
## Ports: the game uses one UDP port for play and one for the "I'm hosting"
## beacon. Both are only ever used on the home network; nothing here talks to
## the internet, and the game never asks the router to open ports.

const GAME_ID := "BlockIsland"
const PROTOCOL_VERSION := 1
const GAME_PORT := 24680
const BEACON_PORT := 24681
## 5 players in total: the host plus 4 guests.
const MAX_GUESTS := 4
const BEACON_INTERVAL := 2.0
## Commands a guest may send per second before extra ones are ignored.
const MAX_COMMANDS_PER_SECOND := 20

## One colour per player slot (host first), so kids can tell each other apart
## without reading names.
const PLAYER_COLORS: Array[Color] = [
	Color("ffd93d"), Color("4c8dff"), Color("ff8fc8"), Color("4cd08a"), Color("ff9a3c"),
]


## True for addresses that can only exist inside a home network (or this PC).
## Connections from anywhere else are refused, even if a router were
## misconfigured to forward the port.
static func is_private_address(ip: String) -> bool:
	if ip.begins_with("::ffff:"):
		ip = ip.trim_prefix("::ffff:")  # IPv4 written in IPv6 form
	if ip == "::1":
		return true
	var parts := ip.split(".")
	if parts.size() != 4:
		return ip.begins_with("fe80:") or ip.begins_with("fd")  # IPv6 link-local / private
	for p in parts:
		if not p.is_valid_int():
			return false
	var a := int(parts[0])
	var b := int(parts[1])
	return a == 10 or a == 127 \
		or (a == 172 and b >= 16 and b <= 31) \
		or (a == 192 and b == 168) \
		or (a == 169 and b == 254)


static func hmac(key: PackedByteArray, message: PackedByteArray) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key, message)


static func random_bytes(count: int) -> PackedByteArray:
	return Crypto.new().generate_random_bytes(count)


## Compares two byte arrays in constant time, so timing reveals nothing.
static func same_bytes(a: PackedByteArray, b: PackedByteArray) -> bool:
	if a.size() != b.size():
		return false
	var diff := 0
	for i in a.size():
		diff |= a[i] ^ b[i]
	return diff == 0


static func encode(message: Dictionary) -> PackedByteArray:
	return JSON.stringify(message).to_utf8_buffer()


## Parses a message from the network. Returns {} for anything that is not a
## small JSON object, so malformed data is simply ignored.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() > 4096:
		return {}
	var parsed = JSON.parse_string(bytes.get_string_from_utf8())
	return parsed if parsed is Dictionary else {}
