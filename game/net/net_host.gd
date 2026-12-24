class_name NetHost
extends Node
## Opens this PC's island to up to four linked PCs.
##
## Without an island (world is null) it only answers: other PCs can compare their
## lists of players and PCs with this one, and a new PC can be linked with the code.
##
## The host owns the only real copy of the island. Guests send requests; the
## host checks each one with the same rules as its own player (WorldCommands)
## and tells everybody what changed. If two PCs ever disagree, the host wins.

signal roster_changed
signal emote_received(slot: int, emote: int)
## A visitor is near this animal and wants to pet it.
signal pet_wanted(slot: int, animal: int)
## A visitor wants to start a challenge for everybody, or to stop it (id "").
signal challenge_wanted(id: String, anchor: Vector3i)
## A visitor in a car wants a race of this kind, or reached the finish of one.
signal race_wanted(kind: int)
signal race_finished(slot: int, seconds: float)
## Another PC knew players that this one did not.
signal players_changed
## A new PC was linked with the code.
signal device_paired
## Another PC knew linked PCs that this one did not, or knew that one was removed.
signal family_changed

## A linked PC wants play to pause, end or go on here: (action, PIN) -> "ok" or why not.
var on_order := Callable()

const STATE_SECONDS := 1.0 / 15.0
const LOGIN_MS := 8000  # time to say who you are
const BYE_MS := 400  # how long closing waits for visitors to go home
const LIST_MS := 20000  # time to compare lists of players and copy photos
const SILENT_MS := 8000  # no word for this long = connection lost
const CODE_MS := 120000  # a pairing code works for two minutes...
const CODE_TRIES := 5  # ...or five wrong guesses
const MESSAGES_PER_SECOND := 40.0  # building, undo and emotes, per guest
const ROBOT_MS := 1500  # a robot nobody hears of any more has gone home
## What a visitor cannot do while the island is paused.
const CHANGES: Array[String] = ["place", "remove", "paint", "canvas", "undo", "pet", "robot", "challenge", "ride", "race"]
const SPARE_CONNECTIONS := 4  # room to tell a sixth player "the island is full"

var world: VoxelWorld
var commands: WorldCommands
var store: PairingStore
## Returns the host player's pose: [position, yaw, pitch, flying].
var host_pose: Callable
## Returns the time of day and the animals: [DayClock.time, AnimalHerd.state()].
var nature: Callable
## The race cars of this island, or null if it has none.
var cars: RaceCars
## The family's players, shared with every paired PC.
var profiles: ProfileService
## Knows whether this PC has a newer version of the game for others.
var updates: Updates
## The name of the player on this PC.
var my_name := "":
	set(value):
		my_name = value
		if _peer:
			_send_roster()
## Their colour, see NetProtocol.COLORS.
var my_color := 0:
	set(value):
		my_color = value
		_wear_mine()
		if _peer:
			_send_roster()
## Returns the pixels of the picture of this island, or nothing. See NetProtocol.CARD_SIZE.
var picture: Callable
## When another PC last reached this one without being asked (milliseconds), 0: never.
var knocked_at := 0
## Where a new guest starts.
var spawn_point := Vector3.ZERO
## Last known place of each guest PC, saved with the island: id -> [x, y, z, yaw].
var last_places := {}
## How long a lost guest's character waits for them.
var parked_ms := 120000
## Seat number (1 to 4) -> guest. See _seat_guest() for the fields.
var guests := {}
## Seat number -> [position, yaw, when] of the robots that are helping somebody.
var robots := {}
## The challenge everybody does together: [id, anchor], or [].
var shared := []
var pairing_code := ""
var port := 0

