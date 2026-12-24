class_name Updates
extends Node
## Brings a new version of the game from one PC of the family to the others.
##
## The installer is one file that carries its own signature. Installing the game keeps a copy
## of it next to the game. A grown-up then says once, with the PIN, that the other PCs may have
## it. Linked PCs ask now and then, fetch it quietly while somebody plays, check the
## signature, and install it the next time the game starts:
##
##   dad's PC: installer --> game --> "give it to the others", PIN
##                                       ^  "is there something newer than 7?" (UDP, like the search for islands)
##   child's PC: ask ------------------- '  fetch (encrypted, only from a linked PC) --> check --> next start: install
##
## The secret key that signs is not in the repository, see docs/releases.md. So whatever another
## PC sends, only an installer that we made ever runs here, and only one that is newer.
##
## Raise BUILD for every installer that leaves the house. The questions and answers here must
## stay the same for ever: they are the one thing that old and new versions have to agree on.

## Something about the versions changed: here, on the way, or on another PC.
signal changed

const BUILD := 2
const PUBLIC_KEY := "-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAthdVAzVtacR/NBn5FZJq
K6gLHz1DL4JICckFDGabWiGOpSnS5E6KU9wwahlmcYtdajzhFidB/nQuihyXKUYU
FCJ3FAuTSFvfCAyqwFaHE5xWFMPqQk5bxBRsvb3A85fU4wWnKckhnbQFmngrXkMe
/+YqRO/MrXu0gXUgbjtN857jJci6D/Vh7Rb0Pgq8D5YDDSRGDiqMbHt4qI4Axwob
YQdnu/IpnA1Q6T8dPg/rAHxBbhBnZ6FXxQ0tG4w7B65yKp+jTnqcbk04TFqcJVEU
o/8FVvtUwN/jDR8XBt64YouSTm2wr0+BWhTtLzY+NoW2CsmUJDDAVu44pb6gwntE
S/n1CdASam1GvREE/uZCdoawuPoV9nP0wmhsHjiEKEoV5uSzazJUwJ95nG8QYx1V
6BwBVuh2Q3IwejkWSCzojtxhcjeP8JAHsjWxHq5GyLgJ4NcMU8DwMGdajWMH8wUD
0P3/PwGZOpREMwXRukifHryP29jI78iYuK4YghnKVu99AgMBAAE=
-----END PUBLIC KEY-----
"
const PORT := 24684  # the installer itself (TCP)
const INSTALLER := "BlockIslandSetup.exe"  # next to the game, put there by itself
const MAGIC := "BLKISLE1"  # the last bytes of the installer, and the first of a request
const MAX_SIZE := 400 << 20
const MAX_TRIES := 2  # to install the same version, in case an antivirus program stops it
const ASK_SECONDS := 10.0
const FORGET_MS := 40000
const SILENT_MS := 15000
const MAX_READERS := 4
const PIECE := 16384
const WORK_US := 2000  # per frame, so that nobody who plays notices

## Other values are only for tests.
var build := BUILD
var public_key := PUBLIC_KEY
var ask_seconds := ASK_SECONDS

var store: PairingStore
var folder := ""  # for what is fetched
var setup_path := ""  # the installer of this version, or a path where there is none
## [build, port] while linked PCs may have the installer of this PC, else [0, 0].
var offer := [0, 0]
## A newer version that is here, checked, and will be installed at the next start. 0: none
var waiting := 0
## How much of a newer version has arrived, 0.0 to 1.0, or -1.0.
var progress := -1.0
## Linked PCs that asked: id -> {"build", "waiting", "seen"}
var others := {}

var _port := PORT
var _find_port := NetProtocol.FIND_PORT
var _own := 0  # the version of the installer that is here, once it was checked
var _ask := 2.0
var _udp: PacketPeerUDP
var _server: TCPServer
var _readers: Array[Dictionary] = []  # PCs that are fetching: {"tcp", "tls", "file", "piece", "since"}
var _fetch := {}  # {"tcp", "tls", "file", "build", "size", "since", "asked"}
var _bad := {}  # versions that arrived damaged; not asked for again until the game starts anew
var _checking: Thread
var _checked := Callable()  # what to do with the answer


func _init(p_store: PairingStore, root: String, port := PORT, find_port := NetProtocol.FIND_PORT, p_setup := "") -> void:
	store = p_store
	folder = root.trim_suffix("/") + "/update/" if root != "user://" else "user://update/"
	_port = port
	_find_port = find_port
	setup_path = p_setup if p_setup != "" else OS.get_executable_path().get_base_dir().path_join(INSTALLER)


func _ready() -> void:
	look_here()


## Finds out which versions are on this PC.
func look_here() -> void:
	_own = 0
	waiting = waiting_build()
	if FileAccess.file_exists(setup_path):
		_check(setup_path, func(found: int):
			_own = found if found == build else 0
			changed.emit())


