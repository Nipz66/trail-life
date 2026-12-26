extends "res://tests/base_test_case.gd"
## Map switching (step 8B1): the map catalog, the world loading the saved
## map, change_map() both ways with its timing, the teleport resetting the
## camera and interpolation, a collapse waking the player at the last
## checkpoint (or in the village), the gate's no-water warning, and the map id
## and trail progress in the save. Every save test uses its own SaveManager
## and manager instances with a path under user://tests/, never the real save.
## The Autoloads the world touches are restored after every test.

const WorldScene: PackedScene = preload("res://scenes/main/game_world.tscn")
const SaveScript: GDScript = preload("res://scripts/systems/save_manager.gd")
const PlayerStateScript: GDScript = preload("res://scripts/systems/player_state.gd")
const TrailManagerScript: GDScript = preload("res://scripts/systems/trail_manager.gd")
const MovementScript: GDScript = preload("res://scripts/player/player_movement.gd")
const TEST_PATH: String = "user://tests/maps_save.json"
## Entering must take under 3 seconds on the owner's laptop (STEP_8.md).
const ENTER_LIMIT_SECONDS: float = 3.0

var _nodes: Array[Node] = []
var _saved: Dictionary = {}


func _init() -> void:
	_saved = {"player": PlayerState.to_dict(), "trail": TrailManager.to_dict(),
			"survival": SurvivalManager.to_dict(), "inventory": InventoryManager.to_dict(),
			"economy": EconomyManager.to_dict()}


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_nodes.clear()
	PlayerState.from_dict(_saved["player"])
	TrailManager.from_dict(_saved["trail"])
	SurvivalManager.from_dict(_saved["survival"])
	InventoryManager.from_dict(_saved["inventory"])
	EconomyManager.from_dict(_saved["economy"])
	(Engine.get_main_loop() as SceneTree).paused = false
	for file_name: String in ["maps_save.json", "maps_save.backup.json", "maps_save.tmp"]:
		if FileAccess.file_exists("user://tests/" + file_name):
			DirAccess.remove_absolute("user://tests/" + file_name)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A game world starting on `map_id` at its spawn point.
func _add_world(map_id: StringName) -> Node:
	PlayerState.reset()
	PlayerState.set_map(map_id)
	var world: Node = WorldScene.instantiate()
	_tree().root.add_child(world)
	_nodes.append(world)
	await _tree().physics_frame
	await _tree().physics_frame
	return world


func _player(world: Node) -> PlayerMovement:
	return world.get_node("Player") as PlayerMovement


func _map(world: Node) -> GameMap:
	return world.call("get_map") as GameMap


func _maps_in_group() -> int:
	return _tree().get_nodes_in_group("game_map").size()


func _wait_until_idle(world: Node) -> void:
	var frames: int = 0
	while world.call("is_busy") and frames < 600:
		await _tree().process_frame
		frames += 1


# ---- Catalog and loading -------------------------------------------------------

func test_the_catalog_knows_both_maps() -> void:
	for map_id: StringName in [MapCatalog.VILLAGE, MapCatalog.TRAIL]:
		assert_true(MapCatalog.has_map(map_id))
		var map: GameMap = MapCatalog.instantiate(map_id)
		assert_true(map != null and map.is_in_group("game_map"), "%s is a GameMap" % map_id)
		map.free()
	assert_false(MapCatalog.has_map(&"moon"))


func test_the_world_starts_on_the_saved_map() -> void:
	var world: Node = await _add_world(MapCatalog.TRAIL)
	var map: GameMap = _map(world)
	assert_eq(map.name, &"Trail")
	assert_eq(_maps_in_group(), 1)
	assert_true(map.get_parent() == world.get_node("MapHost"), "inside MapHost")
	var player: PlayerMovement = _player(world)
	assert_eq(player.map_half_extent, 200.0, "the player read the trail's limits")
	assert_eq(player.survival_zone, GameMap.SurvivalZone.TRAIL)
	assert_true(player.global_position.distance_to(map.get_spawn(&"start").global_position) < 0.5,
			"at the start")


