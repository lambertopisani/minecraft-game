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

## Play time is kept this often, and sent to linked PCs this often.
const COUNT_EVERY := 15.0  # seconds
const TELL_EVERY := 120.0
const IDLE_MS := 60000  # who does nothing for so long is not playing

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
## The time, and how far this PC is ahead of UTC. Tests choose their own.
var clock: Callable = PlayHours.now
var zone: Callable = PlayHours.ahead
## The play time of the child who plays here now, see PlayTime and PlayHours.
var _playing := ""
var _played := 0.0  # seconds that are not in their list yet
var _since_told := 0.0
var _rules_when := []  # which choices of a grown-up counted in the last frame
var _left_before := -1.0
var _grace := 0.0  # until then the child here can go on, although the hours are over: the warning
var _last_input := 0  # milliseconds
var _warned := false
var _time_up := false


func _init(p_main: Node) -> void:
	main = p_main


func _ready() -> void:
	page = StopPage.new(main.panel)
	add_child(page)
	page.lock_pressed.connect(func():
		main._ask_pin("resume" if frozen else "more_time")
		show_stop())
	page.home_pressed.connect(func(): main._go_home())
	page.players_pressed.connect(func(): main._show_players())
	if main.store.paused and not main.smoke:  # closing the game does not end the pause
		stopping = "pause"


## True while nobody can play on this PC.
func is_frozen() -> bool:
	return all_stopped() or _time_up


## A pause is for everybody on this island. When only the time of the child here is up, visitors go on.
func all_stopped() -> bool:
	return frozen or (_host_frozen and main.visiting)


# ---------- what a parent sees ----------

