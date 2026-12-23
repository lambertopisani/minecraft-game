class_name ParentLink
extends Node
## The parent's side of ParentHost: connects to a child's PC, keeps asking how
## things are there, and sends the parent's actions with the PIN of that PC.

signal connected
## How things are there now, see ParentDesk.state(). About once a second.
signal state_received(state: Dictionary)
signal islands_received(islands: Dictionary)
## The answer to act(): "ok" or the reason why not, see ParentDesk.perform().
signal done(action: String, result: String, data: Dictionary)
## Reasons: "unreachable", "lost", "version", "not_paired", "wrong_code", "no_code".
signal ended(reason: String)

const CONNECT_MS := 6000
const SILENT_MS := 20000
const LOOK_SECONDS := 1.0

var store: PairingStore
var host_id := ""
var is_connected_now := false

var _peer: ENetMultiplayerPeer
var _address := ""
var _port := 0
var _code := ""
var _certificate := ""
var _key := PackedByteArray()
var _nonces := PackedByteArray()
var _since := 0
var _look := 0.0
var _count := 0
var _asked := {}  # number of the request -> action


## `code` is only needed the first time.
func join(p_store: PairingStore, id: String, address: String, port: int, code := "") -> void:
	store = p_store
	host_id = id
	_address = address
	_port = port
	_code = code
	_certificate = store.certificate_of(id)
	_connect()


func leave() -> void:
	if _peer:
		_peer.close()
	_peer = null
	is_connected_now = false


func ask_islands() -> void:
	_send(["islands"])


func act(pin: String, action: String, args := {}) -> void:
	_count += 1
	_asked[_count] = action
	_send(["do", _count, pin, action, args])


## True until the answer to act() has come.
func busy() -> bool:
	return not _asked.is_empty()


func _exit_tree() -> void:
	leave()


func _process(delta: float) -> void:
	poll(delta)


func poll(delta: float) -> void:
	if _peer == null:
		return
	_peer.poll()
	while _peer and _peer.get_available_packet_count() > 0:
		if is_connected_now:
			_since = Time.get_ticks_msec()
		_on_packet(_peer.get_packet())
	if _peer == null:
		return
	if _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED \
			or Time.get_ticks_msec() - _since > (SILENT_MS if is_connected_now else CONNECT_MS):
		_finish("lost" if is_connected_now else "unreachable")
		return
	if is_connected_now:
		_look -= delta
		if _look <= 0.0:
			_look = LOOK_SECONDS
			_send(["look"])


func _connect() -> void:
	leave()
	_since = Time.get_ticks_msec()
	_peer = ENetMultiplayerPeer.new()
	_peer.set_bind_ip("0.0.0.0")
	if _peer.create_client(_address, _port) != OK or NetProtocol.encrypt_guest(_peer, _certificate) != OK:
		_finish.call_deferred("unreachable")


func _finish(reason: String) -> void:
	leave()
	_asked.clear()
	ended.emit(reason)


func _send(message: Array) -> void:
	if _peer and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_peer.set_target_peer(1)
		_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
		_peer.put_packet(NetProtocol.encode(message))


func _on_packet(bytes: PackedByteArray) -> void:
	var m := NetProtocol.decode(bytes)
	if m.is_empty():
		return
	match m[0]:
		"hello":
			if not is_connected_now and m.size() >= 2:
				_on_hello(m)
		"refused":
			if _certificate != "":
				_finish(str(m[1]) if m.size() == 2 else "unreachable")
		"welcome":
			if not is_connected_now and m.size() == 2 and m[1] is PackedByteArray and not _key.is_empty():
				_on_welcome(m[1])
		"now":
			if is_connected_now and m.size() == 2 and m[1] is Dictionary:
				state_received.emit(m[1])
		"islands":
			if is_connected_now and m.size() == 2 and m[1] is Dictionary:
				islands_received.emit(m[1])
		"did":
			if is_connected_now and m.size() == 4 and m[1] is int and _asked.has(m[1]) and m[2] is String and m[3] is Dictionary:
				var action: String = _asked[m[1]]
				_asked.erase(m[1])
				done.emit(action, m[2], m[3])


func _on_hello(m: Array) -> void:
	if not (m[1] is int) or m[1] != NetProtocol.VERSION:
		_finish("version")
		return
	if m.size() != 5 or not (m[2] is String) or not (m[3] is PackedByteArray):
		_finish("unreachable")
		return
	if m[2] != host_id:
		_finish("not_paired")  # another PC now has this address
		return
	if _certificate == "":  # connect again, only to the owner of this certificate (see NetGuest)
		if NetProtocol.read_certificate(m[4]) == null:
			_finish("unreachable")
			return
		_certificate = m[4]
		_connect()
		return
	var nonce := Crypto.new().generate_random_bytes(NetProtocol.NONCE_BYTES)
	_nonces = ParentHost.proof_numbers(m[3], nonce, _certificate)
	_key = NetProtocol.key_from_code(_code, _nonces) if _code != "" else store.managed_token(host_id)
	if _key.is_empty():
		_finish("not_paired")
		return
	_send(["login", NetProtocol.VERSION, store.device_id, "code" if _code != "" else "token", nonce,
		NetProtocol.hmac(_key, "guest", _nonces)])


func _on_welcome(proof: PackedByteArray) -> void:
	if not NetProtocol.same(NetProtocol.hmac(_key, "host", _nonces), proof):
		_finish("not_paired")
		return
	var token := NetProtocol.hmac(_key, "token", _nonces) if _code != "" else _key
	store.remember_managed(host_id, token, _address, _port, _certificate)
	_code = ""
	is_connected_now = true
	_since = Time.get_ticks_msec()
	_look = 0.0
	connected.emit()
