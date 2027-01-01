extends TestCase
## The help picture is a drawing, so it cannot follow the controls by itself.
## If this fails because you changed a key, redraw it (tools/help_picture/).

const KEYS_IN_PICTURE := {
	"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
	"turn_left": KEY_LEFT, "turn_right": KEY_RIGHT, "look_up": KEY_UP, "look_down": KEY_DOWN,
	"jump": KEY_SPACE, "descend": KEY_SHIFT, "toggle_fly": KEY_F,
	"place": KEY_E, "remove": KEY_Q, "undo": KEY_Z,
	"release_mouse": KEY_ESCAPE, "help": KEY_H, "challenges": KEY_R, "look_at_all": KEY_G, "basket": KEY_T, "step_back": KEY_TAB,
}
const MOUSE_IN_PICTURE := {"place": MOUSE_BUTTON_LEFT, "remove": MOUSE_BUTTON_RIGHT}
## The blocks drawn on keys 1 to 9.
const BLOCKS_IN_PICTURE: Array[int] = [
	Blocks.GRASS, Blocks.DIRT, Blocks.STONE, Blocks.SAND, Blocks.PLANKS,
	Blocks.LOG, Blocks.LEAVES, Blocks.BRICK, Blocks.WATER,
]


func before_each() -> void:
	if not InputMap.has_action("help"):
		InputSetup.setup()


func test_picture_matches_the_controls() -> void:
	for action in KEYS_IN_PICTURE:
		var ev := InputEventKey.new()
		ev.keycode = KEYS_IN_PICTURE[action]
		ev.ctrl_pressed = action == "undo"
		assert_true(InputMap.event_is_action(ev, action), "key for " + action)
	for action in MOUSE_IN_PICTURE:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_IN_PICTURE[action]
		assert_true(InputMap.event_is_action(click, action), "mouse button for " + action)


func test_number_keys_match_the_picture_bar() -> void:
	for i in BLOCKS_IN_PICTURE.size():
		assert_eq(Blocks.PALETTE[i], BLOCKS_IN_PICTURE[i], "key %d" % (i + 1))
	assert_eq(Blocks.group_end(0), BLOCKS_IN_PICTURE.size(), "the first group is the one in the picture")


func test_every_block_has_a_key() -> void:
	for g in Blocks.GROUPS.size():
		assert_true(Blocks.group_end(g) - Blocks.GROUPS[g] <= 9, "keys 1 to 9 reach the whole group")
		assert_eq(Blocks.group_of(Blocks.GROUPS[g]), g)
		assert_eq(Blocks.group_of(Blocks.group_end(g) - 1), g)
	assert_eq(Blocks.group_end(Blocks.GROUPS.size() - 1), Blocks.PALETTE.size())


func test_h_only_opens_help() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_H
	for action in InputMap.get_actions():
		# "ui_" actions are Godot's own, for menus and file windows.
		if action != "help" and not action.begins_with("ui_"):
			assert_false(InputMap.event_is_action(ev, action), "H is also " + action)
