class_name PairingStore
extends RefCounted
## What this PC remembers about shared play, in %APPDATA%\KidsBlocks\together.json:
## its own random id, the grown-up PIN (scrambled), which PCs may join, and
## which islands it has joined before, who last played on those PCs, its certificate,
## and which PCs a parent may manage it from.

const PIN_TRIES := 5
const PIN_WAIT_MS := 30000

var path: String
var device_id := ""
## Should this PC's island be open to paired PCs whenever the game runs?
var hosting := false
## Does the game speak on this PC?
var voice := true
## The language of the game on this PC, see Words.
var language := "es"
var pin_salt := ""
var pin_hash := ""
## PCs allowed to join this one: device id -> {"token": hex, "slot": int, "name": who played there last}
var allowed := {}
## Islands this PC may join: device id -> {"token": hex, "address": String, "port": int, "certificate": String}
var islands := {}
## Parents' PCs that may manage this one: device id -> {"token": hex}
var parents := {}
## PCs that a parent manages from here: device id -> the same as in islands.
var managed := {}
## A parent paused play. Kept here, so that starting the game again does not end it.
var paused := false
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
	if data.get("allowed") is Dictionary:
		allowed = data["allowed"]
	if data.get("islands") is Dictionary:
		islands = data["islands"]
	if data.get("parents") is Dictionary:
		parents = data["parents"]
	if data.get("managed") is Dictionary:
		managed = data["managed"]
	paused = data.get("paused", false) == true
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
		"allowed": allowed, "islands": islands, "extra_addresses": extra_addresses,
		"parents": parents, "managed": managed, "paused": paused, "tls_key": tls_key, "tls_certificate": tls_certificate,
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


# ---------- paired PCs ----------

func allow(device: String, token: PackedByteArray) -> void:
	var before: Dictionary = allowed.get(device, {})
	allowed[device] = {"token": token.hex_encode(), "slot": int(before.get("slot", 0)), "name": str(before.get("name", ""))}
	save()


## Who plays on that PC, so that a grown-up can tell the PCs apart.
func saw(device: String, player: String) -> void:
	if allowed.has(device) and player != "" and str(allowed[device].get("name", "")) != player:
		allowed[device]["name"] = player
		save()


## Unlinks another PC: it cannot visit or manage this one any more, and this one
## does not visit it. Returns false if it was not linked.
func remove_pc(device: String) -> bool:
	var known := allowed.has(device) or parents.has(device) or islands.has(device)
	allowed.erase(device)
	parents.erase(device)
	islands.erase(device)
	save()
	return known


## The secret shared with a PC that may join, or empty if it may not.
func token_for(device: String) -> PackedByteArray:
	return str(allowed.get(device, {}).get("token", "")).hex_decode()


func remember_island(host_id: String, token: PackedByteArray, address: String, port: int, certificate: String) -> void:
	islands[host_id] = {"token": token.hex_encode(), "address": address, "port": port, "certificate": certificate}
	save()


func forget_island(host_id: String) -> void:
	islands.erase(host_id)
	save()


func island_token(host_id: String) -> PackedByteArray:
	return str(islands.get(host_id, {}).get("token", "")).hex_decode()


## The certificate of a PC this one connects to, or "" if it is not known yet.
func certificate_of(host_id: String) -> String:
	for list in [islands, managed]:
		if str(list.get(host_id, {}).get("certificate", "")) != "":
			return list[host_id]["certificate"]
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
		return [key, certificate]
	var crypto := Crypto.new()
	key = crypto.generate_rsa(2048)
	# Many years on both sides, because the clock of an old laptop may be wrong.
	certificate = crypto.generate_self_signed_certificate(key, "CN=" + NetProtocol.TLS_NAME, "20000101000000", "20491231235959")
	tls_key = key.save_to_string()
	tls_certificate = certificate.save_to_string()
	save()
	return [key, certificate]


## Where to look for islands besides asking the whole network.
func known_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for id in islands:
		out.append(str(islands[id].get("address", "")))
	for id in managed:
		out.append(str(managed[id].get("address", "")))
	for a in extra_addresses:
		out.append(str(a))
	return out