func test_a_new_game_starts_in_the_village() -> void:
	PlayerState.reset()
	var world: Node = WorldScene.instantiate()
	_tree().root.add_child(world)
	_nodes.append(world)
	await _tree().physics_frame
	assert_eq(_map(world).name, &"Village")


# ---- Changing maps -------------------------------------------------------------

func test_entering_the_trail_and_returning() -> void:
	var world: Node = await _add_world(MapCatalog.VILLAGE)
	var player: PlayerMovement = _player(world)
	var started: int = Time.get_ticks_usec()
	await world.call("change_map", MapCatalog.TRAIL, &"start")
	var enter_seconds: float = float(Time.get_ticks_usec() - started) / 1000000.0
	print("    enter the trail: %.2f s (fade 0.25 + build + fade 0.25)" % enter_seconds)
	assert_true(enter_seconds < ENTER_LIMIT_SECONDS, "entered in %.2f s" % enter_seconds)
	var trail: GameMap = _map(world)
	assert_eq(trail.name, &"Trail")
	assert_eq(_maps_in_group(), 1, "the old map is gone")
	assert_eq(_tree().get_nodes_in_group("spawn_point").size(), 1, "one spawn point")
	assert_eq(PlayerState.map_id, MapCatalog.TRAIL)
	assert_true(player.global_position.distance_to(trail.get_spawn(&"start").global_position) < 0.3,
			"at the trail start")
	assert_eq(player.survival_zone, GameMap.SurvivalZone.TRAIL)
	assert_eq(player.process_mode, Node.PROCESS_MODE_INHERIT, "the player has control again")
	assert_false((world.get_node("ScreenFade") as ScreenFade).is_covering(), "faded back in")
	# The trail's exits and tap are wired to the world.
	var exit: MapExit = trail.get_node("Features/ReturnSignCampsite") as MapExit
	assert_true(exit.travel_requested.is_connected(Callable(world, "change_map")))

	started = Time.get_ticks_usec()
	await world.call("change_map", MapCatalog.VILLAGE, &"trail_gate")
	var return_seconds: float = float(Time.get_ticks_usec() - started) / 1000000.0
	print("    return to the village: %.2f s" % return_seconds)
	var village: GameMap = _map(world)
	assert_eq(village.name, &"Village")
	assert_eq(_maps_in_group(), 1)
	assert_true(player.global_position.distance_to(Vector3(0, 4.13, -54.5)) < 0.3,
			"in front of the gate, got %s" % player.global_position)
	assert_true(absf(wrapf(player.rotation.y - PI, -PI, PI)) < 0.01, "facing the village")
	assert_eq(player.survival_zone, GameMap.SurvivalZone.TOWN)
	assert_eq(PlayerState.map_id, MapCatalog.VILLAGE)
	assert_true(player.global_position.distance_to(PlayerState.pose_position) < 0.01,
			"the saved pose follows at once")


func test_the_return_signs_take_the_player_to_the_village_gate() -> void:
	for sign_name: String in ["ReturnSignStart", "ReturnSignCampsite"]:
		var world: Node = await _add_world(MapCatalog.TRAIL)
		var exit: MapExit = _map(world).get_node("Features/" + sign_name) as MapExit
		assert_true(exit.press(0), "%s asks to travel" % sign_name)
		await _wait_until_idle(world)
		assert_eq(_map(world).name, &"Village", "%s leads to the village" % sign_name)
		assert_true(_player(world).global_position.distance_to(Vector3(0, 4.13, -54.5)) < 0.3)
		teardown()


func test_the_village_gate_entry_is_clear() -> void:
	var world: Node = await _add_world(MapCatalog.VILLAGE)
	var village: GameMap = _map(world)
	var entry: Node3D = village.get_spawn(&"trail_gate")
	assert_true(entry != null and entry.name == &"trail_gate", "the village has the trail_gate entry")
	assert_true(MovementScript.is_start_clear(village.get_world_3d().direct_space_state,
			entry.global_position), "clear in front of the gate")
	assert_true(absf(entry.global_position.y - TerrainShape.mesh_height(0, -54.5)) < 0.1)