var _peer: ENetMultiplayerPeer
var _find: PacketPeerUDP
var _knocker: PacketPeerUDP
var _shown_color := 0  # of the host
var _rev := randi() & 0xFFFFFF  # another number each time the game starts
var _connections := {}  # network id -> {"since", "nonce", "slot"}
var _code_until := 0
var _code_misses := 0
var _state_timer := 0.0
var _nature_next := false  # animals are slower than players: every second time will do
var _changes := PackedInt32Array()
var _robots_sent := false
var _cars_wait := 0  # parked cars are only mentioned now and then
var _drivers := []  # as the visitors know them
var _stop := [-1, false]  # see tell_stop()


func start(p_world: VoxelWorld, p_commands: WorldCommands, p_store: PairingStore,
		p_port := NetProtocol.GAME_PORT, p_find_port := NetProtocol.FIND_PORT) -> Error:
	world = p_world
	commands = p_commands
	store = p_store
	port = p_port
	store.identity()
	_peer = ENetMultiplayerPeer.new()
	# IPv4 only: home routers hide IPv4 addresses from the internet, but IPv6
	# ones can be reachable from outside.
	_peer.set_bind_ip("0.0.0.0")
	var err := _peer.create_server(port, NetProtocol.MAX_GUESTS + SPARE_CONNECTIONS)
	if err == OK:
		err = NetProtocol.encrypt_host(_peer, store)
	if err != OK:
		_peer = null
		return err
	_peer.peer_connected.connect(_on_connected)
	_peer.peer_disconnected.connect(_on_disconnected)
	# Without this second port guests can still join by a remembered address.
	_find = PacketPeerUDP.new()
	if _find.bind(p_find_port, "0.0.0.0") != OK:
		push_warning("Port %d is busy, so other PCs may not see this island." % p_find_port)
		_find = null
	_knocker = PacketPeerUDP.new()
	if _knocker.bind(0, "0.0.0.0") != OK:
		_knocker = null
	if world:
		world.block_changed.connect(_on_block_changed)
		commands.blockers.append(_guest_in_the_way)
	return OK


func stop() -> void:
	if _peer == null:
		return
	_flush_changes()
	var peer := _peer
	_peer = null
	peer.peer_disconnected.disconnect(_on_disconnected)
	NetProtocol.say_bye(peer, _connections.keys(), BYE_MS)
	if _find:
		_find.close()
		_find = null
	if _knocker:
		_knocker.close()
		_knocker = null
	for slot in guests:
		_remember_place(guests[slot])
	guests.clear()
	_connections.clear()
	pairing_code = ""
	if world:
		world.block_changed.disconnect(_on_block_changed)
		commands.blockers.erase(_guest_in_the_way)
	roster_changed.emit()


func is_open() -> bool:
	return _peer != null


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	poll(delta)


func poll(delta: float) -> void:
	if _peer == null:
		return
	_peer.poll()
	while _peer and _peer.get_available_packet_count() > 0:
		var id := _peer.get_packet_peer()
		_on_packet(id, _peer.get_packet())
	_answer_searches()
	_check_clocks(delta)
	_flush_changes()
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state_timer = STATE_SECONDS
		_send_state()


func online_count() -> int:
	var n := 0
	for slot in guests:
		if guests[slot]["online"]:
			n += 1
	return n


# ---------- pairing ----------

## Starts a two-minute pairing window and returns the six-digit code.
func open_pairing() -> String:
	pairing_code = NetProtocol.new_code()
	_code_until = Time.get_ticks_msec() + CODE_MS
	_code_misses = 0
	return pairing_code


## This PC may not visit any more. If it is here now, it goes home.
func turn_away(device: String) -> void:
	for slot in guests.keys():
		if guests[slot]["device"] == device:
			var id: int = guests[slot]["id"]
			if guests[slot]["online"] and _connections.has(id):
				_connections[id]["slot"] = 0
				_connections[id]["since"] = Time.get_ticks_msec()
				_refuse(id, "not_paired")
			_remove_guest(slot)


## Tells every visitor that play stops in this many seconds, or (frozen) has
## stopped. -1 means: go on playing.
func tell_stop(seconds: int, frozen: bool) -> void:
	_stop = [seconds, frozen]
	_send_all(["stop", seconds, frozen])


