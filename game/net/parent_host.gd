class_name ParentHost
extends Node
## Lets a parent's PC manage this one: linked PCs, deleted islands, copies of
## islands, and pausing play.
##
## It has its own port, so it works while the island is closed or no island is
## open. It only listens when a parent's PC is linked, or while a grown-up shows
## the code for linking one. Everything is encrypted, and the parent's PC proves who
## it is the same way as a visitor (see NetProtocol). Being linked is only enough
## to look: `desk` asks for this PC's PIN with every action.
##
## Parent to this PC: login, look, islands, do
## This PC to parent: hello, refused, welcome, now, islands, did

## A parent's PC was linked with the code.
signal parent_linked

const LOGIN_MS := 8000
const SILENT_MS := 20000  # copying an island over slow Wi-Fi takes a while
const MAX_CONNECTIONS := 4
const MAX_MESSAGE := 4096
const MESSAGES_PER_SECOND := 10.0
## Mixed into every proof, so a code or token for visiting is no use here.
const PURPOSE := "manage"

var store: PairingStore
## What this PC tells and does, see ParentDesk.
var desk: Object
var code := ""

var _peer: ENetMultiplayerPeer
var _find: PacketPeerUDP
var _connections := {}  # network id -> {"since", "heard", "nonce", "device", "refused", "budget"}
var _code_until := 0
var _code_misses := 0
var _port := 0
var _find_port := 0
var _retry_at := 0


func setup(p_store: PairingStore, p_desk: Object, port := NetProtocol.PARENT_PORT, find_port := NetProtocol.PARENT_FIND_PORT) -> void:
	store = p_store
	desk = p_desk
	_port = port
	_find_port = find_port


## Starts two minutes in which a parent's PC can be linked. Returns the code, or
## "" if this PC cannot listen.
func open_code() -> String:
	if not _listen():
		return ""
	code = NetProtocol.new_code()
	_code_until = Time.get_ticks_msec() + NetHost.CODE_MS
	_code_misses = 0
	return code


func close_code() -> void:
	code = ""


func code_seconds_left() -> int:
	return maxi(0, (_code_until - Time.get_ticks_msec()) / 1000) if code != "" else 0


func is_listening() -> bool:
	return _peer != null


func stop() -> void:
	if _peer:
		_peer.close()
	_peer = null
	if _find:
		_find.close()
	_find = null
	_connections.clear()
	code = ""


## Hangs up on a PC that is no longer linked.
func turn_away(device: String) -> void:
	for id in _connections.keys():
		if _connections[id]["device"] == device:
			_refuse(id, "not_paired")


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	poll(delta)


func _listen() -> bool:
	if _peer:
		return true
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("0.0.0.0")
	if peer.create_server(_port, MAX_CONNECTIONS) != OK or NetProtocol.encrypt_host(peer, store) != OK:
		push_warning("Port %d is busy, so a parent's PC cannot manage this one." % _port)
		return false
	_peer = peer
	_peer.peer_connected.connect(_on_connected)
	_peer.peer_disconnected.connect(func(id): _connections.erase(id))
	_find = PacketPeerUDP.new()
	if _find.bind(_find_port, "0.0.0.0") != OK:
		_find = null
	return true