func test_an_unknown_entry_falls_back_to_the_spawn_point() -> void:
	var world: Node = await _add_world(MapCatalog.VILLAGE)
	var map: GameMap = _map(world)
	assert_false(map.has_entry(&"nowhere"))
	assert_true(map.get_spawn(&"nowhere") == map.get_spawn(), "the spawn point")


func test_a_teleport_resets_the_camera_and_interpolation() -> void:
	var world: Node = await _add_world(MapCatalog.VILLAGE)
	var player: PlayerMovement = _player(world)
	var camera: CameraRig = player.camera_rig
	var arm: SpringArm3D = camera.get_node("SpringArm3D")
	arm.spring_length = 8.5
	var target: Vector3 = Vector3(10, 0.05, 10)
	player.teleport_to(target, 1.2)
	assert_true(player.global_position.is_equal_approx(target))
	assert_true(player.get_global_transform_interpolated().is_equal_approx(player.global_transform),
			"the body is drawn where it is")
	var model: Node3D = player.get_node("Model")
	assert_true(model.get_global_transform_interpolated().is_equal_approx(model.global_transform),
			"the model too")
	assert_true(camera.global_position.is_equal_approx(target + Vector3.UP * camera.pivot_height),
			"the camera is at the pivot")
	assert_true(is_equal_approx(camera.get_yaw(), 1.2), "the camera looks along the new facing")
	assert_true(is_equal_approx(arm.spring_length, camera.default_distance), "the arm is reset")
	assert_eq(player.velocity, Vector3.ZERO)


# ---- Collapse ------------------------------------------------------------------

func _collapse(world: Node) -> void:
	SurvivalManager.collapsed.emit()
	await _wait_until_idle(world)


func _message(world: Node) -> String:
	return (world.get_node("Hud").get_node("%MessageLabel") as Label).text


func test_a_collapse_on_the_trail_wakes_the_player_at_the_last_checkpoint() -> void:
	var world: Node = await _add_world(MapCatalog.TRAIL)
	TrailManager.reset()
	TrailManager.reach_checkpoint(&"cp1")
	TrailManager.reach_checkpoint(&"cp2")
	SurvivalManager.set_stat(SurvivalManager.HEALTH, 0.0)
	await _collapse(world)
	var map: GameMap = _map(world)
	assert_eq(map.name, &"Trail", "still on the trail")
	assert_true(_player(world).global_position.distance_to(map.get_spawn(&"cp2").global_position) < 0.3,
			"at checkpoint 2")
	assert_eq(_message(world), "You collapsed and woke up at the last checkpoint. Your stats are half restored. You kept all your items.")
	assert_eq(SurvivalManager.get_stat(SurvivalManager.HEALTH), 50.0)


func test_a_collapse_before_any_checkpoint_wakes_the_player_in_the_village() -> void:
	var world: Node = await _add_world(MapCatalog.TRAIL)
	TrailManager.reset()
	await _collapse(world)
	var map: GameMap = _map(world)
	assert_eq(map.name, &"Village")
	assert_eq(PlayerState.map_id, MapCatalog.VILLAGE)
	assert_true(_player(world).global_position.distance_to(map.get_spawn().global_position) < 0.3,
			"at the village spawn")
	assert_eq(_player(world).survival_zone, GameMap.SurvivalZone.TOWN)
	assert_eq(_message(world), "You collapsed and woke up in the village. Your stats are half restored. You kept all your items.")


func test_a_collapse_in_the_village_ignores_an_old_checkpoint() -> void:
	var world: Node = await _add_world(MapCatalog.VILLAGE)
	TrailManager.reset()
	TrailManager.reach_checkpoint(&"cp3")
	await _collapse(world)
	assert_eq(_map(world).name, &"Village")
	assert_true(_message(world).ends_with("in the village. Your stats are half restored. You kept all your items."))


func test_starting_at_the_gate_forgets_the_last_checkpoint() -> void:
	var world: Node = await _add_world(MapCatalog.VILLAGE)
	TrailManager.reset()
	TrailManager.reach_checkpoint(&"cp2")
	await world.call("change_map", MapCatalog.TRAIL, &"start")
	assert_eq(TrailManager.last_checkpoint, &"", "a new hike")
	assert_true(TrailManager.has_reached(&"cp2"), "reached checkpoints stay reached")


