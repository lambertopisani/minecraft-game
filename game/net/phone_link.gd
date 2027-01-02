class_name PhoneLink
extends Node
## Tells the phone page on the NAS (see the folder nas in the repository) what the children
## played today, every few seconds while the game is open. Nothing runs when it is closed.
##
##   this PC  --- POST /report, signed with the key of the family --->  NAS  <---  phone
##            <-- answer, signed ------------------------------------
##
## A grown-up links one PC with the code on the phone page. Address and key then travel to the
## linked PCs with the settings of the game (GameSettings.phone). If the NAS is off, nothing in
## the game changes; it only tries again less often.
##
## This is HTTP inside the home: what is sent can be read by who listens on the Wi-Fi, but not
## changed or made up without the key. Like everything here it never leaves the home network.

signal changed

const PORT := 24685
const EVERY := 5.0  # seconds
const EVERY_LOST := 15.0
const PATIENCE := 5.0
const MOST := 65536  # bytes of an answer

var every := EVERY  # tests are in more of a hurry
var every_lost := EVERY_LOST
## When the NAS last answered (seconds since 1970, 0: not since the game was opened).
var answered_at := 0
## "": nothing known yet, "ok", "lost": no answer, "stranger": the NAS does not know the key any more.
var state := ""

var main: Node
var _wait := 1.0
## What is being asked now: {"host", "port", "path", "headers", "body", "then", "since", "lookup", "http", "answer"}
var _ask := {}


func _init(p_main: Node) -> void:
	main = p_main


func _exit_tree() -> void:
	_drop()


## "192.168.1.20", "http://my-nas:8080/" -> ["192.168.1.20", 24685], ["my-nas", 8080]. [] if it cannot be one.
static func read_address(text: String) -> Array:
	var t := text.strip_edges().trim_prefix("http://").get_slice("/", 0)
	var port := PORT
	if t.contains(":"):
		if t.count(":") > 1 or not t.get_slice(":", 1).is_valid_int():
			return []
		port = int(t.get_slice(":", 1))
		t = t.get_slice(":", 0)
	var fits := RegEx.create_from_string("^[A-Za-z0-9_]([A-Za-z0-9_.-]{0,99})$").search(t) != null
	return [t, port] if fits and port > 0 and port < 65536 else []


func is_linked() -> bool:
	return main.profiles.settings.phone[0] != ""


## Asks for the key with the code on the phone page. Calls back with "ok", "code", "lost" or "address".
func link(address: String, code: String, done: Callable) -> void:
	var at := read_address(address)
	if at.is_empty():
		done.call("address")
		return
	_drop()
	_start(at, "/link", JSON.stringify({"v": 1, "code": code}), "", func(status: int, answer, _sign, _raw):
		var key: String = str(answer.get("key", "")) if answer is Dictionary else ""
		if status == 200 and GameSettings.is_phone_key(key):
			_choose("%s:%d" % at, key)
			done.call("ok")
		else:
			done.call("code" if status == 403 else "lost"))


## Stops reporting, here and on the linked PCs.
func unlink() -> void:
	_drop()
	_choose("", "")


func _choose(address: String, key: String) -> void:
	main.profiles.settings.choose_phone(address, key)
	main.profiles.save()
	main._share_players()
	main.sharing.spread()
	_wait = 0.0
	_set_state("")


func _set_state(now: String) -> void:
	if now == "ok":
		answered_at = int(Time.get_unix_time_from_system())
	if state != now:
		state = now
		changed.emit()


func _process(delta: float) -> void:
	if not _ask.is_empty():
		_go_on()
		return
	_wait -= delta
	if _wait > 0.0 or not is_linked() or main.smoke:
		return
	_wait = every
	_report()


func _report() -> void:
	var phone: Array = main.profiles.settings.phone.duplicate()
	var at := read_address(phone[0])
	if at.is_empty():
		return
	var body := JSON.stringify(what_to_say())
	var sign := _sign(phone[1], "report", body.to_utf8_buffer())
	_start(at, "/report", body, sign, func(status: int, answer, answer_sign: String, raw: PackedByteArray):
		if main.profiles.settings.phone != phone:
			return  # chosen anew in the meantime
		if status == 200 and answer is Dictionary and answer_sign == _sign(phone[1], "answer " + sign, raw):
			_set_state("ok")
			return
		_wait = every_lost
		_set_state("stranger" if status == 403 else "lost"))


