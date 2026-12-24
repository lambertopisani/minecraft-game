class_name NetGuest
extends Node
## Visits another PC's island: logs in, receives the island, sends requests and
## applies the changes the host announces. If the Wi-Fi drops, it keeps trying
## for a minute and carries on where it was.

## The island has arrived in `world`. Call finish_loading() once it is drawn.
signal entered(position: Vector3, yaw: float)
## Back after a lost connection; `chunks` lists what changed meanwhile.
signal rejoined(chunks: Array[Vector2i])
signal connection_lost
## The visit is over or never started. Reasons: "closed" (the host stopped),
## "lost", "unreachable", "full", "version", "not_paired", "wrong_code", "no_code", "not_shared",
## or "done" when only the lists of players were compared.
signal ended(reason: String)
signal roster_changed
## Who is on the island there, their colours and its picture (null if there is none), when only
## comparing lists. No names: no island is shared there.
signal card_received(names: Array, colors: PackedInt32Array, picture: Image)
## The other PC knew linked PCs that this one did not, or knew that one was removed.
signal family_changed
## What the other PC says to the order.
signal order_answered(answer: String)
## The other PC knew players that this one did not.
signal players_changed
signal emote_received(slot: int, emote: int)
## The time of day and the animals, a few times a second.
signal nature_received(time: float, animals: PackedFloat32Array, weather: int)
signal petted(animal: int)
## Five numbers per robot: seat, x, y, z, yaw.
signal robots_received(state: PackedFloat32Array)
## The race cars of this island, see RaceCars.state().
signal cars_received(state: PackedFloat32Array)
## A race starts with these seats on the grid, or is over (Race.NONE).
signal race_received(kind: int, grid: PackedInt32Array)
## Who finished, see Race.places().
signal places_received(places: PackedFloat32Array)
## Everybody does this challenge now. id "" means it was stopped.
signal challenge_received(id: String, anchor: Vector3i)
signal challenge_done(id: String)
## A grown-up lets play end in this many seconds (-1: no longer), or paused the island.
signal stop_received(seconds: int, frozen: bool)

enum { IDLE, CONNECTING, PLAYING, WAITING }

const POSE_SECONDS := 1.0 / 15.0
const ALIVE_SECONDS := 1.0
const CONNECT_MS := 5000
const WELCOME_MS := 20000  # once connected, the island itself may take a while
const SILENT_MS := 4000
const RETRY_MS := 3000
const GIVE_UP_MS := 60000

var store: PairingStore
var world: VoxelWorld
var host_id := ""
var my_slot := 0
var state := IDLE
## Seat number -> [position, yaw, pitch, flying], newest known.
var poses := {}
var roster := {}
## The family's players, shared with every paired PC.
var profiles: ProfileService
## True to only compare the lists of players and leave again. With a code, this
## pairs the two PCs without visiting.
var list_only := false
## With list_only: [action, PIN] to pause, end or resume play there, instead of comparing lists.
var order := []
## Seat number -> name.
var names := {}
## Seat number -> colour, see NetProtocol.COLORS.
var colors := {}
## This player's colour. Set it before the name.
var my_color := 0
## This player's name. Only sent once the host has proved that it is a paired PC.
var my_name := "":
	set(value):
		my_name = value
		if state == PLAYING:
			_send(["name", my_name, my_color])
## Returns this player's pose: [position, yaw, pitch, flying].
var my_pose: Callable
var give_up_ms := GIVE_UP_MS

var _peer: ENetMultiplayerPeer
var _address := ""
var _port := 0
var _code := ""
var _certificate := ""  # of the host; "" until we know it
var _public_key := ""  # the same
var _key := PackedByteArray()
var _nonces := PackedByteArray()
var _loading := false
var _held: Array[PackedInt32Array] = []  # changes that arrived while drawing the island
var _since := 0
var _connected := false
var _list_open := false  # comparing lists, and the host has proved itself
var _list_sent := false
var _heard := 0
var _lost_at := 0
var _pose_timer := 0.0
var _alive_timer := 0.0


