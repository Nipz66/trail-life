extends "res://tests/base_test_case.gd"
## SaveManager tests. Every test builds its own SaveManager (never the
## Autoload) pointed at user://tests/, so the real save is never touched.
## Managers here are separate instances too. teardown() frees them and
## deletes the test files.

const SaveScript: GDScript = preload("res://scripts/systems/save_manager.gd")
const EconomyScript: GDScript = preload("res://scripts/systems/economy_manager.gd")
const JobScript: GDScript = preload("res://scripts/systems/job_manager.gd")
const TEST_PATH: String = "user://tests/save.json"

## A tiny second manager, to prove loading is all or nothing.
class FakeManager extends Node:
	var value: int = 5

	func to_dict() -> Dictionary:
		return {"value": value}

	func validate_dict(data: Dictionary) -> bool:
		return typeof(data.get("value")) == TYPE_INT or typeof(data.get("value")) == TYPE_FLOAT

	func from_dict(data: Dictionary) -> bool:
		if not validate_dict(data):
			return false
		value = int(data["value"])
		return true

	func reset() -> void:
		value = 5


## Fails the final step (temporary file -> main save) like a locked file.
class FailingSaveManager extends "res://scripts/systems/save_manager.gd":
	func _replace_file(from_path: String, to_path: String) -> bool:
		if from_path == get_temp_path() and to_path == save_path:
			return false
		return super(from_path, to_path)


var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()
	for file_name: String in ["save.json", "save.backup.json", "save.tmp"]:
		var path: String = "user://tests/" + file_name
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _make_save(script: GDScript = SaveScript) -> Node:
	var manager: Node = script.new()
	manager.save_path = TEST_PATH
	assert_true(manager.save_path.begins_with("user://tests/"), "test path must be under user://tests/")
	_nodes.append(manager)
	return manager


func _make_economy(save: Node) -> Node:
	var economy: Node = EconomyScript.new()
	_nodes.append(economy)
	assert_true(save.register(&"economy", economy))
	return economy