func poll(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if code != "" and now > _code_until:
		code = ""
	if store.parents.is_empty() and code == "" and _connections.is_empty():
		if _peer:
			stop()
		return
	if _peer == null:
		if now < _retry_at:
			return
		if not _listen():
			_retry_at = now + 10000
			return
	_peer.poll()
	while _peer and _peer.get_available_packet_count() > 0:
		var id := _peer.get_packet_peer()
		_on_packet(id, _peer.get_packet())
	if _find:
		NetProtocol.answer_searches(_find, store.device_id, _port, 0)
	for id in _connections.keys():
		var c: Dictionary = _connections[id]
		c["budget"] = minf(c["budget"] + delta * MESSAGES_PER_SECOND, MESSAGES_PER_SECOND)
		if now - c["heard"] > SILENT_MS or (c["device"] == "" and now - c["since"] > LOGIN_MS):
			_drop(id)


func _on_connected(id: int) -> void:
	var link := _peer.get_peer(id)
	if link == null or not NetProtocol.is_home_address(link.get_remote_address()):
		_peer.disconnect_peer(id, true)
		return
	var nonce := Crypto.new().generate_random_bytes(NetProtocol.NONCE_BYTES)
	var now := Time.get_ticks_msec()
	_connections[id] = {"since": now, "heard": now, "nonce": nonce, "device": "", "refused": false, "budget": MESSAGES_PER_SECOND}
	_send(id, ["hello", NetProtocol.VERSION, store.device_id, nonce, store.tls_certificate])


func _drop(id: int) -> void:
	_connections.erase(id)
	if _peer.get_peer(id):
		_peer.disconnect_peer(id, true)


func _refuse(id: int, reason: String) -> void:
	_connections[id]["refused"] = true
	_connections[id]["device"] = ""
	_connections[id]["since"] = Time.get_ticks_msec()
	_send(id, ["refused", reason])
	_peer.get_peer(id).peer_disconnect_later()


func _send(id: int, message: Array) -> void:
	_peer.set_target_peer(id)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	_peer.put_packet(NetProtocol.encode(message))


func _on_packet(id: int, bytes: PackedByteArray) -> void:
	if not _connections.has(id) or _connections[id]["refused"]:
		return
	var c: Dictionary = _connections[id]
	var m: Array = NetProtocol.decode(bytes) if bytes.size() <= MAX_MESSAGE else []
	if m.is_empty() or c["budget"] < 1.0:
		_drop(id)
		return
	c["budget"] -= 1.0
	c["heard"] = Time.get_ticks_msec()
	if c["device"] == "":
		if m[0] == "login":
			_login(id, m)
		else:
			_drop(id)
		return
	match m[0]:
		"look":
			_send(id, ["now", desk.state()])
		"islands":
			_send(id, ["islands", desk.islands()])
		"do":
			if m.size() == 5 and m[1] is int and m[2] is String and m[3] is String and m[4] is Dictionary:
				var answer: Array = desk.perform(m[2], m[3], m[4])
				if _connections.has(id) and not _connections[id]["refused"]:  # it may have removed itself
					_send(id, ["did", m[1], answer[0], answer[1]])


func _login(id: int, m: Array) -> void:
	if m.size() != 6 or not (m[1] is int) or not (m[2] is String) or not (m[3] is String) \
			or not (m[4] is PackedByteArray) or not (m[5] is PackedByteArray):
		_drop(id)
		return
	if m[1] != NetProtocol.VERSION:
		_refuse(id, "version")
		return
	var device: String = m[2]
	if device.length() != 32 or not device.is_valid_hex_number() or m[4].size() != NetProtocol.NONCE_BYTES:
		_drop(id)
		return
	var nonces := proof_numbers(_connections[id]["nonce"], m[4], store.tls_certificate)
	var by_code: bool = m[3] == "code"
	if by_code and code == "":
		_refuse(id, "no_code")
		return
	var key := NetProtocol.key_from_code(code, nonces) if by_code else store.parent_token(device)
	if key.is_empty() or not NetProtocol.same(NetProtocol.hmac(key, "guest", nonces), m[5]):
		if by_code:
			_code_misses += 1
			if _code_misses >= NetHost.CODE_TRIES:
				code = ""
		_refuse(id, "wrong_code" if by_code else "not_paired")
		return
	if by_code:
		store.allow_parent(device, NetProtocol.hmac(key, "token", nonces))
		code = ""  # one code links one PC
	_connections[id]["device"] = device
	_send(id, ["welcome", NetProtocol.hmac(key, "host", nonces)])
	if by_code:
		parent_linked.emit()


static func proof_numbers(host: PackedByteArray, parent: PackedByteArray, certificate: String) -> PackedByteArray:
	return host + parent + NetProtocol.fingerprint(certificate) + PURPOSE.to_utf8_buffer()
