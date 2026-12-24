class_name Sharing
extends Node
## Keeps an eye on the other linked PCs: which islands they share right now, with a
## picture and who is there, and whether they can see this PC at all.
##
## It runs quietly all the time, so an island that somebody shares shows up on the
## other PCs by itself. While no island is shared here, a NetHost without an island (the
## "doorman") answers the others, so a new PC can be linked and lists of players
## are compared at any time.

## An island, a PC that shows a code, or what the others can see has changed.
signal changed
## Somebody has just started to share an island.
signal island_shared(id: String)
signal players_changed
## A PC was linked with the code that this PC shows.
signal device_paired

const QUIET_SECONDS := 3.0  # between two questions while playing
const KNOCK_MS := 15000  # a knock counts for this long
const PATIENCE_MS := 8000  # before saying that nobody can see this island
const RETRY_MS := 10000
const STRANGER_MS := 60000

## The whole game, see main.gd.
var main: Node
var store: PairingStore
var finder := IslandFinder.new()
## device id -> {"names", "colors", "picture": Texture2D or null, "rev"}
var cards := {}
## While a page for linking is open, this PC answers although it is not linked yet.
const LINKING: Array[String] = ["link", "grown_ups", "trouble"]
## While one of these pages is open, it looks more often.
const WATCHING: Array[String] = ["main", "islands", "players", "link", "grown_ups", "trouble", "all_pcs"]
var linking := false
var watching := false

var _doorman: NetHost
var _doorman_retry := 0
var _peeks := {}  # device id -> NetGuest that is fetching a card
var _next_try := {}  # device id -> when (milliseconds)
var _asked_lists := {}  # PCs whose list of players was fetched since the page opened
var _to_tell := {}  # PCs that should hear about a change here
var _told := {}  # shared islands that were announced
var _port := 0
var _seen_before := ""
var _since := 0  # sharing since


func _init(p_main: Node, port: int, find_port: int) -> void:
	main = p_main
	store = main.store
	_port = port
	finder.setup(store, find_port)
	finder.changed.connect(_on_found)
	add_child(finder)


func _process(_delta: float) -> void:
	var page: String = main.panel.mode()
	linking = page in LINKING
	_watch(page in WATCHING)
	_keep_doorman()
	if page == "grown_ups" and listener():
		main.panel.set_code(listener().pairing_code, listener().pairing_seconds_left())
	var look: bool = page == "all_pcs" or not main.visiting and (watching or linking or main.host != null or not store.linked_pcs().is_empty())
	finder.ask_seconds = IslandFinder.ASK_SECONDS if watching or linking else QUIET_SECONDS
	finder.want_knocks = main.host != null
	if look:
		finder.start()
	else:
		finder.stop()
		cards.clear()
	_peek_around()
	var now := seen()
	if now != _seen_before:
		_seen_before = now
		changed.emit()


## A page that shows islands was opened or closed.
func _watch(on: bool) -> void:
	if on and not watching:
		finder.hurry()
		_asked_lists.clear()
		_next_try.clear()
	watching = on


# ---------- the doorman ----------

func _keep_doorman(needed := false) -> void:
	var wanted: bool = main.host == null and not main.smoke and (needed or linking or not store.linked_pcs().is_empty() \
		or (_doorman != null and _doorman.pairing_code != ""))
	if not wanted:
		dismiss_doorman()
	elif _doorman == null and Time.get_ticks_msec() >= _doorman_retry:
		var h := NetHost.new()
		h.profiles = main.profiles
		h.updates = main.updates
		if h.start(null, null, store, _port, finder.find_port) != OK:
			h.free()  # the game is open in another window
			_doorman_retry = Time.get_ticks_msec() + 5000
			return
		h.on_order = main.desk.order
		h.players_changed.connect(func(): players_changed.emit())
		h.family_changed.connect(func(): changed.emit())
		h.device_paired.connect(func(): device_paired.emit())
		add_child(h)
		_doorman = h


## Before an island is shared, because both use the same port.
func dismiss_doorman() -> void:
	if _doorman:
		_doorman.stop()
		_doorman.queue_free()
		_doorman = null


## Whoever answers other PCs now, or null.
func answering() -> NetHost:
	return main.host if main.host else _doorman


## The same, and starts to answer if nobody does.
func listener() -> NetHost:
	if main.host == null and _doorman == null:
		_doorman_retry = 0
		_keep_doorman(true)
	return main.host if main.host else _doorman


# ---------- what there is ----------

func _on_found() -> void:
	for id in cards.keys():
		if not finder.found.has(id) or not finder.found[id]["sharing"]:
			cards.erase(id)
	for id in _told.keys():
		if finder.found.has(id) and not finder.found[id]["sharing"]:
			_told.erase(id)
	changed.emit()


