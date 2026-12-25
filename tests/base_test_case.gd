extends RefCounted
## Base class for plain GDScript tests (no GUT).
## Test files are named tests/test_*.gd, extend this script, and define
## methods named test_* with no arguments. Each method gets a fresh instance.
## Tests must never touch the player's real save file.

var current_test: String = ""
var failures: PackedStringArray = []


## Called by the runner after each test, even if asserts failed. Free
## anything the test created here.
func teardown() -> void:
	pass


func assert_true(condition: bool, message: String = "") -> void:
	if not condition:
		_fail("expected true. %s" % message)


func assert_false(condition: bool, message: String = "") -> void:
	if condition:
		_fail("expected false. %s" % message)


## Fails when the types differ, so 1000 (int) is not equal to 1000.0 (float).
func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		_fail("expected %s (%s), got %s (%s). %s" % [
			var_to_str(expected), type_string(typeof(expected)),
			var_to_str(actual), type_string(typeof(actual)), message])


func _fail(text: String) -> void:
	failures.append("%s: %s" % [current_test, text])
