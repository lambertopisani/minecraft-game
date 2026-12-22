class_name SecurityStore
extends RefCounted
## Remembers who is allowed to play together, and the parent PIN.
##
## Stored in user://security.json on each PC:
##   device_id      this PC's random id (made once)
##   approved       (on a host) devices a parent paired: id -> secret key
##   known_hosts    (on a guest) hosts it paired with: id -> {key, address, name}
##   pin            the parent PIN, stored only as a salted hash
##   allow_joining  whether this PC lets others join its island (off by default)
##
## Pairing: a parent opens the parent menu on the host and gets a 6-digit code
## that works for 2 minutes and 5 tries. They type it on the other PC once.
## After that the two PCs share a secret key and reconnect on their own.

const PAIRING_SECONDS := 120.0
const PAIRING_ATTEMPTS := 5
const PIN_ROUNDS := 20000

var path: String
var device_id := ""
var approved := {}
var known_hosts := {}
var pin_hash := ""
var pin_salt := ""
var allow_joining := false
var host_name := "Home"

var pairing_code := ""
var _pairing_expires := 0.0
var _pairing_attempts_left := 0
## Injected clock (seconds) so tests can move time forward.
var clock: Callable = func(): return Time.get_ticks_msec() / 1000.0


func _init(p_path: String = "user://security.json") -> void:
	path = p_path
	load_file()
	if device_id == "":
		device_id = NetProtocol.random_bytes(16).hex_encode()
		save()


func load_file() -> void:
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		return
	device_id = str(data.get("device_id", ""))
	approved = data.get("approved", {})
	known_hosts = data.get("known_hosts", {})
	pin_hash = str(data.get("pin_hash", ""))
	pin_salt = str(data.get("pin_salt", ""))
	allow_joining = bool(data.get("allow_joining", false))
	host_name = str(data.get("host_name", "Home"))


func save() -> void:
	var data := {
		"device_id": device_id, "approved": approved, "known_hosts": known_hosts,
		"pin_hash": pin_hash, "pin_salt": pin_salt, "allow_joining": allow_joining,
		"host_name": host_name,
	}
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Cannot save security settings: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(tmp, path)


# ---------- parent PIN ----------

func has_pin() -> bool:
	return pin_hash != ""


func set_pin(pin: String) -> bool:
	if pin.length() < 4 or pin.length() > 6 or not pin.is_valid_int():
		return false
	pin_salt = NetProtocol.random_bytes(16).hex_encode()
	pin_hash = _hash_pin(pin, pin_salt)
	save()
	return true


func check_pin(pin: String) -> bool:
	return has_pin() and NetProtocol.same_bytes(_hash_pin(pin, pin_salt).to_utf8_buffer(), pin_hash.to_utf8_buffer())


func _hash_pin(pin: String, salt: String) -> String:
	var digest := (salt + pin).to_utf8_buffer()
	for i in PIN_ROUNDS:  # deliberately slow, so guessing all PINs takes long
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(digest)
		digest = ctx.finish()
	return digest.hex_encode()


# ---------- pairing (host side) ----------

## Starts a new 6-digit pairing code and returns it.
func start_pairing() -> String:
	var n := 0
	for b in NetProtocol.random_bytes(4):
		n = (n << 8) | b
	pairing_code = "%06d" % (n % 1000000)
	_pairing_expires = clock.call() + PAIRING_SECONDS
	_pairing_attempts_left = PAIRING_ATTEMPTS
	return pairing_code


func pairing_active() -> bool:
	return pairing_code != "" and clock.call() < _pairing_expires and _pairing_attempts_left > 0


func pairing_seconds_left() -> int:
	return maxi(0, int(_pairing_expires - clock.call())) if pairing_active() else 0


func stop_pairing() -> void:
	pairing_code = ""


## Checks a guest's proof that it knows the pairing code. On success the guest
## is approved and its new secret key is returned; on failure, "".
func try_pair(guest_id: String, challenge: PackedByteArray, proof: PackedByteArray) -> String:
	if not pairing_active() or guest_id.length() != 32:
		return ""
	_pairing_attempts_left -= 1
	var expected := NetProtocol.hmac(pairing_code.to_utf8_buffer(), challenge)
	if not NetProtocol.same_bytes(expected, proof):
		return ""
	var key := NetProtocol.random_bytes(32).hex_encode()
	approved[guest_id] = key
	stop_pairing()  # one code pairs one device
	save()
	return key


## Checks a returning guest's proof made with its secret key.
func verify_guest(guest_id: String, challenge: PackedByteArray, proof: PackedByteArray) -> bool:
	if not approved.has(guest_id):
		return false
	var key: PackedByteArray = str(approved[guest_id]).hex_decode()
	return NetProtocol.same_bytes(NetProtocol.hmac(key, challenge), proof)


func revoke(guest_id: String) -> void:
	approved.erase(guest_id)
	save()


# ---------- known hosts (guest side) ----------

func remember_host(host_id: String, key: String, address: String, name: String) -> void:
	known_hosts[host_id] = {"key": key, "address": address, "name": name}
	save()


func host_key(host_id: String) -> PackedByteArray:
	if not known_hosts.has(host_id):
		return PackedByteArray()
	return str(known_hosts[host_id].get("key", "")).hex_decode()


func update_host_address(host_id: String, address: String) -> void:
	if known_hosts.has(host_id) and known_hosts[host_id].get("address", "") != address:
		known_hosts[host_id]["address"] = address
		save()
