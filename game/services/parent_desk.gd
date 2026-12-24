class_name ParentDesk
extends Node
## Everything a parent can do to this PC: link and remove PCs, bring back a
## deleted island, copy an island, put points back to zero, and pause or end play.
##
## The pages for grown-ups on this PC and a parent's PC on the home network
## (ParentHost) both come in through perform(), so the rules are the same: every
## action needs the PIN of this PC.

## Children get this long to finish what they are doing.
const STOP_SECONDS := 120.0

## The whole game, see main.gd. This class only calls it; it has no state of its own.
var main: Node
var page: StopPage
var stop_seconds := STOP_SECONDS
## What a grown-up asked for: "", "pause" or "end".
var stopping := ""
## The countdown is over and this PC is paused.
var frozen := false
## The same for the island that is being visited: seconds left (-1: none), and paused.
var _host_left := -1.0
var _host_frozen := false
var _left := 0.0


func _init(p_main: Node) -> void:
	main = p_main


func _ready() -> void:
	page = StopPage.new(main.panel)
	add_child(page)
	page.lock_pressed.connect(func():
		main._ask_pin("resume")
		show_stop())
	page.home_pressed.connect(func(): main._go_home())
	if main.store.paused and not main.smoke:  # closing the game does not end the pause
		stopping = "pause"


## True while nobody can play on this PC.
func is_frozen() -> bool:
	return frozen or (_host_frozen and main.visiting)


# ---------- what a parent sees ----------

## Changes often, so it is small.
func state() -> Dictionary:
	var host: NetHost = main.host
	var pcs := []
	var ids := {}
	for id in main.store.allowed.keys() + main.store.parents.keys() + main.store.islands.keys():
		ids[id] = true
	for id in ids:
		pcs.append({"id": id, "name": str(main.store.allowed.get(id, {}).get("name", "")), "parent": main.store.parents.has(id)})
	return {
		"open": host != null or _can_open(), "code": host.pairing_code if host else "", "code_left": host.pairing_seconds_left() if host else 0,
		"stopping": stopping, "left": ceili(_left), "frozen": frozen, "pcs": pcs,
	}


## The islands of this PC and the deleted ones, with small pictures, and the players with their points.
func islands() -> Dictionary:
	var saves: SaveService = main.saves
	var here := []
	for one in saves.list_islands():
		if one["name"] != main.SMOKE_WORLD:
			here.append({"name": one["name"], "maker": main.profiles.name_of(one["made_by"]),
				"open": one["name"] == main.world_name, "picture": saves.small_picture(saves.world_dir(one["name"]))})
	var bin := []
	var now := Time.get_unix_time_from_system()
	for one in saves.list_recycled():
		var days := SaveService.RECYCLE_DAYS - int((now - one["deleted"]) / 86400.0)
		bin.append({"folder": one["folder"], "maker": main.profiles.name_of(saves.recycled_maker(one["folder"])),
			"days": clampi(days, 0, SaveService.RECYCLE_DAYS), "deleted": one["deleted"],
			"picture": saves.small_picture(saves.recycle_dir() + one["folder"] + "/")})
	bin.sort_custom(func(a, b): return a["deleted"] > b["deleted"])
	var profiles: ProfileService = main.profiles
	return {"here": here, "bin": bin, "players": profiles.players.map(func(p):
		return {"id": p["id"], "name": p["name"], "picture": p["picture"], "points": profiles.points_of(p["id"]), "stars": p["earned"].size()})}


# ---------- what a parent does ----------

## Returns ["ok", data], or why it did not happen: "pin", "pin_wait", "no_island",
## "six" (which one goes?), "open" (that one is being played on), "gone", "failed".
func perform(pin: String, action: String, args: Dictionary) -> Array:
	var store: PairingStore = main.store
	if not store.check_pin(pin):
		return ["pin_wait" if store.pin_locked() else "pin", {}]
	match action:
		"code":
			if main.host == null and not (_can_open() and main._open_door()):
				return ["no_island", {}]
			return ["ok", {"code": main.host.open_pairing()}]
		"remove_pc":
			return [_remove_pc(str(args.get("id", ""))), {}]
		"restore":
			return [_restore(str(args.get("folder", "")), str(args.get("instead", ""))), {}]
		"copy":
			return _copy(str(args.get("name", "")))
		"zero":
			return [_back_to_zero(str(args.get("id", ""))), {}]
		"pause", "end":
			_begin_stop(action)
			return ["ok", {}]
		"resume":
			resume()
			return ["ok", {}]
	return ["failed", {}]


