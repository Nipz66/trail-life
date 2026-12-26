extends "res://tests/base_test_case.gd"
## PlayerState and fall-recovery tests. Every test builds its own PlayerState
## and SaveManager (never the Autoloads) with a path under user://tests/, so
## the real save is never touched.

const PlayerStateScript: GDScript = preload("res://scripts/systems/player_state.gd")
const SaveScript: GDScript = preload("res://scripts/systems/save_manager.gd")
const MovementScript: GDScript = preload("res://scripts/player/player_movement.gd")
const TEST_PATH: String = "user://tests/player_save.json"

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()
	for file_name: String in ["player_save.json", "player_save.backup.json", "player_save.tmp"]:
		var path: String = "user://tests/" + file_name
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _make_state() -> Node:
	var state: Node = PlayerStateScript.new()
	_nodes.append(state)
	return state


func _make_save() -> Node:
	var save: Node = SaveScript.new()
	save.save_path = TEST_PATH
	assert_true(save.save_path.begins_with("user://tests/"), "test path must be under user://tests/")
	_nodes.append(save)
	return save


func _pose(x: Variant, y: Variant, z: Variant, yaw: Variant) -> Dictionary:
	return {"has_pose": true, "x": x, "y": y, "z": z, "yaw": yaw}


func test_new_state_has_no_pose() -> void:
	var state: Node = _make_state()
	assert_false(state.has_pose)
	assert_eq(state.to_dict(), {"map": "village", "has_pose": false})


func test_update_pose_then_round_trip() -> void:
	var source: Node = _make_state()
	source.update_pose(Vector3(3.5, 1.0, -7.25), 1.5)
	var target: Node = _make_state()
	assert_true(target.validate_dict(source.to_dict()))
	assert_true(target.from_dict(source.to_dict()))
	assert_true(target.has_pose)
	assert_eq(target.pose_position, Vector3(3.5, 1.0, -7.25))
	assert_eq(target.pose_yaw, 1.5)


func test_round_trip_through_save_manager() -> void:
	var save: Node = _make_save()
	var source: Node = _make_state()
	assert_true(save.register(&"player", source))
	source.update_pose(Vector3(-12.0, 2.0, 30.0), -2.0)
	assert_true(save.save_game()["ok"])

	var save2: Node = _make_save()
	var target: Node = _make_state()
	assert_true(save2.register(&"player", target))
	assert_true(save2.load_game()["ok"])
	assert_true(target.has_pose)
	assert_eq(target.pose_position, Vector3(-12.0, 2.0, 30.0))
	assert_eq(target.pose_yaw, -2.0)


func test_reset_clears_pose() -> void:
	var state: Node = _make_state()
	state.update_pose(Vector3(1, 2, 3), 0.5)
	state.reset()
	assert_false(state.has_pose)
	assert_eq(state.pose_position, Vector3.ZERO)


func test_old_save_without_player_section_resets() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "managers": {}}))
	file.close()
	var save: Node = _make_save()
	var state: Node = _make_state()
	assert_true(save.register(&"player", state))
	state.update_pose(Vector3(9, 9, 9), 1.0)
	assert_true(save.load_game()["ok"])
	assert_false(state.has_pose, "no player section means the normal spawn point")


func test_saved_without_pose_loads_without_pose() -> void:
	var state: Node = _make_state()
	state.update_pose(Vector3(1, 1, 1), 0.0)
	assert_true(state.from_dict({"has_pose": false}))
	assert_false(state.has_pose)


func test_json_numbers_as_floats_and_ints_are_accepted() -> void:
	var state: Node = _make_state()
	assert_true(state.from_dict(_pose(1, 2.5, -3, 0)))
	assert_eq(state.pose_position, Vector3(1.0, 2.5, -3.0))


func test_rejects_non_finite_numbers() -> void:
	var state: Node = _make_state()
	state.update_pose(Vector3(1, 2, 3), 0.5)
	for bad: float in [NAN, INF, -INF]:
		assert_false(state.validate_dict(_pose(bad, 0.0, 0.0, 0.0)), "x %s" % bad)
		assert_false(state.validate_dict(_pose(0.0, bad, 0.0, 0.0)), "y %s" % bad)
		assert_false(state.validate_dict(_pose(0.0, 0.0, bad, 0.0)), "z %s" % bad)
		assert_false(state.validate_dict(_pose(0.0, 0.0, 0.0, bad)), "yaw %s" % bad)
		assert_false(state.from_dict(_pose(bad, 0.0, 0.0, 0.0)))
	assert_eq(state.pose_position, Vector3(1, 2, 3), "a rejected load changes nothing")


func test_rejects_absurdly_large_numbers() -> void:
	var state: Node = _make_state()
	assert_false(state.validate_dict(_pose(1.0e300, 0.0, 0.0, 0.0)))
	assert_false(state.validate_dict(_pose(0.0, -2.0e6, 0.0, 0.0)))


func test_rejects_wrong_types_and_missing_keys() -> void:
	var state: Node = _make_state()
	assert_false(state.validate_dict({}))
	assert_false(state.validate_dict({"has_pose": "yes"}))
	assert_false(state.validate_dict({"has_pose": 1}))
	assert_false(state.validate_dict(_pose("1", 0, 0, 0)))
	assert_false(state.validate_dict(_pose(null, 0, 0, 0)))
	assert_false(state.validate_dict(_pose(true, 0, 0, 0)))
	assert_false(state.validate_dict({"has_pose": true, "x": 1, "y": 1, "z": 1}))


func test_bad_player_section_fails_the_whole_load() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string('{"version": 1, "managers": {"player": {"has_pose": true, "x": "a", "y": 0, "z": 0, "yaw": 0}}}')
	file.close()
	var save: Node = _make_save()
	var state: Node = _make_state()
	assert_true(save.register(&"player", state))
	var result: Dictionary = save.load_game()
	assert_false(result["ok"])
	assert_false(state.has_pose)


func test_yaw_is_wrapped() -> void:
	var state: Node = _make_state()
	assert_true(state.from_dict(_pose(0, 0, 0, TAU + 0.5)))
	assert_true(absf(state.pose_yaw - 0.5) < 0.0001)


func test_update_pose_ignores_non_finite() -> void:
	var state: Node = _make_state()
	state.update_pose(Vector3(NAN, 0, 0), 0.0)
	assert_false(state.has_pose)
	state.update_pose(Vector3(1, 1, 1), INF)
	assert_false(state.has_pose)


func test_respawn_when_below_the_map() -> void:
	assert_true(MovementScript.needs_respawn(Vector3(0, -25, 0), -20.0, 52.0))
	assert_false(MovementScript.needs_respawn(Vector3(0, -19, 0), -20.0, 52.0))


func test_respawn_when_outside_the_map() -> void:
	assert_true(MovementScript.needs_respawn(Vector3(60, 0, 0), -20.0, 52.0))
	assert_true(MovementScript.needs_respawn(Vector3(0, 0, -60), -20.0, 52.0))
	assert_true(MovementScript.needs_respawn(Vector3(0, 500, 0), -20.0, 52.0))
	assert_false(MovementScript.needs_respawn(Vector3(10, 3, -40), -20.0, 52.0))


func test_respawn_when_position_is_not_finite() -> void:
	assert_true(MovementScript.needs_respawn(Vector3(NAN, 0, 0), -20.0, 52.0))
	assert_true(MovementScript.needs_respawn(Vector3(0, INF, 0), -20.0, 52.0))
