extends SceneTree
## Run with: godot --headless --path . --script tests/run_tests.gd
## Names after `--` limit the run to test files containing any of them, as in
## `... --script tests/run_tests.gd -- events save`.
##
## Runs every `test_*` method of every tests/test_*.gd file. A test fails when a
## check fails, when it makes no checks, or when the engine reports an error
## while it runs (a script error would otherwise only abort the test silently).

const DIRECTORY := "res://tests"


class ErrorCounter extends Logger:
	var count := 0

	func _log_error(
		_function: String, _file: String, _line: int, _code: String, _rationale: String,
		_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]
	) -> void:
		if error_type != ERROR_TYPE_WARNING:
			count += 1


func _initialize() -> void:
	_run()


func _run() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var tests := 0
	var checks := 0
	var failed: Array[String] = []
	var files := Array(DirAccess.get_files_at(DIRECTORY))
	files.sort()
	var wanted := OS.get_cmdline_user_args()
	if not wanted.is_empty():
		files = files.filter(func(file: String) -> bool:
			return Array(wanted).any(func(part: String) -> bool: return file.contains(part))
		)
	for file: String in files:
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var script: GDScript = load(DIRECTORY.path_join(file))
		if script == null or not script.can_instantiate():
			failed.append("%s: could not be loaded" % file)
			continue
		for method: Dictionary in script.get_script_method_list():
			var test_name: String = method["name"]
			if not test_name.begins_with("test_"):
				continue
			var case: RefCounted = script.new()
			case.tree = self
			var errors_before := errors.count
			await case.call(test_name)
			case.clean_up()
			tests += 1
			checks += case.checks
			var problems: Array[String] = case.failures
			if errors.count > errors_before:
				problems.append("the engine reported an error")
			if case.checks == 0:
				problems.append("no checks were made")
			for problem in problems:
				failed.append("%s %s: %s" % [file, test_name, problem])
	OS.remove_logger(errors)
	for line in failed:
		printerr("FAIL " + line)
	if failed.is_empty():
		print("All tests passed (%d tests, %d checks)" % [tests, checks])
	else:
		print("%d failure(s) in %d tests" % [failed.size(), tests])
	quit(0 if failed.is_empty() else 1)