static func _sign(key: String, what: String, bytes: PackedByteArray) -> String:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key.hex_decode(), (what + "\n").to_utf8_buffer() + bytes).hex_encode()


## The whole report. The program on the NAS may be older or newer: only add to this, never change what is there.
func what_to_say() -> Dictionary:
	var profiles: ProfileService = main.profiles
	var desk: ParentDesk = main.desk
	var colors := profiles.colors()
	var players := []
	for p in profiles.players:
		var id: String = p["id"]
		var time := profiles.time_of(id).to_array()
		if id == desk.counting_for():  # with the seconds that are not in the list yet
			var now := PlayTime.new()
			now.merge(time, PlayTime.today())
			now.played(profiles.pc, desk.uncounted(), PlayTime.today())
			time = now.to_array()
		players.append({"id": id, "name": p["name"], "changed": p["changed"], "color": "#" + NetProtocol.COLORS[colors[id]].to_html(false),
			"time": time, "hours": profiles.hours_of(id).to_array()})
	return {"v": 1, "build": main.updates.build, "pc": profiles.pc, "now": int(Time.get_unix_time_from_system()), "zone": PlayHours.ahead(),
		"child": profiles.current_id if main._ready_to_play else "", "state": desk.doing(), "players": players, "removed": profiles.removed.duplicate()}


# ---------- one question at a time, a little in each frame ----------

func _start(at: Array, path: String, body: String, sign: String, then: Callable) -> void:
	var headers := PackedStringArray(["Content-Type: application/json", "X-Block-Island: 1"])
	if sign != "":
		headers.append("X-Sign: " + sign)
	_ask = {"host": at[0], "port": at[1], "path": path, "headers": headers, "body": body.to_utf8_buffer(), "then": then,
		"since": Time.get_ticks_msec(), "lookup": -1, "http": null, "answer": PackedByteArray()}
	if not at[0].is_valid_ip_address():
		_ask["lookup"] = IP.resolve_hostname_queue_item(at[0], IP.TYPE_IPV4)


func _drop() -> void:
	if _ask.get("lookup", -1) >= 0:
		IP.erase_resolve_item(_ask["lookup"])
	if _ask.get("http"):
		_ask["http"].close()
	_ask = {}


## Status 0: no answer.
func _end(status := 0) -> void:
	var then: Callable = _ask["then"]
	var raw: PackedByteArray = _ask["answer"]
	var sign := ""
	if status > 0:
		var headers: Dictionary = _ask["http"].get_response_headers_as_dictionary()
		for name in headers:
			if name.to_lower() == "x-sign":
				sign = str(headers[name])
	_drop()
	var json := JSON.new()
	then.call(status, json.data if json.parse(raw.get_string_from_utf8()) == OK else null, sign, raw)


func _go_on() -> void:
	if Time.get_ticks_msec() - _ask["since"] > PATIENCE * 1000.0:
		_end()
		return
	if _ask["http"] == null:
		var address: String = _ask["host"]
		if _ask["lookup"] >= 0:
			match IP.get_resolve_item_status(_ask["lookup"]):
				IP.RESOLVER_STATUS_WAITING:
					return
				IP.RESOLVER_STATUS_DONE:
					address = IP.get_resolve_item_address(_ask["lookup"])
				_:
					address = ""
		var http := HTTPClient.new()
		if not NetProtocol.is_home_address(address) or http.connect_to_host(address, _ask["port"]) != OK:
			_end()
			return
		_ask["http"] = http
	var http: HTTPClient = _ask["http"]
	http.poll()
	match http.get_status():
		HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_REQUESTING, HTTPClient.STATUS_RESOLVING:
			pass
		HTTPClient.STATUS_CONNECTED:
			if http.has_response():
				_end(http.get_response_code())  # an answer without anything in it, or all of it has arrived
			elif http.request_raw(HTTPClient.METHOD_POST, _ask["path"], _ask["headers"], _ask["body"]) != OK:
				_end()
		HTTPClient.STATUS_BODY:
			_ask["answer"].append_array(http.read_response_body_chunk())
			if _ask["answer"].size() > MOST:
				_ask["answer"] = PackedByteArray()
				_end()
			elif http.get_status() != HTTPClient.STATUS_BODY:
				_end(http.get_response_code())
		_:
			_end()
