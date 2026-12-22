class_name PairingStore
extends RefCounted
## What this PC remembers about shared play, in %APPDATA%\KidsBlocks\together.json:
## its own random id, the grown-up PIN (scrambled), which PCs may join, and
## which islands it has joined before. No names and nothing about the children.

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
## PCs allowed to join this one: device id -> {"token": hex, "slot": int}
var allowed := {}
## Islands this PC may join: device id -> {"token": hex, "address": String, "port": int}
var islands := {}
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
	allowed[device] = {"token": token.hex_encode(), "slot": int(allowed.get(device, {}).get("slot", 0))}
	save()


## The secret shared with a PC that may join, or empty if it may not.
func token_for(device: String) -> PackedByteArray:
	return str(allowed.get(device, {}).get("token", "")).hex_decode()


func remember_island(host_id: String, token: PackedByteArray, address: String, port: int) -> void:
	islands[host_id] = {"token": token.hex_encode(), "address": address, "port": port}
	save()


func forget_island(host_id: String) -> void:
	islands.erase(host_id)
	save()


func island_token(host_id: String) -> PackedByteArray:
	return str(islands.get(host_id, {}).get("token", "")).hex_decode()


## Where to look for islands besides asking the whole network.
func known_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for id in islands:
		out.append(str(islands[id].get("address", "")))
	for a in extra_addresses:
		out.append(str(a))
	return out
