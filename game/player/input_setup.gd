class_name InputSetup
extends RefCounted
## Defines the controls in code (instead of project settings), so every key is
## listed in one readable place.
##
##   Move ........ W A S D
##   Turn / look . arrow keys, or the mouse once the game has the mouse
##   Jump ........ Space (in water: swim up)
##   Fly on/off .. F        Fly up / down: Space / Shift
##   Place block . left click, or E
##   Remove block  right click, or Q
##   Pick block .. 1-9, or mouse wheel
##   Undo ........ Ctrl+Z, or the Undo button
##   Let go of the mouse: Esc
##   Help picture  H, or the Help button
##   Play together P, or the friends button
##   Challenges .. R, or the star button
##   Basket ...... T, or the basket button
##   See it all ... G: what is being built, slowly turning
##   Step back .... Tab: the camera goes behind the child, and back
##   Race car .... point at it and click or E to get in, drive with the arrow keys or
##                 W A S D, Space to stop and get out, 1 or 2 for a race (shown on screen while driving)
##   Emotes ...... X C V B N (shown on screen while playing together)
##
## The help picture (ui/help/help_picture.png) shows these keys. If you change
## one, redraw the picture too: see tools/help_picture/.


const EMOTE_KEYS: Array[Key] = [KEY_X, KEY_C, KEY_V, KEY_B, KEY_N]


static func setup() -> void:
	_keys("move_forward", [KEY_W])
	_keys("move_back", [KEY_S])
	_keys("move_left", [KEY_A])
	_keys("move_right", [KEY_D])
	_keys("turn_left", [KEY_LEFT])
	_keys("turn_right", [KEY_RIGHT])
	_keys("look_up", [KEY_UP])
	_keys("look_down", [KEY_DOWN])
	_keys("jump", [KEY_SPACE])
	_keys("descend", [KEY_SHIFT])
	_keys("toggle_fly", [KEY_F])
	_keys("place", [KEY_E])
	_keys("remove", [KEY_Q])
	_keys("release_mouse", [KEY_ESCAPE])
	_keys("toggle_fps", [KEY_F3])
	_keys("help", [KEY_H])
	_keys("together", [KEY_P])
	_keys("challenges", [KEY_R])
	_keys("look_at_all", [KEY_G])
	_keys("step_back", [KEY_TAB])
	_keys("basket", [KEY_T])
	for i in EMOTE_KEYS.size():
		_keys("emote_%d" % i, [EMOTE_KEYS[i]])
	_mouse("place", MOUSE_BUTTON_LEFT)
	_mouse("remove", MOUSE_BUTTON_RIGHT)
	_add("undo")
	var undo := InputEventKey.new()
	undo.keycode = KEY_Z
	undo.ctrl_pressed = true
	InputMap.action_add_event("undo", undo)


static func _add(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)


static func _keys(action: String, keys: Array) -> void:
	_add(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.keycode = k
		InputMap.action_add_event(action, ev)


static func _mouse(action: String, button: MouseButton) -> void:
	_add(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