func test_checkpoint_and_discovery_messages() -> void:
	var world: Node = await _add_world(MapCatalog.TRAIL)
	TrailManager.reset()
	TrailManager.reach_checkpoint(&"cp1")
	assert_eq(_message(world), "Checkpoint reached. You can save from the pause menu.")
	TrailManager.find_discovery(&"old_stone_marker", "Old Stone Marker")
	assert_eq(_message(world), "Discovered: Old Stone Marker.")
	TrailManager.arrive_at_campsite()
	assert_eq(_message(world), "You reached the campsite.")


# ---- The gate's water warning --------------------------------------------------

func _gate() -> MapExit:
	var gate := MapExit.new()
	gate.target_map = MapCatalog.TRAIL
	gate.target_entry = &"start"
	gate.warn_without_water = true
	_nodes.append(gate)
	EconomyManager.reset()
	InventoryManager.reset()
	return gate


func test_without_water_the_gate_needs_a_second_press() -> void:
	var gate: MapExit = _gate()
	var messages: Array[String] = []
	var trips: Array = []
	gate.used.connect(func(text: String) -> void: messages.append(text))
	gate.travel_requested.connect(func(map_id: StringName, entry: StringName) -> void:
		trips.append([map_id, entry]))
	assert_false(InventoryManager.has_drinking_water())
	assert_false(gate.press(10000), "the first press only warns")
	assert_eq(messages, [MapExit.NO_WATER_MESSAGE])
	assert_eq(MapExit.NO_WATER_MESSAGE, "You have no water. You can fill a bottle at the tap in the village. Press E again within 6 s to go anyway.")
	assert_true(trips.is_empty())
	assert_true(gate.press(15900), "a second press within 6 s goes")
	assert_eq(trips, [[MapCatalog.TRAIL, &"start"]])
	# Later, the warning comes back; too late a second press warns again.
	assert_false(gate.press(30000))
	assert_false(gate.press(36500), "more than 6 s later it warns again")
	assert_true(gate.press(37000))


func test_with_water_the_gate_goes_at_once() -> void:
	var gate: MapExit = _gate()
	assert_true(InventoryManager.buy_item("water_bottle")["ok"])
	assert_true(InventoryManager.is_bottle_full())
	assert_true(gate.press(1000), "a full bottle: straight on")
	InventoryManager.set_bottle_full(false)
	assert_false(gate.press(2000), "an empty bottle does not count")
	gate = _gate()
	assert_true(InventoryManager.buy_item("water")["ok"])
	assert_true(gate.press(1000), "a Water item: straight on")


# ---- Saves ---------------------------------------------------------------------

func _make_save() -> Node:
	var save: Node = SaveScript.new()
	save.save_path = TEST_PATH
	assert_true(save.save_path.begins_with("user://tests/"))
	_nodes.append(save)
	return save


func _make(script: GDScript) -> Node:
	var node: Node = script.new()
	_nodes.append(node)
	return node


func test_the_map_id_survives_a_save() -> void:
	var save: Node = _make_save()
	var source: Node = _make(PlayerStateScript)
	assert_true(save.register(&"player", source))
	source.set_map(MapCatalog.TRAIL)
	source.update_pose(Vector3(5, 12, -40), 0.5)
	assert_true(save.save_game()["ok"])
	var save2: Node = _make_save()
	var target: Node = _make(PlayerStateScript)
	assert_true(save2.register(&"player", target))
	assert_true(save2.load_game()["ok"])
	assert_eq(target.map_id, MapCatalog.TRAIL)
	assert_eq(target.pose_position, Vector3(5, 12, -40))
	assert_eq(source.to_dict()["map"], "trail")


func test_an_old_save_without_a_map_loads_the_village() -> void:
	var state: Node = _make(PlayerStateScript)
	state.set_map(MapCatalog.TRAIL)
	assert_true(state.from_dict({"has_pose": true, "x": 1, "y": 2, "z": 3, "yaw": 0}))
	assert_eq(state.map_id, MapCatalog.VILLAGE)
	assert_true(state.has_pose, "the old pose is kept (it is a village pose)")