## False when the game runs from a folder without its installer, as in the editor.
func is_installed() -> bool:
	return FileAccess.file_exists(setup_path)


# ---------- the signature ----------

## The version of this installer, or 0 if it is damaged or not from us.
## After the program itself come a line of text, its signature, both lengths and MAGIC.
static func read_build(path: String, key_text: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 32:
		return 0
	f.seek(f.get_length() - 16)
	var text_size := f.get_32()
	var signature_size := f.get_32()
	if f.get_buffer(8).get_string_from_ascii() != MAGIC or text_size > 512 or signature_size > 1024:
		return 0
	var size := f.get_length() - 16 - text_size - signature_size
	if size <= 0:
		return 0
	f.seek(size)
	var text := f.get_buffer(text_size)
	var signature := f.get_buffer(signature_size)
	var key := CryptoKey.new()
	if key.load_from_string(key_text, true) != OK or not Crypto.new().verify(HashingContext.HASH_SHA256, _sha256(text), signature, key):
		return 0
	# "block-island|7|<bytes>|<sha256>"
	var parts := text.get_string_from_ascii().split("|")
	if parts.size() != 4 or parts[0] != "block-island" or not parts[1].is_valid_int() or parts[2] != str(size):
		return 0
	f.seek(0)
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	var left := size
	while left > 0:
		var piece := f.get_buffer(mini(left, 1 << 20))
		if piece.is_empty():
			return 0
		sum.update(piece)
		left -= piece.size()
	return maxi(0, int(parts[1])) if sum.finish().hex_encode() == parts[3] else 0


static func _sha256(bytes: PackedByteArray) -> PackedByteArray:
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	sum.update(bytes)
	return sum.finish()


## Reading 45 MB takes a moment on an old PC, so it happens next to the game.
func _check(path: String, then: Callable) -> void:
	_end_check()
	_checked = then
	_checking = Thread.new()
	_checking.start(read_build.bind(path, public_key))


func _end_check() -> void:
	if _checking:
		var answer: int = _checking.wait_to_finish()
		_checking = null
		_checked.call(answer)


# ---------- at the start of the game ----------

func _fetched_path(which: int) -> String:
	return folder + "BlockIslandSetup-%d.exe" % which


## A newer version that was fetched before. Clears away what is no longer needed.
func waiting_build() -> int:
	var best := 0
	if not DirAccess.dir_exists_absolute(folder):
		return 0
	for file in DirAccess.get_files_at(folder):
		var digits := file.trim_prefix("BlockIslandSetup-").trim_suffix(".exe").trim_suffix(".part")
		if not digits.is_valid_int() or int(digits) <= build:
			if file != "tries.json" or not _tries_matter():
				DirAccess.remove_absolute(folder + file)
		elif file.ends_with(".exe"):
			best = maxi(best, int(digits))
	return best


func _tries_matter() -> bool:
	return _tries().get("build", 0) > build


func _tries() -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string(folder + "tries.json")) if FileAccess.file_exists(folder + "tries.json") else null
	return {"build": int(data.get("build", 0)), "tries": int(data.get("tries", 0))} if data is Dictionary else {}


## Installing this version did not work, so the game goes on with the old one.
func gave_up() -> bool:
	var t := _tries()
	return waiting > 0 and t.get("build", 0) == waiting and t["tries"] >= MAX_TRIES


## Starts the installer of a newer version that is waiting. If this returns true the
## game has to quit at once: the installer waits for that, and then opens the new one.
func install() -> bool:
	waiting = waiting_build()
	if waiting == 0 or OS.get_name() != "Windows" or not is_installed() or gave_up():
		return false
	var path := _fetched_path(waiting)
	if read_build(path, public_key) != waiting:  # looked at again, because it was lying about
		DirAccess.remove_absolute(path)
		waiting = 0
		return false
	var t := _tries()
	var f := FileAccess.open(folder + "tries.json", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"build": waiting, "tries": t["tries"] + 1 if t.get("build", 0) == waiting else 1}))
	f.close()
	# A grown-up already said yes to this version, on the PC that it came from. So this PC may pass it on.
	store.shared_build = waiting
	store.save()
	OS.set_environment("BLOCK_ISLAND_FOLDER", OS.get_executable_path().get_base_dir().replace("/", "\\"))
	return OS.create_process(ProjectSettings.globalize_path(path), ["/UPDATE"]) > 0


# ---------- giving it to the others ----------

## True if this PC has an installer that the others could get.
func can_share() -> bool:
	return _own > 0


func is_shared() -> bool:
	return can_share() and store.shared_build == build


