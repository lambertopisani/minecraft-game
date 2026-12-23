extends SceneTree
## Runs the tests from a terminal and exits with code 1 on failure:
##   godot --headless --path game -s res://tests/run_tests.gd
## In the Godot editor, open tests/run_tests.tscn and press F6 instead.


func _initialize() -> void:
	quit(1 if TestRunner.run_all() > 0 else 0)
