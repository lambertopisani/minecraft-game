class_name IslandFinder
extends Node
## Looks for the other PCs on the home network: it asks "is anybody there?", and
## PCs with the game open answer (see NetHost). Because this PC asks first, Windows
## lets the answer in without a firewall rule here. The PC that answers needs one.
##
## So a PC with a strict firewall sees the others while they do not see it. To notice
## that, it can ask them to knock: to send something to it that it did not wait for.

signal changed

const ASK_SECONDS := 1.0
const FORGET_MS := 10000

var store: PairingStore
var find_port := NetProtocol.FIND_PORT
var ask_seconds := ASK_SECONDS
## Also ask the others to knock at this port of this PC.
var want_knocks := false
## device id -> {"id", "address", "port", "players", "version", "seen",
## "sharing": an island is open there, "linking": it shows a code, "rev": changes with the island's picture}
var found := {}
var _udp: PacketPeerUDP
var _ask := 0.0


func setup(p_store: PairingStore, p_find_port := NetProtocol.FIND_PORT) -> void:
	store = p_store
	find_port = p_find_port


func start() -> void:
	if _udp:
		return
	_udp = PacketPeerUDP.new()
	if _udp.bind(0, "0.0.0.0") != OK:
		_udp = null
		return
	_udp.set_broadcast_enabled(true)
	_ask = 0.0


func stop() -> void:
	if _udp:
		_udp.close()
	_udp = null
	found.clear()


## Ask again now, not after the next pause.
func hurry() -> void:
	_ask = 0.0


func _process(delta: float) -> void:
	poll(delta)


func _exit_tree() -> void:
	stop()


func poll(delta: float) -> void:
	if _udp == null:
		return
	_ask -= delta
	if _ask <= 0.0:
		_ask = ask_seconds
		_ask_everyone()
	var news := false
	while _udp and _udp.get_available_packet_count() > 0:
		var bytes := _udp.get_packet()
		news = _on_answer(bytes, _udp.get_packet_ip()) or news
	var now := Time.get_ticks_msec()
	for id in found.keys():
		if now - found[id]["seen"] > FORGET_MS:
			found.erase(id)
			news = true
	if news:
		changed.emit()


## The whole-network address, plus the same for each network card. (Windows
## sends the first one through a single card, which may be the wrong one.)
static func everyone(store: PairingStore) -> Array:
	var targets := {"255.255.255.255": true}
	for a in NetProtocol.my_addresses():
		targets[a.get_basename() + ".255"] = true
	for a in store.known_addresses():
		if NetProtocol.is_home_address(a):
			targets[a] = true
	return targets.keys()


func _ask_everyone() -> void:
	var questions := [NetProtocol.encode([NetProtocol.FIND_MAGIC, "ask", NetProtocol.VERSION])]
	if want_knocks:
		questions.append(NetProtocol.encode([NetProtocol.FIND_MAGIC, "knock?", NetProtocol.VERSION, find_port]))
	for t in everyone(store):
		_udp.set_dest_address(t, find_port)
		for question in questions:
			_udp.put_packet(question)


func _on_answer(bytes: PackedByteArray, address: String) -> bool:
	if bytes.size() > 256 or not NetProtocol.is_home_address(address):
		return false
	var m := NetProtocol.decode(bytes)
	if not m.size() in [6, 9] or m[0] != NetProtocol.FIND_MAGIC or not (m[1] is String) or not (m[2] is int) \
			or not (m[3] is String) or not (m[4] is int) or not (m[5] is int):
		return false
	if m[1] != "here" or m[3] == store.device_id or m[3].length() != 32 or not m[3].is_valid_hex_number():
		return false
	if m.size() == 9 and not (m[6] is bool and m[7] is bool and m[8] is int):
		return false
	var before: Dictionary = found.get(m[3], {})
	var now := {"id": m[3], "address": address.trim_prefix("::ffff:"), "port": m[4],
		"players": m[5], "version": m[2], "seen": Time.get_ticks_msec(),
		"sharing": m[6] if m.size() == 9 else true, "linking": m[7] if m.size() == 9 else false, "rev": m[8] if m.size() == 9 else 0}
	found[m[3]] = now
	return ["players", "address", "sharing", "linking", "rev"].any(func(key): return before.get(key) != now[key])