## Starts joining. `code` is only needed the first time these two PCs meet.
func join(p_store: PairingStore, p_host_id: String, address: String, port: int, code := "") -> void:
	store = p_store
	host_id = p_host_id
	_address = address
	_port = port
	_code = code
	_certificate = store.certificate_of(host_id)
	_connect()


func send_players() -> void:
	if profiles and state == PLAYING:
		_send(["players", profiles.to_message()])


func leave() -> void:
	if _peer and state == PLAYING:
		NetProtocol.say_bye(_peer, [1])
		_peer = null
	_hang_up()
	state = IDLE


func _exit_tree() -> void:
	leave()


func _process(delta: float) -> void:
	poll(delta)


func ping_ms() -> int:
	if _peer == null or state != PLAYING or _peer.get_peer(1) == null:
		return 0
	return int(_peer.get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func poll(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if state == WAITING:
		if now - _lost_at > give_up_ms:
			_finish("lost")
		elif now - _since > RETRY_MS:
			_connect()
		return
	if _peer == null:
		return
	_peer.poll()
	while _peer and _peer.get_available_packet_count() > 0:
		_heard = now
		_on_packet(_peer.get_packet())
	if _peer == null:
		return
	if state == CONNECTING:
		if now - _since > (WELCOME_MS if _connected else CONNECT_MS) \
				or _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
			_on_trouble()
		return
	if now - _heard > SILENT_MS or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		_on_trouble()
		return
	_alive_timer -= delta
	if _alive_timer <= 0.0:
		_alive_timer = ALIVE_SECONDS
		_send(["alive"])
	_pose_timer -= delta
	if _pose_timer <= 0.0 and my_pose.is_valid() and not _loading:
		_pose_timer = POSE_SECONDS
		var p: Array = my_pose.call()
		_send(["pose", p[0], float(p[1]), float(p[2]), p[3]], false)


func request_place(pos: Vector3i, block: int) -> void:
	_send(["place", pos, block])


func request_remove(pos: Vector3i) -> void:
	_send(["remove", pos])


func request_paint(pos: Vector3i, block: int) -> void:
	_send(["paint", pos, block])


## Puts up a white wall to paint on, or takes it away.
func request_canvas(corner: Vector3i, size: Vector2i, up: bool) -> void:
	_send(["canvas", corner, size, up])


func request_undo() -> void:
	_send(["undo"])


func request_pet(animal: int) -> void:
	_send(["pet", animal])


## Where this player's robot is, a few times a second.
func send_robot(at: Vector3, yaw: float) -> void:
	_send(["robot", at, yaw])


func hide_robot() -> void:
	_send(["robot"])


## Get into this race car, or out (-1).
func request_ride(car: int) -> void:
	_send(["ride", car])


## Where this player's car is, many times a second.
func send_car(at: Vector3, yaw: float, steer: float, laps: int) -> void:
	_send(["car", at, yaw, steer, laps], false)


func request_race(kind: int) -> void:
	_send(["race", kind])


func send_finish(seconds: float) -> void:
	_send(["finish", seconds])


func request_challenge(id: String, anchor: Vector3i) -> void:
	_send(["challenge", id, anchor])


func request_emote(emote: int) -> void:
	_send(["emote", emote])


## Call when the island is on screen: applies what happened in the meantime.
func finish_loading() -> void:
	_loading = false
	for list in _held:
		_apply_blocks(list)
	_held.clear()


# ---------- connecting ----------

func _connect() -> void:
	_hang_up()
	state = CONNECTING
	_since = Time.get_ticks_msec()
	_connected = false
	_peer = ENetMultiplayerPeer.new()
	_peer.set_bind_ip("0.0.0.0")
	if _peer.create_client(_address, _port) != OK or NetProtocol.encrypt_guest(_peer, _certificate) != OK:
		_on_trouble()


func _hang_up() -> void:
	if _peer:
		_peer.close()
	_peer = null


## The connection failed. During a visit, wait and retry; otherwise give up.
func _on_trouble() -> void:
	_hang_up()
	if _list_sent:
		_finish("done")
		return
	if world == null:
		_finish("unreachable")
		return
	if state == PLAYING:
		_lost_at = Time.get_ticks_msec()
		connection_lost.emit()
	state = WAITING
	_since = Time.get_ticks_msec()


func _finish(reason: String) -> void:
	_hang_up()
	state = IDLE
	ended.emit(reason)


func _send(message: Array, reliable := true) -> void:
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_peer.set_target_peer(1)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable \
		else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	_peer.put_packet(NetProtocol.encode(message))


# ---------- messages from the host ----------

func _on_packet(bytes: PackedByteArray) -> void:
	var m := NetProtocol.decode(bytes)
	if m.is_empty():
		return
	match m[0]:
		"hello":
			if state == CONNECTING and m.size() >= 2:
				_on_hello(m)
		"refused":
			if _certificate != "":  # before that, anybody could say so
				_finish(str(m[1]) if m.size() == 2 else "unreachable")
		"welcome":
			if state == CONNECTING and m.size() == 9:
				_on_welcome(m)
		"list":
			if state == CONNECTING and list_only and m.size() == 5:
				_on_list(m)
		"ordered":
			if _list_open and not order.is_empty() and not _list_sent and m.size() == 2 and m[1] is String:
				order_answered.emit(m[1])
				_send(["done"])
				_list_sent = true
		"family":
			if state == PLAYING and m.size() == 2:
				_merge_family(m[1])
		"players":
			if state == PLAYING and m.size() == 2:
				_merge_players(m[1])
				if profiles and not profiles.missing_photos().is_empty():
					_send(["need", profiles.missing_photos()])
		"photo":
			if (state == PLAYING or _list_open) and m.size() == 2 and profiles and profiles.receive_photo(m[1]):
				players_changed.emit()
		"need":
			if (state == PLAYING or _list_open) and m.size() == 2 and m[1] is Array:
				_on_need(m[1])
		"blocks":
			if state == PLAYING and m.size() == 2 and m[1] is PackedInt32Array:
				if _loading:
					_held.append(m[1])
				else:
					_apply_blocks(m[1])
		"state":
			if m.size() == 2 and m[1] is PackedFloat32Array:
				_on_state(m[1])
		"nature":
			if state == PLAYING and m.size() == 4 and m[1] is float and is_finite(m[1]) and m[2] is PackedFloat32Array \
					and m[3] is int and Weather.is_kind(m[3]):
				nature_received.emit(fposmod(m[1], 1.0), m[2], m[3])
		"petted":
			if m.size() == 2 and m[1] is int:
				petted.emit(m[1])
		"robots":
			if state == PLAYING and m.size() == 2 and m[1] is PackedFloat32Array:
				robots_received.emit(m[1])
		"cars":
			if state == PLAYING and m.size() == 2 and m[1] is PackedFloat32Array:
				cars_received.emit(m[1])
		"race":
			if state == PLAYING and m.size() == 3 and m[1] is int and m[1] in [Race.NONE, Race.FOR_FUN, Race.WITH_WINNER] \
					and m[2] is PackedInt32Array:
				race_received.emit(m[1], m[2])
		"places":
			if state == PLAYING and m.size() == 2 and m[1] is PackedFloat32Array and m[1].size() <= NetProtocol.MAX_PLAYERS * 2:
				places_received.emit(m[1])
		"challenge":
			if state == PLAYING and m.size() == 3 and m[1] is String and m[2] is Vector3i:
				challenge_received.emit(m[1], m[2])
		"challenge_done":
			if state == PLAYING and m.size() == 2 and m[1] is String:
				challenge_done.emit(m[1])
		"roster":
			if m.size() == 4 and m[1] is Dictionary and m[2] is Dictionary and m[3] is Dictionary:
				roster = {}
				names = {}
				colors = {}
				for slot in m[1]:
					if slot is int and slot >= 0 and slot < NetProtocol.MAX_PLAYERS:
						roster[slot] = m[1][slot] == true
						names[slot] = ProfileService.clean_name(str(m[2].get(slot, "")))
						colors[slot] = posmod(m[3][slot], NetProtocol.COLORS.size()) if m[3].get(slot) is int else slot
				for slot in poses.keys():
					if not roster.has(slot):
						poses.erase(slot)
				roster_changed.emit()
		"stop":
			if state == PLAYING and m.size() == 3 and m[1] is int and m[2] is bool:
				stop_received.emit(m[1], m[2])
		"emote":
			if m.size() == 3 and m[1] is int and m[2] is int and m[2] >= 0 and m[2] < NetProtocol.EMOTES.size():
				emote_received.emit(m[1], m[2])
		"bye":
			if state == PLAYING:
				_finish("closed")


func _on_hello(m: Array) -> void:
	_connected = true
	if not (m[1] is int) or m[1] != NetProtocol.VERSION:
		_finish("version")
		return
	if m.size() != 7 or not (m[2] is String) or not (m[3] is PackedByteArray) or not (m[5] is String):
		_finish("unreachable")
		return
	if m[2] != host_id:
		_finish("not_paired")  # another PC now has this address
		return
	if _certificate == "":
		# The first time with this PC, or the first time since the game encrypts.
		# Connect again, now only to the owner of this certificate. The login
		# below then proves that it belongs to the PC we were linked with.
		if NetProtocol.read_certificate(m[4]) == null:
			_finish("unreachable")
			return
		_certificate = m[4]
		_connect()
		return
	NetProtocol.never_hold_back(_peer.get_peer(1))
	var nonce := Crypto.new().generate_random_bytes(NetProtocol.NONCE_BYTES)
	_nonces = m[3] + nonce + NetProtocol.fingerprint(_certificate)
	store.identity()
	_public_key = m[5]
	_merge_family(m[6])  # perhaps a PC that we know introduces this one
	var how := "code"
	_key = PackedByteArray()
	if _code != "":
		_key = NetProtocol.key_from_code(_code, _nonces)
	elif store.family.has(host_id):
		how = "family"
		if store.family.members[host_id]["certificate"] != _certificate:
			_finish("not_paired")
			return
	else:
		how = "token"
		var tokens := store.old_tokens(host_id)
		if tokens.is_empty() or tokens[0].is_empty():
			_finish("not_paired")
			return
		_key = tokens[0]
	var says := NetProtocol.guest_text(store.device_id, store.family.public_key, store.tls_certificate)
	_send(["login", NetProtocol.VERSION, store.device_id, how, nonce,
		NetProtocol.hmac(_key, says, _nonces) if not _key.is_empty() else PackedByteArray(), list_only,
		store.family.public_key, store.tls_certificate, store.family.prove(says, _nonces), store.family.to_message()])


func _on_list(m: Array) -> void:
	if not _host_proved(m[1]):
		_finish("not_paired")
		return
	_on_linked(m[3])
	_read_card(m[4])
	_list_open = true
	if not order.is_empty():
		_send(["order", order[0], order[1]])
		return
	_merge_players(m[2])
	_send(["need", profiles.missing_photos()])
	_send(["players", profiles.to_message()])


## A linked PC proves itself with its certificate: nobody else can open this connection.
func _host_proved(proof) -> bool:
	return _key.is_empty() or (proof is PackedByteArray and NetProtocol.same(NetProtocol.hmac(_key, "host", _nonces), proof))


## Both PCs know who the other one is. After the code, or an old token, they stay linked as a family.
func _on_linked(list) -> void:
	if not _key.is_empty():
		store.link(host_id, _public_key, _certificate)
		_code = ""
		family_changed.emit()
	store.remember_address(host_id, _address, _port)
	_merge_family(list)


func _merge_family(list) -> void:
	if store.merge_family(list):
		family_changed.emit()


func _read_card(card) -> void:
	if not (card is Array) or card.size() != 3 or not (card[0] is Array) or not (card[1] is PackedInt32Array) or not (card[2] is PackedByteArray) \
			or card[0].is_empty() or card[0].size() > NetProtocol.MAX_PLAYERS or card[1].size() != card[0].size():
		card_received.emit([], PackedInt32Array(), null)
		return
	var picture: Image = null
	if not card[2].is_empty() and card[2].size() <= NetProtocol.CARD_BYTES * 2:
		var pixels: PackedByteArray = card[2].decompress(NetProtocol.CARD_BYTES, FileAccess.COMPRESSION_ZSTD)
		if pixels.size() == NetProtocol.CARD_BYTES:
			picture = Image.create_from_data(NetProtocol.CARD_SIZE.x, NetProtocol.CARD_SIZE.y, false, Image.FORMAT_RGB8, pixels)
	var worn := PackedInt32Array()
	for color in card[1]:
		worn.append(posmod(color, NetProtocol.COLORS.size()))
	card_received.emit(card[0].map(func(n): return ProfileService.clean_name(str(n))), worn, picture)


## Sends the photos the host does not have yet. When only comparing lists, this
## is the last thing it asks; the photos we asked for have arrived before it.
func _on_need(photos: Array) -> void:
	if profiles:
		for photo in photos.slice(0, ProfileService.MAX_PLAYERS):
			var pixels := profiles.photo_pixels(photo)
			if not pixels.is_empty():
				_send(["photo", pixels])
	if _list_open:
		_send(["done"])
		_list_sent = true  # the host hangs up once it has everything


func _merge_players(list) -> void:
	if profiles and list is Array and profiles.merge(list):
		players_changed.emit()


func _on_welcome(m: Array) -> void:
	# The host proves itself too, so another device cannot pretend to be it.
	if not _host_proved(m[1]):
		_finish("not_paired")
		return
	if not (m[2] is int and m[3] is int and m[4] is int and m[5] is Vector3 and m[6] is float and m[7] is PackedByteArray) \
			or m[3] < 1 or m[4] < 1 or m[3] > 64 or m[4] > 64:
		_finish("unreachable")
		return
	var chunks := NetProtocol.unpack_world(m[7], m[3] * m[4])
	if chunks.is_empty():
		_finish("unreachable")
		return
	_on_linked(m[8])
	my_slot = m[2]
	state = PLAYING
	_heard = Time.get_ticks_msec()
	_send(["name", my_name, my_color])
	send_players()
	if world == null:
		world = VoxelWorld.new(m[3], m[4])
		for i in chunks.size():
			world.chunks[i].data = chunks[i]
		_loading = true
		entered.emit(m[5], m[6])
		return
	var changed: Array[Vector2i] = []
	for i in chunks.size():
		if world.chunks[i].data != chunks[i]:
			world.chunks[i].data = chunks[i]
			changed.append(Vector2i(i % world.chunks_x, i / world.chunks_x))
	_held.clear()  # the fresh island already includes these
	rejoined.emit(changed)


func _apply_blocks(list: PackedInt32Array) -> void:
	for i in range(0, list.size() - 1, 2):
		world.set_block(NetProtocol.unpack_pos(list[i]), clampi(list[i + 1], 0, Blocks.COUNT - 1))


func _on_state(s: PackedFloat32Array) -> void:
	for i in range(0, s.size() - 6, 7):
		poses[int(s[i])] = [Vector3(s[i + 1], s[i + 2], s[i + 3]), s[i + 4], s[i + 5], s[i + 6] > 0.5]