func _make_fake(save: Node) -> FakeManager:
	var fake: FakeManager = FakeManager.new()
	_nodes.append(fake)
	assert_true(save.register(&"fake", fake))
	return fake


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _read(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "<missing>"
	return FileAccess.get_file_as_string(path)


func _economy_json(balance: Variant) -> String:
	return JSON.stringify({"version": 1, "managers": {"economy": {
			"balance": balance, "next_id": 1, "history": []}}})


func test_round_trip_keeps_money_an_int() -> void:
	var save: Node = _make_save()
	var source: Node = _make_economy(save)
	source.earn(500, "shift")
	source.spend(120, "snack")
	assert_true(save.save_game()["ok"])

	var save2: Node = _make_save()
	var target: Node = _make_economy(save2)
	var result: Dictionary = save2.load_game()
	assert_true(result["ok"])
	assert_false(result["used_backup"])
	assert_eq(target.balance, 1380)
	assert_eq(target.get_history(), source.get_history())


func test_save_reports_game_saved() -> void:
	var save: Node = _make_save()
	_make_economy(save)
	var result: Dictionary = save.save_game()
	assert_true(result["ok"])
	assert_eq(result["message"], "Game saved")


func test_missing_file() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	economy.earn(5, "x")
	var result: Dictionary = save.load_game()
	assert_false(result["ok"])
	assert_eq(economy.balance, 1005)
	assert_false(save.has_valid_save())
	assert_false(save.has_any_save_file())


func test_corrupted_main_is_rejected() -> void:
	var bad_files: Array[String] = [
		"", "not json at all {{{", "[1, 2, 3]", "\"text\"", "null",
		JSON.stringify({"version": 1}),
		JSON.stringify({"version": 1, "managers": []}),
		JSON.stringify({"version": 1, "managers": {"economy": "oops"}}),
		JSON.stringify({"version": 1, "managers": {"economy": {"balance": -5,
				"next_id": 1, "history": []}}}),
		JSON.stringify({"version": 1, "managers": {"economy": {"balance": 10.5,
				"next_id": 1, "history": []}}}),
	]
	for i: int in bad_files.size():
		var save: Node = _make_save()
		var economy: Node = _make_economy(save)
		economy.earn(5, "x")
		_write(TEST_PATH, bad_files[i])
		var result: Dictionary = save.load_game()
		assert_false(result["ok"], "case %d was accepted" % i)
		assert_eq(result["message"], "Your saved game could not be read.", "case %d" % i)
		assert_eq(economy.balance, 1005, "case %d changed state" % i)
		assert_false(save.has_valid_save(), "case %d valid" % i)
		assert_true(save.has_any_save_file(), "case %d exists" % i)


func test_oversized_file_is_rejected() -> void:
	var save: Node = _make_save()
	_make_economy(save)
	_write(TEST_PATH, " ".repeat(save.MAX_SAVE_BYTES + 1))
	assert_false(save.load_game()["ok"])


func test_wrong_version() -> void:
	var versions: Array = [2, 99, 0, -1, 1.5, "1", null]
	for version: Variant in versions:
		var save: Node = _make_save()
		var economy: Node = _make_economy(save)
		_write(TEST_PATH, JSON.stringify({"version": version, "managers": {"economy": {
				"balance": 50, "next_id": 1, "history": []}}}))
		assert_false(save.load_game()["ok"], "version %s accepted" % str(version))
		assert_eq(economy.balance, 1000)
	var save_no_version: Node = _make_save()
	_make_economy(save_no_version)
	_write(TEST_PATH, JSON.stringify({"managers": {}}))
	assert_false(save_no_version.load_game()["ok"], "missing version accepted")


func test_newer_version_has_its_own_message() -> void:
	var save: Node = _make_save()
	_make_economy(save)
	_write(TEST_PATH, JSON.stringify({"version": 2, "managers": {}}))
	assert_eq(save.load_game()["message"], save.MSG_NEWER)


func test_whole_float_version_is_accepted() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	_write(TEST_PATH, JSON.stringify({"version": 1.0, "managers": {"economy": {
			"balance": 77, "next_id": 1, "history": []}}}))
	assert_true(save.load_game()["ok"])
	assert_eq(economy.balance, 77)


func test_load_is_all_or_nothing() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	var fake: FakeManager = _make_fake(save)
	economy.earn(5, "x")
	fake.value = 9
	# The fake section is valid, the economy section is not.
	_write(TEST_PATH, JSON.stringify({"version": 1, "managers": {
			"fake": {"value": 42},
			"economy": {"balance": -1, "next_id": 1, "history": []}}}))
	assert_false(save.load_game()["ok"])
	assert_eq(economy.balance, 1005)
	assert_eq(fake.value, 9)


func test_missing_section_uses_defaults() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	var fake: FakeManager = _make_fake(save)
	economy.earn(5, "x")
	fake.value = 9
	# An older save: only the economy section exists.
	_write(TEST_PATH, _economy_json(300))
	var result: Dictionary = save.load_game()
	assert_true(result["ok"])
	assert_eq(economy.balance, 300)
	assert_eq(fake.value, 5)


func test_unknown_section_is_ignored() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	_write(TEST_PATH, JSON.stringify({"version": 1, "managers": {
			"economy": {"balance": 60, "next_id": 1, "history": []},
			"from_the_future": {"x": 1}}}))
	assert_true(save.load_game()["ok"])
	assert_eq(economy.balance, 60)


func test_corrupted_main_loads_backup() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	_write(save.get_backup_path(), _economy_json(444))
	_write(TEST_PATH, "garbage")
	assert_true(save.has_valid_save())
	var result: Dictionary = save.load_game()
	assert_true(result["ok"])
	assert_true(result["used_backup"])
	assert_eq(economy.balance, 444)


func test_missing_main_loads_backup() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	_write(save.get_backup_path(), _economy_json(321))
	var result: Dictionary = save.load_game()
	assert_true(result["ok"])
	assert_true(result["used_backup"])
	assert_eq(economy.balance, 321)


func test_both_corrupted() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	economy.earn(5, "x")
	_write(TEST_PATH, "garbage")
	_write(save.get_backup_path(), "{ broken")
	var result: Dictionary = save.load_game()
	assert_false(result["ok"])
	assert_eq(result["message"], "Your saved game could not be read.")
	assert_eq(economy.balance, 1005)
	assert_false(save.has_valid_save())
	assert_true(save.has_any_save_file())


func test_only_backup_counts_as_save_file() -> void:
	var save: Node = _make_save()
	_make_economy(save)
	_write(save.get_backup_path(), "garbage")
	assert_true(save.has_any_save_file())


func test_second_save_moves_first_to_backup() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	economy.earn(100, "a")
	assert_true(save.save_game()["ok"])
	var first_text: String = _read(TEST_PATH)
	economy.earn(100, "b")
	assert_true(save.save_game()["ok"])
	assert_eq(_read(save.get_backup_path()), first_text)
	assert_true(_read(TEST_PATH) != first_text)
	assert_false(FileAccess.file_exists(save.get_temp_path()), "temp file left behind")


func test_corrupted_main_never_overwrites_good_backup() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	_write(save.get_backup_path(), _economy_json(444))
	var backup_before: String = _read(save.get_backup_path())
	_write(TEST_PATH, "garbage")
	assert_true(save.save_game()["ok"])
	assert_eq(_read(save.get_backup_path()), backup_before)
	# The new main save is valid and holds the current state.
	var save2: Node = _make_save()
	var economy2: Node = _make_economy(save2)
	assert_true(save2.load_game()["ok"])
	assert_eq(economy2.balance, economy.balance)


func test_leftover_temp_file_is_ignored() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	_write(TEST_PATH, _economy_json(88))
	_write(save.get_temp_path(), "half written")
	assert_true(save.load_game()["ok"])
	assert_eq(economy.balance, 88)
	assert_true(save.save_game()["ok"])


func test_replace_file_overwrites_existing_file() -> void:
	# Windows can refuse to rename onto an existing file; this must work.
	var save: Node = _make_save()
	_write("user://tests/save.tmp", "new")
	_write(TEST_PATH, "old")
	assert_true(save._replace_file("user://tests/save.tmp", TEST_PATH))
	assert_eq(_read(TEST_PATH), "new")
	assert_false(FileAccess.file_exists("user://tests/save.tmp"))


func test_failed_final_rename_restores_old_save() -> void:
	var save: Node = _make_save(FailingSaveManager)
	var economy: Node = _make_economy(save)
	economy.earn(100, "first")
	var good: Node = _make_save()
	good.register(&"economy", economy)
	assert_true(good.save_game()["ok"])
	var old_text: String = _read(TEST_PATH)

	economy.earn(100, "second")
	var result: Dictionary = save.save_game()
	assert_false(result["ok"])
	assert_eq(result["message"], save.MSG_REPLACE_FAILED_RESTORED)
	assert_eq(_read(TEST_PATH), old_text, "old main save was not put back")
	assert_eq(_read(save.get_backup_path()), old_text, "backup was lost")
	assert_false(FileAccess.file_exists(save.get_temp_path()), "temp file left behind")


func test_reset_all_resets_managers_and_keeps_files() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	var fake: FakeManager = _make_fake(save)
	economy.earn(500, "x")
	fake.value = 9
	assert_true(save.save_game()["ok"])
	var saved_text: String = _read(TEST_PATH)
	save.reset_all()
	assert_eq(economy.balance, 1000)
	assert_eq(fake.value, 5)
	assert_eq(_read(TEST_PATH), saved_text, "New Game must not touch the save")


func test_register_refuses_duplicates_and_bad_objects() -> void:
	var save: Node = _make_save()
	_make_economy(save)
	var other: Node = EconomyScript.new()
	_nodes.append(other)
	assert_false(save.register(&"economy", other), "duplicate key")
	var plain: Node = Node.new()
	_nodes.append(plain)
	assert_false(save.register(&"plain", plain), "missing methods")
	assert_false(save.register(&"nothing", null), "null")


func test_autoload_exists_and_uses_real_path() -> void:
	var autoload: Node = Engine.get_main_loop().root.get_node_or_null("SaveManager")
	assert_true(autoload != null, "SaveManager Autoload is missing")
	if autoload != null:
		assert_eq(autoload.save_path, "user://save.json")


# ---- Jobs (step 5) ---------------------------------------------------------

## A JobManager registered as "jobs", paying into the given economy.
func _make_jobs(save: Node, economy: Node) -> Node:
	var jobs: Node = JobScript.new()
	jobs.economy = economy
	_nodes.append(jobs)
	assert_true(save.register(&"jobs", jobs))
	return jobs


func _finish_perfect_shift(jobs: Node) -> void:
	var job: JobData = load("res://resources/jobs/cafe_assistant.tres")
	jobs.start_shift(job)
	for index: int in job.order_item_counts.size():
		for id: String in jobs.get_current_order():
			jobs.toggle_product(id)
		jobs.submit_order()
		jobs.tick(job.feedback_seconds + 0.01)


func test_old_save_without_jobs_section_still_loads() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	var jobs: Node = _make_jobs(save, economy)
	_finish_perfect_shift(jobs)
	assert_eq(jobs.get_completed_shifts().size(), 1)
	_write(TEST_PATH, _economy_json(4200))
	var result: Dictionary = save.load_game()
	assert_true(result["ok"], "an old save has no jobs section")
	assert_eq(economy.balance, 4200)
	assert_eq(jobs.get_completed_shifts().size(), 0, "missing section gives defaults")
	assert_eq(jobs.start_shift(load("res://resources/jobs/cafe_assistant.tres")), 1)


func test_jobs_survive_save_and_load() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	var jobs: Node = _make_jobs(save, economy)
	_finish_perfect_shift(jobs)
	assert_eq(economy.balance, 2500)
	assert_true(save.save_game()["ok"])
	jobs.reset()
	economy.reset()
	assert_true(save.load_game()["ok"])
	assert_eq(economy.balance, 2500)
	var done: Array[Dictionary] = jobs.get_completed_shifts()
	assert_eq(done.size(), 1)
	assert_eq(done[0]["reward"], 1500)
	assert_eq(jobs.start_shift(load("res://resources/jobs/cafe_assistant.tres")), 2)


func test_unfinished_shift_is_not_saved_and_pays_nothing() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	var jobs: Node = _make_jobs(save, economy)
	jobs.start_shift(load("res://resources/jobs/cafe_assistant.tres"))
	for id: String in jobs.get_current_order():
		jobs.toggle_product(id)
	jobs.submit_order()
	assert_true(save.save_game()["ok"], "saving during a shift is allowed")
	assert_true(save.load_game()["ok"])
	assert_false(jobs.is_shift_active(), "loading ends the shift")
	assert_eq(economy.balance, 1000)
	assert_eq(jobs.get_completed_shifts().size(), 0)


func test_bad_jobs_section_makes_the_whole_load_fail() -> void:
	var save: Node = _make_save()
	var economy: Node = _make_economy(save)
	_make_jobs(save, economy)
	_write(TEST_PATH, JSON.stringify({"version": 1, "managers": {
			"economy": {"balance": 9000, "next_id": 1, "history": []},
			"jobs": {"next_shift_id": -4, "completed": []}}}))
	assert_false(save.load_game()["ok"])
	assert_eq(economy.balance, 1000, "nothing was applied")
