class_name Rewards
extends Node
## Gives points to who is playing on this PC: for challenges, races and just playing.
## What each is worth is in core/points.gd; ProfileService keeps them.
##
## Nothing ever takes points away, except a grown-up who puts them back to zero.

signal prompt(sentence: String)

const STILL_SECONDS := 20.0  # who does nothing for so long is not playing

var view := PointsView.new()

var _main: Node
var _still := 0.0
var _played := 0.0  # seconds of the minute that is going on
var _before := []
var _player := ""


func _init(main: Node) -> void:
	_main = main


## Returns the points for it.
func challenge_done(id: String) -> int:
	return _give(func(me): return _main.profiles.finish_challenge(me, id))


func race_done(won: bool) -> void:
	view.show_gain(_give(func(me): return _main.profiles.earn(me, Points.for_race(won))))


func _give(earn: Callable) -> int:
	var me: String = _main.profiles.current_id
	var cups := Points.cups(_main.profiles.points_of(me))
	var points: int = earn.call(me)
	if points == 0:
		return 0
	_main._share_players()
	var now := Points.cups(_main.profiles.points_of(me))
	if now > cups:  # after the star, the medal or the "+10"
		get_tree().create_timer(3.8).timeout.connect(_show_cup.bind(Points.cup(now)))
	return points


func _show_cup(cup: String) -> void:
	Hud.celebrate(_main.robots if _main.robots.is_open() else _main.hud, PointsView.CUPS[cup])
	prompt.emit("You won a cup!")


## Counts the minutes in which something happens on this PC.
func tick(delta: float) -> void:
	var me: String = _main.profiles.current_id
	view.show_points(_main.profiles.points_of(me))
	if me != _player:
		_player = me
		_played = 0.0
	var p: Player = _main.player
	var now := [p.position, p.yaw, p.pitch]
	_still = 0.0 if now != _before else _still + delta
	_before = now
	if _still > STILL_SECONDS or me == "":
		return
	_played += delta
	if _played >= 60.0:
		_played -= 60.0
		var points := _give(func(id): return _main.profiles.play_minute(id, Time.get_date_string_from_system()))
		if points > 0:
			view.show_gain(points)
