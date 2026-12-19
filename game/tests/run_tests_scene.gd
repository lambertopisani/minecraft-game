extends Node
## Runs the tests from the Godot editor: open tests/run_tests.tscn and press
## F6 (Run Current Scene). Results appear in the Output panel at the bottom,
## and in the window that opens.


func _ready() -> void:
	var failed := TestRunner.run_all()
	var label := Label.new()
	label.text = "All tests passed" if failed == 0 else "%d test(s) FAILED - see the Output panel" % failed
	label.add_theme_font_size_override("font_size", 40)
	label.position = Vector2(40, 40)
	label.add_theme_color_override("font_color", Color("2a9d4b") if failed == 0 else Color("d62828"))
	add_child(label)
