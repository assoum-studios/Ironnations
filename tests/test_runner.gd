extends Node
## Runs every tests/test_*.gd file and exits with code 0 (all pass) or 1.
## Run headless:  godot --headless --path . tests/test_runner.tscn
## Optional filter: -- --only=test_map

const TEST_DIR := "res://tests/"


func _ready() -> void:
	# Deferred so autoloads and the tree are fully ready.
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	var files := DirAccess.get_files_at(TEST_DIR)
	var total_checks := 0
	var total_tests := 0
	var all_failures: PackedStringArray = []
	var t0 := Time.get_ticks_msec()
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")) or f == "test_runner.gd" or f == "test_case.gd":
			continue
		if only != "" and not f.begins_with(only):
			continue
		var script: GDScript = load(TEST_DIR + f)
		if script == null or not script.can_instantiate():
			all_failures.append(f + ": script failed to load or compile")
			print("%-28s LOAD FAILED" % f)
			continue
		var tc: TestCase = script.new()
		tc.runner = self
		for m in tc.get_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			tc.set_current(f.get_basename() + "." + name)
			tc.call(name)
			total_tests += 1
		await get_tree().process_frame
		total_checks += tc.checks
		all_failures.append_array(tc.failures)
		print("%-28s %4d checks  %s" % [f, tc.checks, "OK" if tc.failures.is_empty() else "%d FAILED" % tc.failures.size()])
	var ms := Time.get_ticks_msec() - t0
	print("")
	for fl in all_failures:
		print("FAIL  ", fl)
	print("TESTS: %d tests, %d checks, %d failures (%d ms)" % [total_tests, total_checks, all_failures.size(), ms])
	get_tree().quit(0 if all_failures.is_empty() else 1)
