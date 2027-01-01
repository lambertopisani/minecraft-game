class_name TestRunner
extends RefCounted
## Finds and runs every test in res://tests/test_*.gd.
## Used by run_tests.gd (from a terminal) and run_tests.tscn (from the editor).


## Runs all tests, prints a line per test, returns the number that failed. With names of files,
## such as "-- test_play_time test_words", only those.
static func run_all() -> int:
	var only := Array(OS.get_cmdline_user_args()).filter(func(a): return a.begins_with("test_"))
	var total := 0
	var failed := 0
	var files := DirAccess.get_files_at("res://tests")
	files.sort()
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")) or f == "test_case.gd" or f == "test_runner.gd":
			continue
		if not only.is_empty() and not f.get_basename() in only:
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
	return failed