## The island is only closed to visitors, so a grown-up can open its door.
func _can_open() -> bool:
	return main.home_open and main._ready_to_play


## id "" means everybody.
func _back_to_zero(id: String) -> String:
	var ids: Array = main.profiles.players.map(func(p): return p["id"]).filter(func(one): return id == "" or one == id)
	if ids.is_empty():
		return "gone"
	main.profiles.back_to_zero(ids)
	main._share_players()
	return "ok"


func _remove_pc(id: String) -> String:
	if not main.store.remove_pc(id):
		return "gone"
	if main.host:
		main.host.turn_away(id)
	main.parent_host.turn_away(id)
	return "ok"


func _restore(folder: String, instead: String) -> String:
	var saves: SaveService = main.saves
	if not saves.list_recycled().any(func(one): return one["folder"] == folder):
		return "gone"
	var here := islands_here()
	var err := OK
	if here.size() < SaveService.MAX_ISLANDS:
		err = saves.restore_recycled(folder)
	elif instead == "":
		return "six"
	elif instead == main.world_name:
		return "open"
	elif not here.has(instead):
		return "gone"
	else:
		err = saves.trade_recycled(folder, instead)
	if main.panel.mode() in ["islands", "which_goes", "really"]:
		main._show_islands()  # a child is looking at the list that just changed
	return "ok" if err == OK else "failed"


func islands_here() -> Array:
	return Array(main.saves.list_islands()).map(func(one): return one["name"]).filter(func(n): return n != main.SMOKE_WORLD)


func _copy(island: String) -> Array:
	if not islands_here().has(island):
		return ["gone", {}]
	if main.home_open and island == main.world_name:
		main.save_now()
	var bytes: PackedByteArray = main.saves.pack_world(island)
	return ["failed" if bytes.is_empty() else "ok", {"name": island, "zip": bytes}]


# ---------- pausing and ending play ----------

func _begin_stop(kind: String) -> void:
	if frozen:
		if kind == "end":
			_finish_stop(kind)
		return
	if stopping == "":
		_left = stop_seconds
		main.voice.say("Two more minutes, then it is time to stop.")
	stopping = kind
	_tell()


## Everybody can go on playing.
func resume() -> void:
	var was_frozen := frozen
	stopping = ""
	frozen = false
	_left = 0.0
	if main.store.paused:
		main.store.paused = false
		main.store.save()
	_tell()
	if was_frozen:
		if main.panel.mode() == "pin":
			main._close_panel() if main._ready_to_play else main._show_players()
		main._update_pause()


func _process(delta: float) -> void:
	if stopping != "" and not frozen:
		_left -= delta
		# Not in the middle of opening an island.
		if _left <= 0.0 and main._menu_ready and (main._ready_to_play or main.panel.is_open()):
			_finish_stop(stopping)
	if _host_left > 0.0:
		_host_left -= delta
	if not main.visiting:
		_host_left = -1.0
		_host_frozen = false
	show_stop()


func _finish_stop(kind: String) -> void:
	if kind == "end":
		main._save_and_quit()
		return
	frozen = true
	main.freeze()
	main.store.paused = true
	main.store.save()
	main.voice.say("Time to stop! Your island is saved.")
	_tell()


## Everybody who is visiting this island sees the same clock and picture.
func _tell() -> void:
	if main.host:
		tell(main.host)
	show_stop()


func tell(host: NetHost) -> void:
	host.tell_stop(ceili(_left) if stopping != "" else -1, frozen)


## The island being visited is about to pause, or has.
func on_host_stop(seconds: int, paused: bool) -> void:
	var before := _host_frozen
	if seconds >= 0 and _host_left < 0.0 and not paused:
		main.voice.say("Two more minutes, then it is time to stop.")
	_host_left = seconds
	_host_frozen = paused
	if paused and not before:
		main.freeze()
	elif before and not paused:
		main._update_pause()
	show_stop()


func show_stop() -> void:
	var typing: bool = frozen and main.panel.is_open() and main.panel.mode() == "pin"
	if is_frozen() and not typing:
		page.show_frozen(frozen)
	elif is_frozen():
		page.hide_all()
	elif stopping != "":
		page.show_clock(_left, stop_seconds)
	elif main.visiting and _host_left >= 0.0:
		page.show_clock(_host_left, STOP_SECONDS)
	else:
		page.hide_all()