func close_pairing() -> void:
	pairing_code = ""


func pairing_seconds_left() -> int:
	return maxi(0, (_code_until - Time.get_ticks_msec()) / 1000) if pairing_code != "" else 0


# ---------- connections ----------

func _on_connected(id: int) -> void:
	var link := _peer.get_peer(id)
	if link == null or not NetProtocol.is_home_address(link.get_remote_address()):
		_peer.disconnect_peer(id, true)
		return
	NetProtocol.never_hold_back(link)
	var nonce := Crypto.new().generate_random_bytes(NetProtocol.NONCE_BYTES)
	_connections[id] = {"since": Time.get_ticks_msec(), "nonce": nonce, "slot": 0, "refused": false, "list_only": false}
	_send(id, ["hello", NetProtocol.VERSION, store.device_id, nonce, store.tls_certificate, store.family.public_key, store.family.introductions()])


func _on_disconnected(id: int) -> void:
	var c: Dictionary = _connections.get(id, {})
	_connections.erase(id)
	if not c.is_empty() and c["slot"] > 0:
		_park(c["slot"])


## Tells a PC why it cannot join, then hangs up once the message has gone.
func _refuse(id: int, reason: String) -> void:
	_connections[id]["refused"] = true
	_send(id, ["refused", reason])
	_peer.get_peer(id).peer_disconnect_later()


func _drop(id: int) -> void:
	var c: Dictionary = _connections.get(id, {})
	_connections.erase(id)
	if not c.is_empty() and c["slot"] > 0:
		_park(c["slot"])
	if _peer.get_peer(id):
		_peer.disconnect_peer(id, true)