## For the pages: [{"id", "players", "paired", "full", "same_version", "names", "colors", "picture"}]
func islands() -> Array:
	var out := []
	for id in finder.found:
		var f: Dictionary = finder.found[id]
		if not f["sharing"]:
			continue
		var card: Dictionary = cards.get(id, {})
		out.append({"id": id, "players": f["players"], "paired": store.is_linked(id),
			"full": f["players"] >= NetProtocol.MAX_PLAYERS, "same_version": f["version"] == NetProtocol.VERSION,
			"names": card.get("names", []), "colors": card.get("colors", PackedInt32Array()), "picture": card.get("picture")})
	out.sort_custom(func(a, b): return a["id"] < b["id"])  # so that they do not jump about
	return out


## PCs that show a code now.
func linking_pcs() -> Array:
	return finder.found.values().filter(func(f): return f["linking"] and f["version"] == NetProtocol.VERSION)


## Can the others see the island of this PC? "closed": it is not shared. "wait": just
## started. "seen": yes. "alone": no other PC is there. "blocked": there is one, but nothing it sends arrives here.
func seen() -> String:
	if main.host == null:
		_since = 0
		return "closed"
	var now := Time.get_ticks_msec()
	if _since == 0:
		_since = now
	if main.host.online_count() > 0 or (main.host.knocked_at > 0 and now - main.host.knocked_at < KNOCK_MS):
		return "seen"
	if now - _since < PATIENCE_MS:
		return "wait"
	if finder.found.values().any(func(f): return f["version"] == NetProtocol.VERSION):
		return "blocked"
	return "alone"


# ---------- telling the others ----------

## Something in the lists changed here that the others should know right away.
func spread() -> void:
	for id in finder.found:
		if store.is_linked(id):
			_to_tell[id] = true


## Pauses, ends or resumes play on a linked PC. Calls back with "ok", or why not: "pin", "pin_wait", "none" (no answer).
func send_order(id: String, action: String, pin: String, answered: Callable) -> void:
	var f: Dictionary = finder.found.get(id, {})
	if f.is_empty() or f["version"] != NetProtocol.VERSION:
		answered.call("none")
		return
	var g := NetGuest.new()
	var heard := [false]
	g.list_only = true
	g.order = [action, pin]
	g.profiles = main.profiles
	g.order_answered.connect(func(answer):
		heard[0] = true
		answered.call(answer))
	g.ended.connect(func(_reason):
		if not heard[0]:
			answered.call("none")
		g.queue_free())
	add_child(g)
	g.join(store, id, f["address"], f["port"])


# ---------- fetching the pictures ----------

## Asks for the picture of each new or changed island, and once for the lists of
## players and PCs while a page is open. A PC that is not linked yet is asked now and
## then too: perhaps a PC that both know has introduced it in the meantime.
func _peek_around() -> void:
	var now := Time.get_ticks_msec()
	for id in _to_tell.keys():
		if not store.is_linked(id):
			_to_tell.erase(id)  # removed in the meantime
	for id in finder.found:
		var f: Dictionary = finder.found[id]
		if _peeks.has(id) or f["version"] != NetProtocol.VERSION or now < _next_try.get(id, 0) or store.family.is_empty() and not store.is_linked(id):
			continue
		var news: bool = f["sharing"] and cards.get(id, {}).get("rev", -1) != f["rev"]
		if news or (watching and not _asked_lists.has(id)) or _to_tell.has(id):
			_peek(id, f)


func _peek(id: String, f: Dictionary) -> void:
	_asked_lists[id] = true
	_to_tell.erase(id)
	_next_try[id] = Time.get_ticks_msec() + 2000
	var g := NetGuest.new()
	_peeks[id] = g
	g.list_only = true
	g.profiles = main.profiles
	g.players_changed.connect(func(): players_changed.emit())
	g.card_received.connect(func(names, colors, picture): _on_card(id, f["rev"], names, colors, picture))
	g.ended.connect(func(reason):
		_peeks.erase(id)
		if reason != "done":
			_next_try[id] = Time.get_ticks_msec() + (RETRY_MS if store.is_linked(id) else STRANGER_MS)
		if reason == "not_paired" and store.is_linked(id):
			store.forget_pc(id)
			changed.emit()
		g.queue_free())
	add_child(g)
	g.join(store, id, f["address"], f["port"])


func _on_card(id: String, rev: int, names: Array, colors: PackedInt32Array, picture: Image) -> void:
	if names.is_empty():
		cards.erase(id)
	else:
		var texture: Texture2D = null
		if picture:
			picture.generate_mipmaps()
			texture = ImageTexture.create_from_image(picture)
		cards[id] = {"names": names, "colors": colors, "picture": texture, "rev": rev}
		if not _told.has(id):
			_told[id] = true
			island_shared.emit(id)
	changed.emit()
