class_name PairingStore
extends RefCounted
## What this PC remembers about shared play, in %APPDATA%\KidsBlocks\together.json:
## its own random id, the grown-up PIN (scrambled), the linked PCs (see Family) and
## where they were last, its certificate, and which PCs a parent may manage it from.

const PIN_TRIES := 5
const PIN_WAIT_MS := 30000

var path: String
var device_id := ""
## Is the island that is open on this PC shared with the linked PCs?
var hosting := false
## Does the game speak on this PC?
var voice := true
## The language of the game on this PC, see Words.
var language := "es"
var pin_salt := ""
var pin_hash := ""
## The linked PCs.
var family := Family.new()
## What this PC noted about them: device id -> {"slot": usual seat here, "name": who
## played there last, "address", "port"}
var notes := {}
## Links from before there was a family, one for each direction: device id ->
## {"tokens": [hex], "certificate": String}. They turn into a family link when the two PCs meet.
var old_links := {}
## Parents' PCs that may manage this one: device id -> {"token": hex}
var parents := {}
## PCs that a parent manages from here: device id -> {"token": hex, "address": String, "port": int, "certificate": String}
var managed := {}
## A parent paused play. Kept here, so that starting the game again does not end it.
var paused := false
## The version of the game that a grown-up gave to the other PCs, see Updates.
var shared_build := 0
## The newest version that was started on this PC.
var seen_build := 0
## What this PC proves with who it is, made the first time.
var tls_key := ""
var tls_certificate := ""
## Extra addresses a grown-up typed in, for Wi-Fi that blocks searching.
var extra_addresses: Array = []
var _pin_misses := 0
var _pin_locked_until := 0


func _init(root: String = "user://") -> void:
	path = root.trim_suffix("/") + "/together.json"
	if root == "user://":
		path = "user://together.json"
	_load()
	if device_id == "":
		device_id = Crypto.new().generate_random_bytes(16).hex_encode()
		save()


func _load() -> void:
	var data = null
	for p in [path, path + ".tmp"]:
		if FileAccess.file_exists(p):
			data = JSON.parse_string(FileAccess.get_file_as_string(p))
			if data is Dictionary:
				break
	if not (data is Dictionary):
		return
	device_id = str(data.get("device_id", ""))
	hosting = data.get("hosting", false) == true
	voice = data.get("voice", true) == true
	if data.get("language") in Words.NAMES:
		language = data["language"]
	pin_salt = str(data.get("pin_salt", ""))
	pin_hash = str(data.get("pin_hash", ""))
	family.from_dict(data.get("family"))
	if data.get("notes") is Dictionary:
		notes = data["notes"]
	if data.get("old_links") is Dictionary:
		old_links = data["old_links"]
	for list in ["allowed", "islands"]:  # how older versions kept them
		for id in data[list] if data.get(list) is Dictionary else {}:
			var one: Dictionary = data[list][id]
			link_old(id, str(one.get("token", "")).hex_decode(), str(one.get("certificate", "")))
			for key in ["slot", "name", "address", "port"]:
				if one.has(key):
					_note(id, key, one[key])
	if data.get("parents") is Dictionary:
		parents = data["parents"]
	if data.get("managed") is Dictionary:
		managed = data["managed"]
	paused = data.get("paused", false) == true
	shared_build = int(data.get("shared_build", 0))
	seen_build = int(data.get("seen_build", 0))
	tls_key = str(data.get("tls_key", ""))
	tls_certificate = str(data.get("tls_certificate", ""))
	if data.get("extra_addresses") is Array:
		extra_addresses = data["extra_addresses"]


func save() -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_warning("Could not save " + path)
		return
	f.store_string(JSON.stringify({
		"device_id": device_id, "hosting": hosting, "voice": voice, "language": language, "pin_salt": pin_salt, "pin_hash": pin_hash,
		"family": family.to_dict(), "notes": notes, "old_links": old_links, "extra_addresses": extra_addresses,
		"parents": parents, "managed": managed, "paused": paused, "shared_build": shared_build, "seen_build": seen_build, "tls_key": tls_key, "tls_certificate": tls_certificate,
	}, "  "))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(path + ".tmp", path)


# ---------- grown-up PIN ----------

func has_pin() -> bool:
	return pin_hash != ""


func set_pin(pin: String) -> void:
	pin_salt = Crypto.new().generate_random_bytes(16).hex_encode()
	pin_hash = _scramble(pin)
	save()


func check_pin(pin: String) -> bool:
	if pin_locked():
		return false
	if has_pin() and _scramble(pin) == pin_hash:
		_pin_misses = 0
		return true
	_pin_misses += 1
	if _pin_misses >= PIN_TRIES:
		_pin_misses = 0
		_pin_locked_until = Time.get_ticks_msec() + PIN_WAIT_MS
	return false


## After five wrong tries, the PIN page rests for half a minute.
func pin_locked() -> bool:
	return Time.get_ticks_msec() < _pin_locked_until