func _check_clocks(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if pairing_code != "" and now > _code_until:
		pairing_code = ""
	for id in _connections.keys():
		var c: Dictionary = _connections[id]
		if c["slot"] == 0:
			if now - c["since"] > (LIST_MS if c["list_only"] else LOGIN_MS):
				_drop(id)
		elif now - guests[c["slot"]]["heard"] > SILENT_MS:
			_drop(id)
	for slot in guests.keys():
		var g: Dictionary = guests[slot]
		g["budget"] = minf(g["budget"] + delta * MESSAGES_PER_SECOND, MESSAGES_PER_SECOND)
		if not g["online"] and now - g["lost_at"] > parked_ms:
			_remove_guest(slot)


## Three ways to prove that this is a linked PC: the code that a grown-up typed, a token
## from before there was a family, or the introductions of PCs that this one knows.
## In every case it also proves that it owns the key it shows, which is what counts from then on.
func _login(id: int, m: Array) -> void:
	if m.size() > 1 and m[1] is int and m[1] != NetProtocol.VERSION:
		_refuse(id, "version")
		return
	if m.size() != 11 or not (m[1] is int) or not (m[2] is String) or not (m[3] is String) \
			or not (m[4] is PackedByteArray) or not (m[5] is PackedByteArray) or not (m[6] is bool) \
			or not (m[7] is String) or not (m[8] is String) or not (m[9] is PackedByteArray) or not (m[10] is Array):
		_drop(id)
		return
	var device: String = m[2]
	var public_key: String = m[7]
	if device.length() != 32 or not device.is_valid_hex_number() or device == store.device_id \
			or m[4].size() != NetProtocol.NONCE_BYTES or NetProtocol.read_certificate(m[8]) == null:
		_drop(id)
		return
	var nonces: PackedByteArray = _connections[id]["nonce"] + m[4] + NetProtocol.fingerprint(store.tls_certificate)
	var says := NetProtocol.guest_text(device, public_key, m[8])
	if m[3] == "code" and pairing_code == "":
		_refuse(id, "no_code")
		return
	var key := PackedByteArray()  # stays empty for a PC of the family
	var ok := false
	match m[3]:
		"code":
			key = NetProtocol.key_from_code(pairing_code, nonces)
			ok = NetProtocol.same(NetProtocol.hmac(key, says, nonces), m[5])
			if not ok:
				_code_misses += 1
				if _code_misses >= CODE_TRIES:
					pairing_code = ""
				_refuse(id, "wrong_code")
				return
		"token":
			for token in store.old_tokens(device):
				if not ok and not token.is_empty() and NetProtocol.same(NetProtocol.hmac(token, says, nonces), m[5]):
					key = token
					ok = true
		"family":
			if store.merge_family(m[10]):
				_tell_family()
			ok = store.family.has(device) and store.family.members[device]["public"] == public_key \
				and store.family.members[device]["certificate"] == m[8]
	if not ok or not Family.verify(public_key, says + nonces.hex_encode(), m[9]):
		_refuse(id, "not_paired")
		return
	if m[3] != "family":
		store.link(device, public_key, m[8])
		store.merge_family(m[10])
		_tell_family()
	if m[3] == "code":
		pairing_code = ""  # one code links one PC
		device_paired.emit()
	var proof := NetProtocol.hmac(key, "host", nonces) if not key.is_empty() else PackedByteArray()
	if m[6]:  # only here to compare lists and see the picture of the island, not to visit
		_connections[id]["list_only"] = true
		_send(id, ["list", proof, profiles.to_message() if profiles else [], store.family.to_message(), _card()])
		return
	if world == null:
		_refuse(id, "not_shared")
		return
	# The same PC coming back takes its own seat again.
	for slot in guests:
		if guests[slot]["device"] == device and guests[slot]["online"]:
			_drop(guests[slot]["id"])
			break
	var slot := _find_seat(device)
	if slot == 0:
		_refuse(id, "full")
		return
	_seat_guest(id, slot, device)
	_flush_changes()  # everybody else hears these; the newcomer gets them in the island
	var g: Dictionary = guests[slot]
	_connections[id]["slot"] = slot
	_send(id, ["welcome", proof, slot, world.chunks_x, world.chunks_z,
		g["position"], g["yaw"], NetProtocol.pack_world(world), store.family.to_message()])
	_send_roster()
	if profiles:
		_send(id, ["players", profiles.to_message()])
	if _stop[0] >= 0:
		_send(id, ["stop", _stop[0], _stop[1]])
	if not shared.is_empty():
		_send(id, ["challenge", shared[0], shared[1]])


## A seat for this PC: the one it is parked in, the one it had last time, any
## free one, or the seat of whoever has been gone longest. 0 = island full.
func _find_seat(device: String) -> int:
	for slot in guests:
		if guests[slot]["device"] == device:
			return slot
	var usual := int(store.note(device, "slot", 0))
	if usual >= 1 and usual <= NetProtocol.MAX_GUESTS and not guests.has(usual):
		return usual
	for slot in range(1, NetProtocol.MAX_GUESTS + 1):
		if not guests.has(slot):
			return slot
	var oldest := 0
	for slot in guests:
		if not guests[slot]["online"] and (oldest == 0 or guests[slot]["lost_at"] < guests[oldest]["lost_at"]):
			oldest = slot
	if oldest > 0:
		_remove_guest(oldest)
	return oldest


func _seat_guest(id: int, slot: int, device: String) -> void:
	var place: Array = last_places.get(device, [])
	var pos := spawn_point
	var yaw := 0.0
	if guests.has(slot):
		pos = guests[slot]["position"]
		yaw = guests[slot]["yaw"]
	elif place.size() == 4:
		pos = Vector3(place[0], place[1], place[2])
		yaw = place[3]
	guests[slot] = {
		"id": id, "device": device, "online": true, "lost_at": 0, "heard": Time.get_ticks_msec(),
		"position": pos, "yaw": yaw, "pitch": 0.0, "flying": false, "budget": MESSAGES_PER_SECOND,
		"name": guests[slot]["name"] if guests.has(slot) else "",
		"color": guests[slot]["color"] if guests.has(slot) else _free_color(slot, slot),
		"dressed": guests.has(slot),
	}
	store.remember_seat(device, slot)


## The connection is gone but the player may be back in a moment.
func _park(slot: int) -> void:
	if guests.has(slot):
		guests[slot]["online"] = false
		guests[slot]["lost_at"] = Time.get_ticks_msec()
		_remember_place(guests[slot])
		_send_roster()


func _remove_guest(slot: int) -> void:
	_remember_place(guests[slot])
	guests.erase(slot)
	commands.undo_stacks.erase(slot)  # the next player here starts afresh
	_send_roster()


func _remember_place(g: Dictionary) -> void:
	var p: Vector3 = g["position"]
	last_places[g["device"]] = [p.x, p.y, p.z, g["yaw"]]


# ---------- messages from guests ----------

func _on_packet(id: int, bytes: PackedByteArray) -> void:
	if not _connections.has(id) or _connections[id]["refused"]:
		return
	var proved: bool = _connections[id]["slot"] > 0 or _connections[id]["list_only"]
	var limit := NetProtocol.MAX_PHOTO_MESSAGE if proved else NetProtocol.MAX_LOGIN_MESSAGE
	var m: Array = NetProtocol.decode(bytes) if bytes.size() <= limit else []
	if m.is_empty() or (bytes.size() > NetProtocol.MAX_GUEST_MESSAGE and not m[0] in ["photo", "players"] and (proved or m[0] != "login")):
		_drop(id)
		return
	var slot: int = _connections[id]["slot"]
	if slot == 0:
		if m[0] == "login":
			_login(id, m)
		elif m[0] == "need" and proved:
			_on_need(id, m)
		elif m[0] == "players" and proved:
			_on_players(m)
			_send(id, ["need", profiles.missing_photos() if profiles else []])
		elif m[0] == "photo" and proved:
			_on_photo(m)
		elif m[0] == "order" and proved and m.size() == 3 and m[1] is String and m[2] is String and on_order.is_valid():
			_send(id, ["ordered", on_order.call(m[1], m[2])])
		elif m[0] == "done" and proved:
			_connections[id]["refused"] = true  # nothing more to hear
			_peer.get_peer(id).peer_disconnect_later()
		else:
			_drop(id)
		return
	var g: Dictionary = guests[slot]
	g["heard"] = Time.get_ticks_msec()
	match m[0]:
		"alive":
			return
		"pose":
			_on_pose(g, m)
			return
		"car":
			if cars and not _stop[1] and m.size() == 5 and m[1] is Vector3 and m[2] is float and m[3] is float and m[4] is int:
				cars.move(slot, m[1], m[2], m[3], m[4])
			return
		"bye":
			_connections.erase(id)
			_remove_guest(slot)
			_peer.disconnect_peer(id)
			return
	if g["budget"] < 1.0:
		return
	g["budget"] -= 1.0
	if _stop[1] and m[0] in CHANGES:
		return  # a grown-up paused the island
	match m[0]:
		"place":
			if m.size() == 3 and m[1] is Vector3i and m[2] is int and _in_reach(g, m[1]):
				commands.apply(WorldCommands.place(m[1], m[2]), slot)
		"remove":
			if m.size() == 2 and m[1] is Vector3i and _in_reach(g, m[1]):
				commands.apply(WorldCommands.remove(m[1]), slot)
		"paint":
			if m.size() == 3 and m[1] is Vector3i and m[2] is int \
					and g["position"].distance_to(Vector3(m[1])) <= ChallengeRun.PAINT_REACH + 4.0:
				commands.apply(WorldCommands.paint(m[1], m[2]), slot)
		"canvas":
			if m.size() == 4 and m[1] is Vector3i and m[2] is Vector2i and m[3] is bool:
				if m[3]:
					commands.put_canvas(m[1], m[2])
				else:
					commands.take_canvas(m[1], m[2])
		"undo":
			commands.undo(slot)
		"pet":
			if m.size() == 2 and m[1] is int:
				pet_wanted.emit(slot, m[1])
		"robot":
			if m.size() == 3 and m[1] is Vector3 and m[2] is float and m[1].is_finite() and is_finite(m[2]):
				show_robot(slot, m[1], m[2])
			elif m.size() == 1:
				robots.erase(slot)
		"ride":
			if cars and m.size() == 2 and m[1] is int:
				if m[1] < 0:
					cars.leave(slot)
				elif m[1] < cars.cars.size() and near_enough(g["position"], cars.cars[m[1]]["pos"]):
					cars.sit(slot, m[1])
				_cars_wait = 0
		"race":
			if cars and m.size() == 2 and m[1] is int and cars.car_of(slot) >= 0:
				race_wanted.emit(m[1])
		"finish":
			if cars and m.size() == 2 and m[1] is float:
				race_finished.emit(slot, m[1])
		"challenge":
			if m.size() == 3 and m[1] is String and m[2] is Vector3i:
				challenge_wanted.emit(m[1], m[2])
		"players":
			_on_players(m)
			if profiles and not profiles.missing_photos().is_empty():
				_send(id, ["need", profiles.missing_photos()])
		"need":
			_on_need(id, m)
		"photo":
			_on_photo(m)
		"name":
			if m.size() == 3 and m[1] is String and m[2] is int and m[2] >= 0 and m[2] < NetProtocol.COLORS.size():
				g["name"] = ProfileService.clean_name(m[1])
				g["color"] = _free_color(m[2], slot)
				g["dressed"] = true
				_wear_mine()
				store.saw(g["device"], g["name"])
				_send_roster()
		"emote":
			if m.size() == 2 and m[1] is int and m[1] >= 0 and m[1] < NetProtocol.EMOTES.size():
				send_emote(m[1], slot)


func _on_pose(g: Dictionary, m: Array) -> void:
	if m.size() != 5 or not (m[1] is Vector3) or not (m[2] is float) or not (m[3] is float) or not (m[4] is bool):
		return
	var p: Vector3 = m[1]
	if not p.is_finite() or not is_finite(m[2]) or not is_finite(m[3]):
		return
	if p.x < 0 or p.z < 0 or p.x > world.size_x() or p.z > world.size_z() or p.y < -20 or p.y > 500:
		return
	g["position"] = p
	g["yaw"] = m[2]
	g["pitch"] = m[3]
	g["flying"] = m[4]


## Guests can only change blocks near themselves. A few blocks of slack,
## because their last known position is slightly old.
func _in_reach(g: Dictionary, cell: Vector3i) -> bool:
	return near_enough(g["position"], Vector3(cell) + Vector3.ONE * 0.5)


static func near_enough(feet: Vector3, thing: Vector3) -> bool:
	return (feet + Vector3(0, Player.EYE_HEIGHT, 0)).distance_to(thing) <= Player.REACH + 4.0


func _guest_in_the_way(cell: Vector3i) -> bool:
	for slot in guests:
		if guests[slot]["online"] and Player.body_overlaps(guests[slot]["position"], cell):
			return true
	return false


# ---------- messages to guests ----------

func _send(id: int, message: Array, reliable := true) -> void:
	if _peer == null or not _connections.has(id):
		return
	_peer.set_target_peer(id)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable \
		else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	_peer.put_packet(NetProtocol.encode(message))


func _send_all(message: Array, reliable := true) -> void:
	for slot in guests:
		if guests[slot]["online"]:
			_send(guests[slot]["id"], message, reliable)


func _on_block_changed(pos: Vector3i, _old: int, new_id: int) -> void:
	_changes.append(NetProtocol.pack_pos(pos))
	_changes.append(new_id)


func _flush_changes() -> void:
	if _changes.is_empty():
		return
	_send_all(["blocks", _changes])
	_changes = PackedInt32Array()


func _send_state() -> void:
	if online_count() == 0:
		return
	var pose: Array = host_pose.call() if host_pose.is_valid() else [spawn_point, 0.0, 0.0, false]
	var s := PackedFloat32Array()
	_add_pose(s, 0, pose[0], pose[1], pose[2], pose[3])
	for slot in guests:
		var g: Dictionary = guests[slot]
		_add_pose(s, slot, g["position"], g["yaw"], g["pitch"], g["flying"])
	_send_all(["state", s], false)
	_nature_next = not _nature_next
	_send_robots()
	_send_cars()
	if _nature_next and nature.is_valid():
		_send_all(["nature"] + nature.call(), false)


func _add_pose(s: PackedFloat32Array, slot: int, p: Vector3, yaw: float, pitch: float, flying: bool) -> void:
	s.append_array(PackedFloat32Array([slot, p.x, p.y, p.z, yaw, pitch, 1.0 if flying else 0.0]))


## The robot of the player in this seat is here.
func show_robot(slot: int, at: Vector3, yaw: float) -> void:
	robots[slot] = [at, yaw, Time.get_ticks_msec()]


func robots_state() -> PackedFloat32Array:
	var s := PackedFloat32Array()
	for slot in robots.keys():
		var r: Array = robots[slot]
		if Time.get_ticks_msec() - r[2] > ROBOT_MS:
			robots.erase(slot)
			continue
		s.append_array(PackedFloat32Array([slot, r[0].x, r[0].y, r[0].z, r[1]]))
	return s


func _send_robots() -> void:
	var s := robots_state()
	if s.is_empty() and not _robots_sent:
		return
	_send_all(["robots", s], s.is_empty())  # the last one, which removes them, must arrive
	_robots_sent = not s.is_empty()


func _send_cars() -> void:
	_cars_wait -= 1
	if cars == null or (_cars_wait > 0 and not cars.anybody_drives()):
		return
	_cars_wait = 8
	# Where a car is comes again and again, so one message may get lost. Who got in or out may not:
	# with bad Wi-Fi the others would seem to sit in their cars for seconds.
	var drivers := cars.cars.map(func(c): return c["driver"])
	if drivers != _drivers:
		_drivers = drivers
		_cars_wait = 0  # and once more right after it, in case an older message comes late
		_send_all(["cars", cars.state()])
		return
	_send_all(["cars", cars.state()], false)


## The cars line up in this order of seats. Race.NONE: the race is over.
func send_race(kind: int, grid: PackedInt32Array) -> void:
	_send_all(["race", kind, grid])


func send_places(places: PackedFloat32Array) -> void:
	_send_all(["places", places])


## Starts a challenge for everybody. id "" stops it.
func share_challenge(id: String, anchor := Vector3i.ZERO) -> void:
	shared = [id, anchor] if id != "" else []
	_send_all(["challenge", id, anchor])


func finish_challenge() -> void:
	if not shared.is_empty():
		_send_all(["challenge_done", shared[0]])
	shared = []


## Everybody sees the heart.
func send_petted(animal: int) -> void:
	_send_all(["petted", animal])


## Where the player in this seat is, or null if nobody is there.
func guest_position(slot: int):
	return guests[slot]["position"] if guests.has(slot) and guests[slot]["online"] else null


## Who is here: seat number -> true if connected, false if parked.
func roster() -> Dictionary:
	var r := {0: true}
	for slot in guests:
		r[slot] = guests[slot]["online"]
	return r


func _on_players(m: Array) -> void:
	if profiles and m.size() == 2 and m[1] is Array and profiles.merge(m[1]):
		send_players()
		players_changed.emit()


## Sends the photos that another paired PC does not have yet.
func _on_need(id: int, m: Array) -> void:
	if profiles and m.size() == 2 and m[1] is Array:
		for photo in m[1].slice(0, ProfileService.MAX_PLAYERS):
			var pixels := profiles.photo_pixels(photo)
			if not pixels.is_empty():
				_send(id, ["photo", pixels])


func _on_photo(m: Array) -> void:
	if profiles and m.size() == 2 and profiles.receive_photo(m[1]):
		send_players()  # the others ask for the photo when they hear this
		players_changed.emit()


func send_players() -> void:
	if profiles:
		_send_all(["players", profiles.to_message()])


## Seat number -> name, "" for someone who has not typed one.
func names() -> Dictionary:
	var n := {0: my_name}
	for slot in guests:
		n[slot] = guests[slot]["name"]
	return n


func _send_roster() -> void:
	card_changed()
	_send_all(["roster", roster(), names(), colors()])
	roster_changed.emit()


func send_emote(emote: int, slot := 0) -> void:
	_send_all(["emote", slot, emote])
	emote_received.emit(slot, emote)


# ---------- answering "is anybody there?" ----------

func _answer_searches() -> void:
	if _find == null:
		return
	for one in NetProtocol.answer_searches(_find, store.device_id, port, 1 + online_count() if world else 0,
			[world != null, pairing_code != "", _rev]):
		var m: Array = one[0]
		if m[1] == "knock":
			# The question goes to the whole network, so this PC hears its own knock too.
			if m.size() == 4 and m[3] is String and m[3] == store.device_id:
				continue
			knocked_at = Time.get_ticks_msec()
		elif m[1] == "knock?" and m.size() == 4 and m[3] is int and m[3] > 1024 and m[3] < 65536 and _knocker:
			# From another port than the answers: a strict firewall only lets those in.
			_knocker.set_dest_address(one[1], m[3])
			_knocker.put_packet(NetProtocol.encode([NetProtocol.FIND_MAGIC, "knock", NetProtocol.VERSION, store.device_id]))
		elif m[1] == "update?" and updates:
			updates.on_question(m)
			if updates.offer[0] > m[2]:
				_find.set_dest_address(one[1], one[2])
				_find.put_packet(NetProtocol.encode([NetProtocol.FIND_MAGIC, "update", updates.offer[0], store.device_id, updates.offer[1]]))


## What other PCs show of this island has changed.
func card_changed() -> void:
	_rev = (_rev + 1) & 0xFFFFFF


## [the names of who is here, their colours, the picture]
func _card() -> Array:
	if world == null:
		return []
	var who := []
	var worn := PackedInt32Array()
	var seats := roster()
	var called := names()
	var wear := colors()
	for slot in seats:
		if seats[slot]:
			who.append(called[slot])
			worn.append(wear[slot])
	var pixels: PackedByteArray = picture.call() if picture.is_valid() else PackedByteArray()
	if not pixels.is_empty():
		pixels = pixels.compress(FileAccess.COMPRESSION_ZSTD)
	return [who, worn, pixels]


## A PC was linked or removed: everybody who is here hears it now.
func _tell_family() -> void:
	_send_all(["family", store.family.to_message()])
	family_changed.emit()
	for slot in guests.keys():
		if guests.has(slot) and not store.is_linked(guests[slot]["device"]):
			turn_away(guests[slot]["device"])


# ---------- colours ----------

## Seat number -> colour. No two are the same.
func colors() -> Dictionary:
	var out := {0: _shown_color}
	for slot in guests:
		out[slot] = guests[slot]["color"]
	return out


## The wanted colour, or another one if somebody here already has it.
func _free_color(wanted: int, slot: int) -> int:
	var taken := []
	if slot != 0:
		taken.append(_shown_color)
	for other in guests:
		if other != slot and guests[other]["dressed"]:
			taken.append(guests[other]["color"])
	if not taken.has(wanted):
		return wanted
	for color in NetProtocol.COLORS.size():
		if not taken.has(color):
			return color
	return wanted


func _wear_mine() -> void:
	_shown_color = _free_color(my_color, 0)
