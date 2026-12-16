extends SceneTree
## Runs every test in res://tests/test_*.gd and exits with code 1 on failure.
##
## From the Godot editor: open this file and press File > Run (Ctrl+Shift+X).
## From a terminal:  godot --headless --path game -s res://tests/run_tests.gd


func _init() -> void:
	var total := 0
	var failed := 0
	var files := DirAccess.get_files_at("res://tests")
	files.sort()
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")) or f == "test_case.gd":
			continue
		var script: GDScript = load("res://tests/" + f)
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			var t: TestCase = script.new()
			t.before_each()
			t.call(name)
			total += 1
			if t.failures.is_empty():
				print("  ok    %s.%s" % [f.get_basename(), name])
			else:
				failed += 1
				print("  FAIL  %s.%s" % [f.get_basename(), name])
				for msg in t.failures:
					print("          " + msg)
	print("\n%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 else 0)