func _scramble(pin: String) -> String:
	return (pin_salt + pin).sha256_text()


# ---------- linked PCs ----------

func is_linked(device: String) -> bool:
	return family.has(device) or old_links.has(device)


func linked_pcs() -> Array:
	var out := family.members.keys()
	for id in old_links:
		if not out.has(id):
			out.append(id)
	return out


## A grown-up linked that PC with this one, or it was linked before there was a family.
func link(device: String, public_key: String, certificate: String) -> void:
	identity()
	if not family.has(device) or family.members[device]["public"] != public_key or family.members[device]["certificate"] != certificate:
		family.introduce(device, public_key, certificate)
	if family.has(device):
		old_links.erase(device)
	save()


func link_old(device: String, token: PackedByteArray, certificate := "") -> void:
	var one: Dictionary = old_links.get(device, {"tokens": [], "certificate": ""})
	if not one["tokens"].has(token.hex_encode()):
		one["tokens"].append(token.hex_encode())
	if certificate != "":
		one["certificate"] = certificate
	old_links[device] = one


func old_tokens(device: String) -> Array:
	return old_links.get(device, {}).get("tokens", []).map(func(t): return str(t).hex_decode())


## Adds what a linked PC knows about the others. True if something changed.
func merge_family(list) -> bool:
	identity()
	if not family.merge(list):
		return false
	for id in old_links.keys():
		if family.removed.has(id) or family.has(id):
			old_links.erase(id)
	save()
	return true


## Who plays on that PC, so that a grown-up can tell the PCs apart.
func saw(device: String, player: String) -> void:
	if is_linked(device) and player != "":
		_note(device, "name", player)
		save()


func remember_seat(device: String, slot: int) -> void:
	if int(note(device, "slot", 0)) != slot:
		_note(device, "slot", slot)
		save()


func remember_address(device: String, address: String, port: int) -> void:
	if note(device, "address", "") != address or int(note(device, "port", 0)) != port:
		_note(device, "address", address)
		_note(device, "port", port)
		save()


func note(device: String, key: String, otherwise):
	return notes.get(device, {}).get(key, otherwise)


func _note(device: String, key: String, value) -> void:
	if not notes.has(device):
		notes[device] = {}
	notes[device][key] = value


## Unlinks another PC. The other linked PCs hear about it when they meet this one.
## It cannot manage this one any more either. Returns false if it was not linked.
func remove_pc(device: String) -> bool:
	var known := is_linked(device) or parents.has(device)
	identity()
	family.remove(device)
	old_links.erase(device)
	parents.erase(device)
	notes.erase(device)
	save()
	return known


## That PC does not know this one any more.
func forget_pc(device: String) -> void:
	family.lose(device)
	old_links.erase(device)
	save()


## The certificate of a PC this one connects to, or "" if it is not known yet.
func certificate_of(device: String) -> String:
	for list in [family.members, old_links, managed]:
		if str(list.get(device, {}).get("certificate", "")) != "":
			return list[device]["certificate"]
	return ""


# ---------- parents' PCs ----------

func allow_parent(device: String, token: PackedByteArray) -> void:
	parents[device] = {"token": token.hex_encode()}
	save()


func parent_token(device: String) -> PackedByteArray:
	return str(parents.get(device, {}).get("token", "")).hex_decode()


func remember_managed(id: String, token: PackedByteArray, address: String, port: int, certificate: String) -> void:
	managed[id] = {"token": token.hex_encode(), "address": address, "port": port, "certificate": certificate}
	save()


func managed_token(id: String) -> PackedByteArray:
	return str(managed.get(id, {}).get("token", "")).hex_decode()


func forget_managed(id: String) -> void:
	managed.erase(id)
	save()


# ---------- this PC's own certificate ----------

## [key, certificate]. Made once, which takes up to a second on an old PC.
func identity() -> Array:
	var key := CryptoKey.new()
	var certificate := X509Certificate.new()
	if tls_key != "" and key.load_from_string(tls_key) == OK and certificate.load_from_string(tls_certificate) == OK:
		if family.certificate != tls_certificate:
			family.setup(device_id, key, tls_certificate)
		return [key, certificate]
	var crypto := Crypto.new()
	key = crypto.generate_rsa(2048)
	# Many years on both sides, because the clock of an old laptop may be wrong.
	certificate = crypto.generate_self_signed_certificate(key, "CN=" + NetProtocol.TLS_NAME, "20000101000000", "20491231235959")
	tls_key = key.save_to_string()
	tls_certificate = certificate.save_to_string()
	family.setup(device_id, key, tls_certificate)
	save()
	return [key, certificate]


## Where to look for islands besides asking the whole network.
func known_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for id in linked_pcs():
		out.append(str(note(id, "address", "")))
	for id in managed:
		out.append(str(managed[id].get("address", "")))
	for a in extra_addresses:
		out.append(str(a))
	return out
