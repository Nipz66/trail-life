extends Node
## Finds every res://tests/test_*.gd, runs its test_* methods and quits
## with exit code 0 when all pass, 1 otherwise. Test methods may await
## (for example a physics frame); each one finishes before the next starts.
## Run: <godot> --headless --path . res://tests/test_runner.tscn

const TEST_DIR: String = "res://tests"
const TEST_CASE_PATH: String = "res://tests/base_test_case.gd"
const SELF_NAME: String = "test_runner.gd"
## The real save files. The run fails if a test changes any of them.
const REAL_SAVE_FILES: Array[String] = [
	"user://save.json", "user://save.backup.json", "user://save.tmp",
]


## Counts script runtime errors (not push_error calls), so a test that
## crashes halfway fails instead of silently passing.
class ScriptErrorCounter extends Logger:
	var _mutex: Mutex = Mutex.new()
	var _count: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_rationale: String, _editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT:
			_mutex.lock()
			_count += 1
			_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func get_count() -> int:
		_mutex.lock()
		var value: int = _count
		_mutex.unlock()
		return value


func _ready() -> void:
	# Wait until the scene tree has finished starting, so tests can add
	# scenes (like the village) to the root.
	await get_tree().process_frame
	var error_counter := ScriptErrorCounter.new()
	OS.add_logger(error_counter)
	var exit_code: int = await _run_all(error_counter)
	OS.remove_logger(error_counter)
	get_tree().quit(exit_code)


func _run_all(error_counter: ScriptErrorCounter) -> int:
	var files: PackedStringArray = _find_test_files()
	if files.is_empty():
		printerr("No test files found in %s" % TEST_DIR)
		return 1

	var test_case_script: Script = load(TEST_CASE_PATH)
	var passed: int = 0
	var failed: int = 0
	var save_files_before: Dictionary = _snapshot_real_saves()

	for path: String in files:
		var script: GDScript = load(path) as GDScript
		if script == null or not script.can_instantiate():
			printerr("FAIL %s: could not load script" % path)
			failed += 1
			continue
		if not _extends(script, test_case_script):
			printerr("FAIL %s: does not extend %s" % [path, TEST_CASE_PATH])
			failed += 1
			continue

		print("== %s" % path.get_file())
		for test_name: String in _find_test_methods(script):
			var test: RefCounted = script.new()
			test.set("current_test", test_name)
			var errors_before: int = error_counter.get_count()
			# Awaited, so a test may wait for frames (e.g. a physics frame).
			await test.call(test_name)
			test.call("teardown")
			var failures: PackedStringArray = test.get("failures")
			if error_counter.get_count() > errors_before:
				failures.append("%s: script error during test (see log above)" % test_name)
			if failures.is_empty():
				print("  PASS %s" % test_name)
				passed += 1
			else:
				for failure: String in failures:
					printerr("  FAIL %s" % failure)
				failed += 1

	if _snapshot_real_saves() != save_files_before:
		printerr("FAIL tests changed the real save files in user://")
		failed += 1

	print("")
	print("%d passed, %d failed" % [passed, failed])
	return 0 if failed == 0 and passed > 0 else 1


## Existence and content hash of each real save file.
func _snapshot_real_saves() -> Dictionary:
	var snapshot: Dictionary = {}
	for path: String in REAL_SAVE_FILES:
		snapshot[path] = FileAccess.get_md5(path) if FileAccess.file_exists(path) else ""
	return snapshot


func _find_test_files() -> PackedStringArray:
	var result: PackedStringArray = []
	for file_name: String in DirAccess.get_files_at(TEST_DIR):
		if file_name.begins_with("test_") and file_name.ends_with(".gd") \
				and file_name != SELF_NAME:
			result.append("%s/%s" % [TEST_DIR, file_name])
	result.sort()
	return result


func _find_test_methods(script: GDScript) -> PackedStringArray:
	var result: PackedStringArray = []
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = method["name"]
		var args: Array = method["args"]
		if method_name.begins_with("test_") and args.is_empty() \
				and not result.has(method_name):
			result.append(method_name)
	return result


func _extends(script: Script, base: Script) -> bool:
	var current: Script = script
	while current != null:
		if current == base:
			return true
		current = current.get_base_script()
	return false
