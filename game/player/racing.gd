class_name Racing
extends Node
## Races on the track: the start for everybody at once, and what each racer sees of it.
##
## Whoever sits in a car can start one, with key 1 (for fun) or 2 (with a winner). The PC that owns the
## island puts all cars that have a driver on the grid and keeps the list of places (core/race.gd).
## Each PC runs the start lights for its own player and measures the time.

signal prompt(sentence: String)

var race := Race.new()  # only used on the PC that owns the island
var view := RaceView.new()
var kind := Race.NONE  # the race that this player drives in
var laps := 3  # of that race
var goal_reached := false

var _main: Node
var _clock := 0.0  # seconds since the lights went on
var _racers := 0
var _place := 0
var _places := PackedFloat32Array()


func _init(main: Node) -> void:
	_main = main
	view.race_pressed.connect(ask)


# ---------- starting ----------

func ask(wanted: int) -> void:
	if not _main.driving.is_on() or kind != Race.NONE:
		return
	if _main.visiting:
		_main.guest.request_race(wanted)
	else:
		start(wanted)


## On the PC that owns the island. The places on the grid are drawn by lot.
func start(wanted: int) -> void:
	var slots: Array = _main.driving.cars.cars.map(func(c): return c["driver"]).filter(func(s): return s != RaceCars.NOBODY)
	slots.shuffle()
	if not race.start(wanted, slots):
		return
	if _main.host:
		_main.host.send_race(wanted, PackedInt32Array(slots))
	on_race(wanted, PackedInt32Array(slots))


## Also what a visitor hears from the other PC. NONE: the race is over.
func on_race(p_kind: int, grid: PackedInt32Array) -> void:
	if p_kind == Race.NONE:
		_over()
		return
	var place := grid.find(_main.driving.slot())
	if place < 0 or not _main.driving.is_on():
		return
	kind = p_kind
	laps = _main.profiles.settings.value("laps")
	goal_reached = false
	_clock = 0.0
	_place = 0
	_racers = grid.size()
	_places = PackedFloat32Array()
	view.hide_end()
	_main.driving.to_grid(place)
	prompt.emit("Ready? When the lights turn green, go!")


## The cars wait for the green light.
func is_waiting() -> bool:
	return kind != Race.NONE and _clock < Race.GO_SECONDS


func tick(delta: float) -> void:
	if not _main.visiting and race.is_on():
		if race.tick(delta, func(slot): return _main.driving.cars.car_of(slot) >= 0):
			if _main.host:
				_main.host.send_places(race.places())
			on_places(race.places())
			if not race.is_on():
				if _main.host:
					_main.host.send_race(Race.NONE, PackedInt32Array())
				_over()
	if kind != Race.NONE:
		_clock += delta
	view.show_lights(kind != Race.NONE and _clock < Race.GO_SECONDS + 1.5, -1 if not is_waiting() else mini(Race.LIGHTS, int(_clock)))
	view.show_start(kind == Race.NONE)


# ---------- the finish ----------

## The car of this player crossed the line. True if that belongs to a race.
func on_lap(done: int) -> bool:
	if kind == Race.NONE or goal_reached:
		return false
	if done >= laps:
		goal_reached = true
		var seconds := _clock - Race.GO_SECONDS
		if _main.visiting:
			_main.guest.send_finish(seconds)
		else:
			race.finish(0, seconds)
	return goal_reached


## Seat number and seconds of everybody who finished so far.
func on_places(places: PackedFloat32Array) -> void:
	_places = places
	if kind == Race.NONE or not goal_reached or _place > 0:
		return
	for i in places.size() / 2:
		if int(places[i * 2]) == _main.driving.slot():
			_place = i + 1
			view.show_medal(kind, _place)
			if kind == Race.WITH_WINNER and _place == 1 and _racers > 1:
				prompt.emit("You won the race!")
			else:
				prompt.emit("You reached the finish! Well done!")
			_main.rewards.race_done(kind == Race.WITH_WINNER and _place == 1 and _racers > 1)


func _over() -> void:
	if kind == Race.NONE:
		return
	var names: Dictionary = _main.player_names()
	var racers := []
	for i in _places.size() / 2:
		var slot := clampi(int(_places[i * 2]), 0, NetProtocol.MAX_PLAYERS - 1)
		racers.append([names.get(slot, ""), _main.color_of(slot), _places[i * 2 + 1]])
	var was := kind
	kind = Race.NONE
	if racers.is_empty():
		return
	if was == Race.FOR_FUN and racers.size() == _racers and _racers > 1:
		prompt.emit("Everybody made it! Hooray!")
	# First the medal of whoever came last, then all together.
	get_tree().create_timer(2.8).timeout.connect(func():
		if kind == Race.NONE and _main.driving.is_on():
			view.show_end(was, racers))


## This player got out of the car.
func leave() -> void:
	kind = Race.NONE
	view.show_lights(false)
	view.hide_end()


## A new island: nobody races.
func reset() -> void:
	leave()
	race = Race.new()