## A grown-up decided it, with the PIN.
func share() -> void:
	store.shared_build = build
	store.save()
	changed.emit()


## For the page: what is known about a linked PC, or {}.
func known(id: String) -> Dictionary:
	return others.get(id, {})


## A linked PC asked: [magic, "update?", its version, its id, the version waiting there,
## below zero if it could not be installed].
func on_question(m: Array) -> void:
	if m.size() != 5 or not (m[3] is String) or not (m[4] is int) or not store.is_linked(m[3]):
		return
	var before: Dictionary = others.get(m[3], {})
	others[m[3]] = {"build": m[2], "waiting": m[4], "seen": Time.get_ticks_msec()}
	if before.get("build") != m[2] or before.get("waiting") != m[4]:
		changed.emit()


func _serve() -> void:
	var on := is_shared() and not store.linked_pcs().is_empty()
	if on and _server == null:
		_server = TCPServer.new()
		if _server.listen(_port, "0.0.0.0") != OK:
			_server = null  # the game is open in another window, which does the same
			return
	elif not on and _server:
		_server.stop()
		_server = null
		_readers.clear()
	offer = [build, _port] if _server else [0, 0]
	if _server == null:
		return
	while _server.is_connection_available():
		var tcp := _server.take_connection()
		if _readers.size() >= MAX_READERS or not NetProtocol.is_home_address(tcp.get_connected_host()):
			tcp.disconnect_from_host()
			continue
		var tls := StreamPeerTLS.new()
		var mine := store.identity()
		if tls.accept_stream(tcp, TLSOptions.server(mine[0], mine[1])) == OK:
			_readers.append({"tcp": tcp, "tls": tls, "file": null, "piece": PackedByteArray(), "since": Time.get_ticks_msec()})
	for r in _readers.duplicate():
		if not _serve_one(r):
			r["tcp"].disconnect_from_host()
			_readers.erase(r)


## False when this PC has everything, or is gone.
func _serve_one(r: Dictionary) -> bool:
	var tls: StreamPeerTLS = r["tls"]
	tls.poll()
	if Time.get_ticks_msec() - r["since"] > SILENT_MS:
		return false
	if tls.get_status() == StreamPeerTLS.STATUS_HANDSHAKING:
		return true
	if tls.get_status() != StreamPeerTLS.STATUS_CONNECTED:
		return false
	if r["file"] == null:
		if tls.get_available_bytes() < 16:
			return true
		var question: PackedByteArray = tls.get_data(16)[1]
		var f := FileAccess.open(setup_path, FileAccess.READ)
		if question.slice(0, 8).get_string_from_ascii() != MAGIC or f == null or question.decode_u32(8) != build or question.decode_u32(12) > f.get_length():
			return false
		f.seek(question.decode_u32(12))
		r["file"] = f
		var head := PackedByteArray()
		head.resize(8)
		head.encode_u32(0, build)
		head.encode_u32(4, f.get_length())
		r["piece"] = head
	var end := Time.get_ticks_usec() + WORK_US
	while Time.get_ticks_usec() < end:
		if r["piece"].is_empty():
			r["piece"] = r["file"].get_buffer(PIECE)
			if r["piece"].is_empty():
				return true  # all of it is on its way; the other PC hangs up
		var sent: Array = tls.put_partial_data(r["piece"])
		if sent[0] != OK:
			return false
		if sent[1] == 0:
			break
		r["since"] = Time.get_ticks_msec()
		r["piece"] = r["piece"].slice(sent[1])
	return true


# ---------- getting it from another PC ----------

func _process(delta: float) -> void:
	if _checking and not _checking.is_alive():
		_end_check()
	_serve()
	var now := Time.get_ticks_msec()
	for id in others.keys():
		if now - others[id]["seen"] > FORGET_MS:
			others.erase(id)
			changed.emit()
	if store.linked_pcs().is_empty() or not is_installed():
		return
	if _udp == null:
		_udp = PacketPeerUDP.new()
		if _udp.bind(0, "0.0.0.0") != OK:
			_udp = null
			return
		_udp.set_broadcast_enabled(true)
	_ask -= delta
	if _ask <= 0.0:
		_ask = ask_seconds
		for to in IslandFinder.everyone(store):
			_udp.set_dest_address(to, _find_port)
			_udp.put_packet(NetProtocol.encode([NetProtocol.FIND_MAGIC, "update?", build, store.device_id, -waiting if gave_up() else waiting]))
	while _udp.get_available_packet_count() > 0:
		var bytes := _udp.get_packet()
		_on_answer(bytes, _udp.get_packet_ip())
	if not _fetch.is_empty() and not _fetch_more():
		_stop_fetching()


