class_name Collecting
extends Node3D
## Collecting things to build with, for the child who plays on this PC.
##
## The basket button (or T) switches between two ways to play, at any time and on
## any island: with every block, as many as you like, or with only what is in your
## basket. Each child chooses for themselves, also when several share an island.
##
## Nothing about it goes over the network. The PC that owns the island only sees
## the same blocks being placed and taken away as always; this PC counts them.
##
## While a challenge is open the basket rests, because a model or a
## painting needs its own blocks.

signal prompt(sentence: String)
## Another block has to be in the hand. quietly: something is being said already.
signal choose(index: int, quietly: bool)

const REMIND_MS := 5000

var baskets: BasketService
var basket := Basket.new()
var on := false  # this child collects
var active := false  # and no challenge is open
var field: FindField
var view: BasketView

var _player := ""
var _resting := false
var _everybody: Callable  # ids of all players
var _reminded := -REMIND_MS


func _init(service: BasketService, hud: Hud, everybody: Callable) -> void:
	baskets = service
	_everybody = everybody
	field = FindField.new()
	field.visible = false
	add_child(field)
	view = BasketView.new(hud)
	hud.add_child(view)
	view.pressed.connect(toggle)


## `owner`: the PC that this island belongs to, so everybody on it sees the same flowers.
func show_island(world: VoxelWorld, owner: String) -> void:
	basket.leave_island()
	field.show_island(world, hash(owner))


func toggle() -> void:
	if _resting:
		return
	on = not on
	save()
	if on:
		prompt.emit("Fill your basket! Pick flowers, chop trees and dig for stone.")
	else:
		prompt.emit("Now you have all the blocks!")


## Every frame while playing. resting: a challenge is open. selected: place in Blocks.PALETTE.
func tick(delta: float, player: String, resting: bool, selected: int, at: Vector3) -> void:
	_resting = resting
	if player != _player:
		basket.leave_island()
		save()
		_player = player
		basket = baskets.basket_of(player)
		on = baskets.is_on(player)
		_show()
	if active != (on and not resting):
		active = on and not resting
		field.visible = active
		_show()
	view.show_button(on, not resting)
	if basket.tidy(Time.get_ticks_msec()):
		_show()
	if not active:
		view.show_source(-1)
		return
	field.follow(at, delta)
	if allowed(selected) != selected:
		choose.emit(allowed(selected, 1), true)
		return
	var block := Blocks.PALETTE[selected]
	view.show_source(block if basket.count(block) == 0 else -1)


func save() -> void:
	if _player != "":
		baskets.keep(_player, on, basket, _everybody.call())


func _show() -> void:
	view.show_basket(basket if active else null)


## Which place in the bar to choose instead of this one: the same, the next one in the
## direction of `step`, or -1 if this block is never in a basket.
func allowed(index: int, step := 0) -> int:
	index = posmod(index, Blocks.PALETTE.size())
	while active and not Basket.holds(Blocks.PALETTE[index]):
		if step == 0:
			return -1
		index = posmod(index + step, Blocks.PALETTE.size())
	return index


func can_place(block: int) -> bool:
	return not active or basket.count(block) > 0


## Call before asking to place a block. False if the basket has none.
func place(pos: Vector3i, block: int, fits: bool) -> bool:
	if not active:
		return true
	if basket.count(block) == 0:
		view.shake_card()
		if Time.get_ticks_msec() - _reminded > REMIND_MS:
			_reminded = Time.get_ticks_msec()
			prompt.emit("Those are used up. Go and find more!")
		return false
	if not fits or not basket.ask_place(pos, block, Time.get_ticks_msec()):
		return false
	_show()
	return true


func remove(pos: Vector3i) -> void:
	if active:
		basket.ask_remove(pos, Time.get_ticks_msec())


func undo() -> void:
	basket.ask_undo(Time.get_ticks_msec())


func on_block(pos: Vector3i, old: int, new_id: int, selected: int) -> void:
	_got(basket.on_block(pos, old, new_id), selected)


func pick(index: int, selected: int) -> void:
	var block := field.pick(index)
	basket.add(block, Finds.GIVES)
	_got([block, Finds.GIVES], selected)


## Something new goes straight into an empty hand.
func _got(what: Array, selected: int) -> void:
	if active:
		_show()
	if what.is_empty():
		return
	view.show_got(what[0], what[1])
	if active and basket.count(Blocks.PALETTE[selected]) == 0:
		choose.emit(Blocks.PALETTE.find(what[0]), false)