## Changes often, so it is small.
func state() -> Dictionary:
	var host: NetHost = main.sharing.answering()
	var pcs := []
	var ids := {}
	for id in main.store.linked_pcs() + main.store.parents.keys():
		ids[id] = true
	for id in ids:
		pcs.append({"id": id, "name": str(main.store.note(id, "name", "")), "parent": main.store.parents.has(id)})
	return {
		"code": host.pairing_code if host else "", "code_left": host.pairing_seconds_left() if host else 0,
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

## Returns ["ok", data], or why it did not happen: "pin", "pin_wait", 
## "six" (which one goes?), "open" (that one is being played on), "gone", "failed".
func perform(pin: String, action: String, args: Dictionary) -> Array:
	var store: PairingStore = main.store
	if not store.check_pin(pin):
		return ["pin_wait" if store.pin_locked() else "pin", {}]
	match action:
		"code":
			var listener: NetHost = main.sharing.listener()
			return ["ok", {"code": listener.open_pairing()}] if listener else ["failed", {}]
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
	var listener: NetHost = main.sharing.answering()
	if listener:
		listener.turn_away(id)
		listener._tell_family()
	main.parent_host.turn_away(id)
	main.sharing.spread()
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

## From a page for all PCs at once, here or on a linked PC. A PC where nobody chose a PIN
## yet does what the family says, because the PIN was already asked for there.
func order(action: String, pin: String) -> String:
	if not action in ["pause", "end", "resume"]:
		return "failed"
	if main.store.has_pin():
		return perform(pin, action, {})[0]
	if action == "resume":
		resume()
	else:
		_begin_stop(action)
	return "ok"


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
	_count_time(delta)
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


# ---------- the play time of each child ----------

func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouse:
		_last_input = Time.get_ticks_msec()


## Seconds the child here can still play, or -1: what ends first, the minutes of today or the hours.
func time_left() -> float:
	var me: String = main.profiles.current_id
	var minutes := float(main.profiles.time_of(me).left(PlayTime.today()))
	if minutes >= 0.0:
		minutes = maxf(0.0, minutes - _played)
	var hours: float = main.profiles.hours_of(me).left(clock.call(), zone.call())
	if hours >= 0.0:
		hours = maxf(hours, _grace - clock.call())
	return maxf(minutes, hours) if minutes < 0.0 or hours < 0.0 else minf(minutes, hours)


## When the child here may play again, in words. "" if the coming week has no such time.
func _again() -> String:
	var me: String = main.profiles.current_id
	var at: float = clock.call()
	var tomorrow := PlayHours.midnight(at, zone.call())
	var used_up: bool = main.profiles.time_of(me).left(PlayTime.today()) == 0
	var start: float = main.profiles.hours_of(me).next_start(float(tomorrow) if used_up else at, zone.call())
	if start < 0.0:
		return ""
	var time := PlayHours.clock(int(fposmod(start + zone.call(), 86400.0)) / 60)
	if start < tomorrow:
		return Words.t("You can play again at %s") % time
	if start == tomorrow:
		return Words.t("You can play again tomorrow")
	if start < tomorrow + 86400:
		return Words.t("You can play again tomorrow at %s") % time
	return Words.t("You can play again on %s at %s") % [HoursPages.day_name(PlayHours.weekday(start, zone.call()), true), time]


func _count_time(delta: float) -> void:
	var me: String = main.profiles.current_id
	if me != _playing:
		_write_time(true)
		_played = 0.0  # less than a second
		_playing = me
		_warned = false
		_grace = 0.0
		_rules_when = _rules()
		_left_before = time_left()
	if main._ready_to_play and me != "" and not is_frozen() and Time.get_ticks_msec() - _last_input < IDLE_MS:
		_played += delta
		_since_told += delta
	elif _since_told > 0.0:
		_write_time(true)  # the child may go on at another PC
	if _played >= COUNT_EVERY:
		_write_time(_since_told >= TELL_EVERY)
	_warn_before_a_new_limit()
	var left := time_left()
	_left_before = left
	if left < 0.0 or left > PlayTime.WARNING:
		_warned = false
	elif left > 0.0 and main._ready_to_play and not _warned:
		_warned = true
		if stopping == "":
			main.voice.say("Two more minutes, then it is time to stop.")
	var up: bool = left == 0.0 and main._ready_to_play and me != "" and not main.smoke
	if up == _time_up:
		return
	_time_up = up
	if up:
		_write_time(true)
		main.driving.get_out()
		main.freeze()
		main.voice.say("Time to stop! Your island is saved.")
	else:
		main._update_pause()


## What is going on here, for the phone page: "playing", "idle" (the game is open, but nobody plays), "paused" or "up".
func doing() -> String:
	if all_stopped():
		return "paused"
	if _time_up:
		return "up"
	return "playing" if main._ready_to_play and Time.get_ticks_msec() - _last_input < IDLE_MS else "idle"


## Whose seconds these are, and how many are not in their list yet.
func counting_for() -> String:
	return _playing


func uncounted() -> int:
	return int(_played)


func _rules() -> Array:
	var hours: PlayHours = main.profiles.hours_of(main.profiles.current_id)
	return [main.profiles.time_of(main.profiles.current_id).limit_when, hours.week_when, hours.now_when]


## A grown-up at another PC may choose a limit without knowing the latest minutes from here, or
## hours that are over already. Whoever could still play gets the whole warning.
func _warn_before_a_new_limit() -> void:
	if _rules() == _rules_when:
		return
	_rules_when = _rules()
	_grace = 0.0
	var left := time_left()
	if _left_before != 0.0 and left >= 0.0 and left < PlayTime.WARNING:
		_grace = clock.call() + PlayTime.WARNING  # only here, or it could undo what a grown-up chooses next
		main.profiles.time_of(main.profiles.current_id).at_least(PlayTime.WARNING + ceili(_played), PlayTime.today())
		main.profiles.save()
		main._share_players()
		main.sharing.spread()


## Keeps the seconds, and tells the linked PCs, in case the child goes on there.
func _write_time(tell_others: bool) -> void:
	var seconds := int(_played)
	_played -= seconds  # the rest of a second counts next time
	if seconds > 0 and _playing != "":
		main.profiles.played(_playing, seconds)
		if main.visiting:
			main._share_players()
	if tell_others and _since_told > 0.0:
		_since_told = 0.0
		main._share_players()
		main.sharing.spread()


## A grown-up typed the PIN and chose how long the child here can go on, from now.
func more_time(minutes: int) -> void:
	main.profiles.leave_time(main.profiles.current_id, minutes * 60, ceili(_played), clock.call(), zone.call())
	main._share_players()
	main.sharing.spread()
	main._close_panel()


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
	if all_stopped() and not typing:
		page.show_frozen(frozen)
	elif all_stopped() or (_time_up and main.panel.is_open()):
		page.hide_all()
	elif _time_up:
		page.show_frozen(true, _again())
	elif stopping != "":
		page.show_clock(_left, stop_seconds)
	elif main.visiting and _host_left >= 0.0:
		page.show_clock(_host_left, STOP_SECONDS)
	elif _warned and main._ready_to_play:
		page.show_clock(time_left(), PlayTime.WARNING)
	else:
		page.hide_all()