## [magic, "update", version, id of that PC, port]
func _on_answer(bytes: PackedByteArray, address: String) -> void:
	if not _fetch.is_empty() or _checking or bytes.size() > 160 or not NetProtocol.is_home_address(address):
		return
	var m := NetProtocol.decode(bytes)
	if m.size() != 5 or m[0] != NetProtocol.FIND_MAGIC or not (m[1] is String) or m[1] != "update" or not (m[2] is int) or not (m[3] is String) or not (m[4] is int):
		return
	if m[2] <= maxi(build, waiting) or _bad.has(m[2]) or not store.is_linked(m[3]) or m[4] < 1024 or m[4] > 65535:
		return
	var certificate := NetProtocol.read_certificate(store.certificate_of(m[3]))
	if certificate == null:
		return
	var tcp := StreamPeerTCP.new()
	if tcp.connect_to_host(address.trim_prefix("::ffff:"), m[4]) != OK:
		return
	_fetch = {"tcp": tcp, "tls": null, "certificate": certificate, "file": null, "build": m[2], "size": 0, "asked": false, "since": Time.get_ticks_msec()}


func _part_path() -> String:
	return folder + "BlockIslandSetup-%d.part" % _fetch["build"]


## False when it is over, one way or the other.
func _fetch_more() -> bool:
	if Time.get_ticks_msec() - _fetch["since"] > SILENT_MS:
		return false
	var tcp: StreamPeerTCP = _fetch["tcp"]
	if _fetch["tls"] == null:
		tcp.poll()
		if tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING:
			return true
		if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return false
		_fetch["tls"] = StreamPeerTLS.new()
		# Only the linked PC has the key to this certificate.
		return _fetch["tls"].connect_to_stream(tcp, NetProtocol.TLS_NAME, TLSOptions.client(_fetch["certificate"], NetProtocol.TLS_NAME)) == OK
	var tls: StreamPeerTLS = _fetch["tls"]
	tls.poll()
	if tls.get_status() == StreamPeerTLS.STATUS_HANDSHAKING:
		return true
	if tls.get_status() != StreamPeerTLS.STATUS_CONNECTED:
		return false
	if not _fetch["asked"]:
		DirAccess.make_dir_recursive_absolute(folder)
		# Goes on where it stopped, if the game was closed in the middle.
		var f := FileAccess.open(_part_path(), FileAccess.READ_WRITE if FileAccess.file_exists(_part_path()) else FileAccess.WRITE_READ)
		if f == null:
			return false
		f.seek_end()
		_fetch["file"] = f
		var question := MAGIC.to_ascii_buffer()
		question.resize(16)
		question.encode_u32(8, _fetch["build"])
		question.encode_u32(12, f.get_length())
		_fetch["asked"] = true
		return tls.put_data(question) == OK
	var file: FileAccess = _fetch["file"]
	var end := Time.get_ticks_usec() + WORK_US
	while Time.get_ticks_usec() < end and tls.get_status() == StreamPeerTLS.STATUS_CONNECTED:
		if _fetch["size"] == 0:
			if tls.get_available_bytes() < 8:
				break
			var head: PackedByteArray = tls.get_data(8)[1]
			_fetch["size"] = head.decode_u32(4)
			if head.decode_u32(0) != _fetch["build"] or _fetch["size"] > MAX_SIZE or _fetch["size"] < file.get_length():
				return false
		var got: Array = tls.get_partial_data(mini(PIECE, _fetch["size"] - file.get_position()))
		if got[0] != OK or got[1].is_empty():
			break
		file.store_buffer(got[1])
		if file.get_error() != OK:  # the disk is full
			return false
		_fetch["since"] = Time.get_ticks_msec()
	if _fetch["size"] > 0:
		if file.get_position() >= _fetch["size"]:
			_arrived()
			return false
		var now: float = floorf(100.0 * file.get_position() / _fetch["size"]) / 100.0
		if now != progress:
			progress = now
			changed.emit()
	return tls.get_status() == StreamPeerTLS.STATUS_CONNECTED


func _stop_fetching() -> void:
	if _fetch.is_empty():
		return
	if _fetch["file"]:
		_fetch["file"].close()
	_fetch["tcp"].disconnect_from_host()
	_fetch = {}
	if progress >= 0.0:
		progress = -1.0
		changed.emit()


func _arrived() -> void:
	var part := _part_path()
	var which: int = _fetch["build"]
	_fetch["file"].close()
	_fetch["file"] = null
	_check(part, func(found: int):
		if found != which or DirAccess.rename_absolute(part, _fetched_path(which)) != OK:
			DirAccess.remove_absolute(part)  # damaged on the way, or not from us
			_bad[which] = true
			return
		waiting = which
		_ask = 0.0  # tell the other PC
		changed.emit())


func _exit_tree() -> void:
	_stop_fetching()
	if _checking:
		_checking.wait_to_finish()
		_checking = null