func test_an_unknown_map_loads_the_village_spawn() -> void:
	var state: Node = _make(PlayerStateScript)
	var data: Dictionary = {"map": "moon", "has_pose": true, "x": 1, "y": 2, "z": 3, "yaw": 0}
	assert_true(state.validate_dict(data), "a newer map is not corrupt")
	assert_true(state.from_dict(data))
	assert_eq(state.map_id, MapCatalog.VILLAGE)
	assert_false(state.has_pose, "no pose: the village spawn point")


func test_a_map_id_that_is_not_text_is_rejected() -> void:
	var state: Node = _make(PlayerStateScript)
	state.set_map(MapCatalog.TRAIL)
	for bad: Variant in [3, null, ["trail"], {"id": "trail"}]:
		assert_false(state.from_dict({"map": bad, "has_pose": false}), "rejects %s" % [bad])
	assert_eq(state.map_id, MapCatalog.TRAIL, "nothing changed")


func test_trail_progress_survives_a_save() -> void:
	var save: Node = _make_save()
	var source: Node = _make(TrailManagerScript)
	assert_true(save.register(&"trail", source))
	source.reach_checkpoint(&"cp1")
	source.reach_checkpoint(&"cp2")
	source.find_discovery(&"old_stone_marker", "Old Stone Marker")
	source.arrive_at_campsite()
	assert_true(save.save_game()["ok"])
	var save2: Node = _make_save()
	var target: Node = _make(TrailManagerScript)
	assert_true(save2.register(&"trail", target))
	assert_true(save2.load_game()["ok"])
	assert_eq(target.get_reached(), [&"cp1", &"cp2"] as Array[StringName])
	assert_eq(target.get_found(), [&"old_stone_marker"] as Array[StringName])
	assert_eq(target.last_checkpoint, &"cp2")
	assert_true(target.finished)
	# Loading again does not count as reaching it again.
	assert_false(target.reach_checkpoint(&"cp2"))
	assert_false(target.find_discovery(&"old_stone_marker", "Old Stone Marker"))


func test_a_save_without_trail_progress_loads_with_none() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "managers": {}}))
	file.close()
	var save: Node = _make_save()
	var trail: Node = _make(TrailManagerScript)
	assert_true(save.register(&"trail", trail))
	trail.reach_checkpoint(&"cp1")
	assert_true(save.load_game()["ok"])
	assert_true(trail.get_reached().is_empty())
	assert_eq(trail.last_checkpoint, &"")
	assert_false(trail.finished)


func test_bad_trail_progress_is_rejected_and_changes_nothing() -> void:
	var trail: Node = _make(TrailManagerScript)
	trail.reach_checkpoint(&"cp1")
	var before: Dictionary = trail.to_dict()
	var good: Dictionary = {"checkpoints": ["cp1"], "discoveries": [], "last_checkpoint": "cp1",
			"finished": false}
	assert_true(trail.validate_dict(good))
	var bads: Array[Dictionary] = []
	for change: Array in [["checkpoints", "cp1"], ["checkpoints", [1]], ["checkpoints", [""]],
			["checkpoints", ["cp1", "cp1"]], ["discoveries", null], ["last_checkpoint", "cp9"],
			["last_checkpoint", 2], ["finished", "yes"]]:
		var bad: Dictionary = good.duplicate(true)
		bad[change[0]] = change[1]
		bads.append(bad)
	var missing: Dictionary = good.duplicate(true)
	missing.erase("finished")
	bads.append(missing)
	for bad: Dictionary in bads:
		assert_false(trail.validate_dict(bad), "rejects %s" % bad)
		assert_false(trail.from_dict(bad))
	assert_eq(trail.to_dict(), before, "nothing changed")


func test_the_trail_manager_registers_with_the_save_manager() -> void:
	var save: Node = _make_save()
	assert_true(save.register(&"trail", _make(TrailManagerScript)))
	assert_true(TrailManager.has_method("to_dict"))
	assert_true(SaveManager.save_path == SaveManager.DEFAULT_SAVE_PATH, "the Autoload keeps the real path")
