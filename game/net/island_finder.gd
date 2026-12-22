class_name IslandFinder
extends Node
## Looks for open islands on the home network: once a second it asks "is
## anybody hosting?", and hosting PCs answer (see NetHost). Because this PC asks
## first, Windows lets the answer in without a firewall rule here; only the
## hosting PC needs one.

signal changed

const ASK_SECONDS := 1.0
const FORGET_MS := 5000

var store: PairingStore
var find_port := NetProtocol.FIND_PORT
## device id -> {"id", "address", "port", "players", "version", "seen"}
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


func _process(delta: float) -> void:
	poll(delta)


func _exit_tree() -> void:
	stop()


func poll(delta: float) -> void:
	if _udp == null:
		return
	_ask -= delta
	if _ask <= 0.0:
		_ask = ASK_SECONDS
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
func _ask_everyone() -> void:
	var targets := {"255.255.255.255": true}
	for a in NetProtocol.my_addresses():
		targets[a.get_basename() + ".255"] = true
	for a in store.known_addresses():
		if NetProtocol.is_home_address(a):
			targets[a] = true
	var question := NetProtocol.encode([NetProtocol.FIND_MAGIC, "ask", NetProtocol.VERSION])
	for t in targets:
		_udp.set_dest_address(t, find_port)
		_udp.put_packet(question)


func _on_answer(bytes: PackedByteArray, address: String) -> bool:
	if bytes.size() > 256 or not NetProtocol.is_home_address(address):
		return false
	var m := NetProtocol.decode(bytes)
	if m.size() != 6 or m[0] != NetProtocol.FIND_MAGIC or not (m[1] is String) or not (m[2] is int) \
			or not (m[3] is String) or not (m[4] is int) or not (m[5] is int):
		return false
	if m[1] != "here" or m[3] == store.device_id or m[3].length() != 32:
		return false
	var before: Dictionary = found.get(m[3], {})
	found[m[3]] = {"id": m[3], "address": address.trim_prefix("::ffff:"), "port": m[4],
		"players": m[5], "version": m[2], "seen": Time.get_ticks_msec()}
	return before.is_empty() or before["players"] != m[5] or before["address"] != found[m[3]]["address"]
