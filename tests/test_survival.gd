extends "res://tests/base_test_case.gd"
## Survival tests (step 8A): limits, drain in the village and on the trail,
## effort, energy (sprint, uphill, shoes, recovery, exhaustion), health,
## collapse and waking up, saving, and the wiring into the player (nothing
## drains in screens or pause, sprint is blocked at 0 energy, climbing costs
## energy). Every test makes its own SurvivalManager (never the Autoload);
## the player tests use the Autoload because the player talks to it, and
## restore it afterwards.

const SurvivalScript: GDScript = preload("res://scripts/systems/survival_manager.gd")
const PlayerScene: PackedScene = preload("res://scenes/player/player.tscn")
const HEALTH: StringName = &"health"
const ENERGY: StringName = &"energy"
const HUNGER: StringName = &"hunger"
const HYDRATION: StringName = &"hydration"
const TOWN: int = GameMap.SurvivalZone.TOWN
const TRAIL: int = GameMap.SurvivalZone.TRAIL

var _nodes: Array[Node] = []
var _saved_pose: Dictionary = PlayerState.to_dict()


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_nodes.clear()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree.paused:
		tree.paused = false
	Input.action_release("move_forward")
	Input.action_release("sprint")
	SurvivalManager.reset()
	EconomyManager.reset()
	InventoryManager.reset()
	PlayerState.from_dict(_saved_pose)


func _make() -> Node:
	var manager: Node = SurvivalScript.new()
	_nodes.append(manager)
	return manager


func _activity(moving: bool = false, sprinting: bool = false, grade: float = 0.0,
		zone: int = TRAIL, multiplier: float = 1.0) -> SurvivalActivity:
	var activity := SurvivalActivity.new()
	activity.moving = moving
	activity.sprinting = sprinting
	activity.grade = grade
	activity.zone = zone
	activity.uphill_multiplier = multiplier
	return activity


## Advances in 0.1 s steps (under the 0.25 s cap).
func _run(manager: Node, seconds: float, activity: SurvivalActivity) -> void:
	var steps: int = roundi(seconds * 10.0)
	for _i: int in steps:
		manager.advance(0.1, activity)


func _near(actual: float, expected: float, tolerance: float = 0.001) -> bool:
	return absf(actual - expected) <= tolerance


# ---- Basics ----------------------------------------------------------------

func test_a_new_game_starts_full() -> void:
	var manager: Node = _make()
	for stat: StringName in manager.STATS:
		assert_eq(manager.get_stat(stat), 100.0, String(stat))
		assert_false(manager.is_low(stat))
	assert_true(manager.can_sprint())


func test_stats_stay_between_0_and_100() -> void:
	var manager: Node = _make()
	manager.set_stat(HUNGER, 150.0)
	assert_eq(manager.get_stat(HUNGER), 100.0)
	manager.set_stat(HUNGER, -20.0)
	assert_eq(manager.get_stat(HUNGER), 0.0)
	manager.apply_effects(40, 40, 40)
	assert_eq(manager.get_stat(HUNGER), 40.0)
	manager.apply_effects(40, 90, 0)
	assert_eq(manager.get_stat(HUNGER), 100.0)
	manager.set_stat(&"not_a_stat", 5.0)
	assert_eq(manager.get_stat(&"not_a_stat"), 0.0, "unknown stats are ignored")


func test_one_long_step_is_capped() -> void:
	var manager: Node = _make()
	manager.advance(100.0, _activity(false, false, 0.0, TRAIL))
	assert_true(_near(manager.get_stat(HYDRATION), 100.0 - 0.12 * 0.25))


func test_zero_or_negative_time_changes_nothing() -> void:
	var manager: Node = _make()
	manager.advance(0.0, _activity())
	manager.advance(-1.0, _activity())
	for stat: StringName in manager.STATS:
		assert_eq(manager.get_stat(stat), 100.0)


# ---- Drain -----------------------------------------------------------------

func test_trail_drain_rates() -> void:
	var manager: Node = _make()
	_run(manager, 10.0, _activity(true, false, 0.0, TRAIL))
	assert_true(_near(manager.get_stat(HUNGER), 100.0 - 0.6), "hunger %.3f" % manager.get_stat(HUNGER))
	assert_true(_near(manager.get_stat(HYDRATION), 100.0 - 1.2), "hydration %.3f" % manager.get_stat(HYDRATION))


func test_the_village_drains_half_as_fast() -> void:
	var manager: Node = _make()
	_run(manager, 10.0, _activity(true, false, 0.0, TOWN))
	assert_true(_near(manager.get_stat(HUNGER), 100.0 - 0.3))
	assert_true(_near(manager.get_stat(HYDRATION), 100.0 - 0.6))


func test_hunger_and_hydration_drain_while_standing_too() -> void:
	var manager: Node = _make()
	_run(manager, 10.0, _activity(false, false, 0.0, TRAIL))
	assert_true(manager.get_stat(HUNGER) < 100.0)
	assert_true(manager.get_stat(HYDRATION) < 100.0)


func test_sprinting_and_climbing_drain_one_and_a_half_times_faster() -> void:
	var sprint: Node = _make()
	_run(sprint, 10.0, _activity(true, true, 0.0, TRAIL))
	assert_true(_near(sprint.get_stat(HYDRATION), 100.0 - 1.2 * 1.5))
	assert_true(_near(sprint.get_stat(HUNGER), 100.0 - 0.6 * 1.5))
	var climb: Node = _make()
	_run(climb, 10.0, _activity(true, false, 0.2, TRAIL))
	assert_true(_near(climb.get_stat(HYDRATION), 100.0 - 1.2 * 1.5))
	var gentle: Node = _make()
	_run(gentle, 10.0, _activity(true, false, 0.05, TRAIL))
	assert_true(_near(gentle.get_stat(HYDRATION), 100.0 - 1.2), "a gentle slope is not a climb")


# ---- Energy ----------------------------------------------------------------

func test_sprinting_uses_energy() -> void:
	var manager: Node = _make()
	_run(manager, 5.0, _activity(true, true))
	assert_true(_near(manager.get_stat(ENERGY), 100.0 - 15.0), "energy %.3f" % manager.get_stat(ENERGY))


func test_walking_uphill_uses_energy_and_shoes_save_some() -> void:
	var bare: Node = _make()
	_run(bare, 10.0, _activity(true, false, 0.15, TRAIL, 1.0))
	assert_true(_near(bare.get_stat(ENERGY), 100.0 - 4.5), "energy %.3f" % bare.get_stat(ENERGY))
	var shoes: Node = _make()
	_run(shoes, 10.0, _activity(true, false, 0.15, TRAIL, 0.75))
	assert_true(_near(shoes.get_stat(ENERGY), 100.0 - 3.375), "energy %.3f" % shoes.get_stat(ENERGY))
	assert_true(shoes.get_stat(ENERGY) > bare.get_stat(ENERGY))


func test_energy_recovers_when_standing_and_when_walking_on_flat_ground() -> void:
	var standing: Node = _make()
	standing.set_stat(ENERGY, 20.0)
	_run(standing, 5.0, _activity(false))
	assert_true(_near(standing.get_stat(ENERGY), 20.0 + 15.0), "standing %.3f" % standing.get_stat(ENERGY))
	var walking: Node = _make()
	walking.set_stat(ENERGY, 20.0)
	_run(walking, 5.0, _activity(true, false, 0.0))
	assert_true(_near(walking.get_stat(ENERGY), 20.0 + 4.0), "walking %.3f" % walking.get_stat(ENERGY))
	var downhill: Node = _make()
	downhill.set_stat(ENERGY, 20.0)
	_run(downhill, 5.0, _activity(true, false, -0.2))
	assert_true(_near(downhill.get_stat(ENERGY), 20.0 + 4.0), "downhill counts as flat")
	var climbing: Node = _make()
	climbing.set_stat(ENERGY, 20.0)
	_run(climbing, 5.0, _activity(true, false, 0.2))
	assert_true(climbing.get_stat(ENERGY) < 20.0, "climbing does not recover")


func test_at_zero_energy_the_player_can_only_walk_until_it_recovers() -> void:
	var manager: Node = _make()
	manager.set_stat(ENERGY, 2.0)
	_run(manager, 0.7, _activity(true, true))
	assert_eq(manager.get_stat(ENERGY), 0.0)
	assert_false(manager.can_sprint(), "no sprinting at 0")
	assert_true(manager.is_exhausted())
	# Wanting to sprint while exhausted is treated as walking: it recovers.
	_run(manager, 2.0, _activity(true, true))
	assert_true(manager.get_stat(ENERGY) > 0.0, "walking recovers energy")
	assert_false(manager.can_sprint(), "still blocked below 15")
	_run(manager, 17.0, _activity(true, false))
	assert_true(manager.get_stat(ENERGY) >= 15.0)
	assert_true(manager.can_sprint(), "sprinting is back from 15")


func test_walking_uphill_at_zero_energy_is_still_allowed() -> void:
	var manager: Node = _make()
	manager.set_stat(ENERGY, 0.0)
	_run(manager, 5.0, _activity(true, false, 0.2))
	assert_eq(manager.get_stat(ENERGY), 0.0)
	assert_eq(manager.get_stat(HEALTH), 100.0, "no other penalty")


# ---- Health ----------------------------------------------------------------

func test_health_drops_only_when_hunger_or_hydration_is_empty() -> void:
	var fine: Node = _make()
	fine.set_stat(HEALTH, 60.0)
	fine.set_stat(HUNGER, 10.0)
	fine.set_stat(HYDRATION, 10.0)
	_run(fine, 10.0, _activity(false, false, 0.0, TRAIL))
	assert_true(fine.get_stat(HEALTH) >= 60.0, "low is not empty")
	var thirsty: Node = _make()
	thirsty.set_stat(HYDRATION, 0.0)
	_run(thirsty, 10.0, _activity(false, false, 0.0, TRAIL))
	assert_true(_near(thirsty.get_stat(HEALTH), 100.0 - 3.5), "health %.3f" % thirsty.get_stat(HEALTH))
	var starving: Node = _make()
	starving.set_stat(HUNGER, 0.0)
	starving.set_stat(HYDRATION, 0.0)
	_run(starving, 10.0, _activity(false, false, 0.0, TRAIL))
	assert_true(_near(starving.get_stat(HEALTH), 100.0 - 7.0), "both empty loses twice as fast")


func test_health_regenerates_only_while_fed_and_watered() -> void:
	var well: Node = _make()
	well.set_stat(HEALTH, 50.0)
	_run(well, 10.0, _activity(false, false, 0.0, TOWN))
	assert_true(_near(well.get_stat(HEALTH), 51.5), "health %.3f" % well.get_stat(HEALTH))
	var peckish: Node = _make()
	peckish.set_stat(HEALTH, 50.0)
	peckish.set_stat(HUNGER, 40.0)
	_run(peckish, 10.0, _activity(false, false, 0.0, TOWN))
	assert_eq(peckish.get_stat(HEALTH), 50.0, "no regeneration at 40 hunger")


# ---- Low warning, collapse ---------------------------------------------------

func test_low_warning_signal_fires_at_25_and_clears_above() -> void:
	var manager: Node = _make()
	var events: Array = []
	manager.stat_low_changed.connect(func(stat: StringName, is_low: bool) -> void:
		events.append([stat, is_low]))
	manager.set_stat(HYDRATION, 26.0)
	assert_eq(events.size(), 0)
	manager.set_stat(HYDRATION, 25.0)
	assert_eq(events, [[HYDRATION, true]])
	assert_true(manager.is_low(HYDRATION))
	manager.set_stat(HYDRATION, 60.0)
	assert_eq(events.size(), 2)
	assert_false(manager.is_low(HYDRATION))


func test_stat_changed_reports_the_new_value() -> void:
	var manager: Node = _make()
	var seen: Array = []
	manager.stat_changed.connect(func(stat: StringName, value: float) -> void:
		seen.append([stat, value]))
	manager.set_stat(ENERGY, 40.0)
	manager.set_stat(ENERGY, 40.0)
	assert_eq(seen, [[ENERGY, 40.0]], "once, and not again for the same value")


func test_collapse_happens_once_and_waking_up_restores_half() -> void:
	var manager: Node = _make()
	var count: Array = [0]
	manager.collapsed.connect(func() -> void: count[0] += 1)
	manager.set_stat(HYDRATION, 0.0)
	manager.set_stat(HEALTH, 0.2)
	_run(manager, 2.0, _activity(false, false, 0.0, TRAIL))
	assert_eq(manager.get_stat(HEALTH), 0.0)
	assert_eq(count[0], 1)
	_run(manager, 2.0, _activity())
	assert_eq(count[0], 1, "not again")
	var hunger_before: float = manager.get_stat(HUNGER)
	manager.advance(0.1, _activity())
	assert_eq(manager.get_stat(HUNGER), hunger_before, "nothing drains until waking up")
	manager.restore_after_collapse()
	for stat: StringName in manager.STATS:
		assert_eq(manager.get_stat(stat), 50.0, String(stat))
	assert_false(manager.is_exhausted())
	manager.advance(0.1, _activity())
	assert_true(manager.get_stat(HUNGER) < 50.0, "playing again")


# ---- Using -------------------------------------------------------------------

func test_can_apply_refuses_a_full_stat_and_allows_a_partial_one() -> void:
	var manager: Node = _make()
	var full: Dictionary = manager.can_apply(0, 35, 0)
	assert_false(full["ok"])
	assert_eq(full["message"], "Your hunger is already full.")
	manager.set_stat(HUNGER, 99.7)
	assert_false(manager.can_apply(0, 35, 0)["ok"], "99.7 shows as 100: full")
	manager.set_stat(HUNGER, 90.0)
	assert_true(manager.can_apply(0, 35, 0)["ok"], "a partial refill is allowed")
	assert_false(manager.can_apply(0, 0, 0)["ok"])


# ---- Saving --------------------------------------------------------------------

func test_save_round_trip() -> void:
	var manager: Node = _make()
	manager.set_stat(HEALTH, 61.5)
	manager.set_stat(ENERGY, 0.2)
	manager.advance(0.1, _activity(true, true))
	assert_true(manager.is_exhausted(), "set up: exhausted")
	manager.set_stat(HUNGER, 33.0)
	manager.set_stat(HYDRATION, 12.25)
	var data: Dictionary = manager.to_dict()
	var json: Variant = JSON.parse_string(JSON.stringify(data))
	var other: Node = _make()
	assert_true(other.validate_dict(json))
	assert_true(other.from_dict(json))
	for stat: StringName in manager.STATS:
		assert_eq(other.get_stat(stat), manager.get_stat(stat), String(stat))
	assert_eq(other.is_exhausted(), manager.is_exhausted())
	assert_true(other.is_low(HYDRATION), "the low warning is restored")


func test_bad_save_data_is_rejected_and_changes_nothing() -> void:
	var manager: Node = _make()
	manager.set_stat(HUNGER, 42.0)
	var good: Dictionary = manager.to_dict()
	var bad_cases: Array[Dictionary] = []
	for key: String in ["health", "energy", "hunger", "hydration"]:
		var missing: Dictionary = good.duplicate()
		missing.erase(key)
		bad_cases.append(missing)
		var wrong_type: Dictionary = good.duplicate()
		wrong_type[key] = "100"
		bad_cases.append(wrong_type)
		var too_big: Dictionary = good.duplicate()
		too_big[key] = 100.5
		bad_cases.append(too_big)
		var negative: Dictionary = good.duplicate()
		negative[key] = -1.0
		bad_cases.append(negative)
		var not_a_number: Dictionary = good.duplicate()
		not_a_number[key] = NAN
		bad_cases.append(not_a_number)
	var bad_flag: Dictionary = good.duplicate()
	bad_flag["exhausted"] = "yes"
	bad_cases.append(bad_flag)
	for data: Dictionary in bad_cases:
		assert_false(manager.validate_dict(data), str(data))
		assert_false(manager.from_dict(data), str(data))
	assert_eq(manager.get_stat(HUNGER), 42.0, "unchanged")


func test_a_save_without_the_exhausted_flag_loads() -> void:
	var manager: Node = _make()
	var data: Dictionary = {"health": 80, "energy": 70, "hunger": 60, "hydration": 50}
	assert_true(manager.from_dict(data))
	assert_eq(manager.get_stat(HEALTH), 80.0)
	assert_false(manager.is_exhausted())


func test_a_saved_dead_player_wakes_with_1_health_not_a_loop() -> void:
	var manager: Node = _make()
	var data: Dictionary = {"health": 0.0, "energy": 70.0, "hunger": 60.0,
			"hydration": 50.0, "exhausted": false}
	assert_true(manager.from_dict(data))
	assert_eq(manager.get_stat(HEALTH), 1.0)


func test_new_game_resets_everything() -> void:
	var manager: Node = _make()
	manager.set_stat(ENERGY, 0.2)
	manager.advance(0.1, _activity(true, true))
	assert_true(manager.is_exhausted(), "set up: exhausted")
	manager.set_stat(HEALTH, 5.0)
	manager.reset()
	for stat: StringName in manager.STATS:
		assert_eq(manager.get_stat(stat), 100.0)
	assert_false(manager.is_exhausted())


func test_it_registers_with_the_save_manager_under_its_own_key() -> void:
	var save: Node = load("res://scripts/systems/save_manager.gd").new()
	_nodes.append(save)
	assert_true(save.register(&"survival", _make()))
	assert_false(save.register(&"survival", _make()), "no second registration")


# ---- The free water tap --------------------------------------------------------

func _tap() -> WaterSource:
	var tap := WaterSource.new()
	_nodes.append(tap)
	EconomyManager.reset()
	InventoryManager.reset()
	SurvivalManager.reset()
	return tap


func test_the_tap_lets_a_player_with_no_bottle_drink() -> void:
	var tap: WaterSource = _tap()
	assert_false(InventoryManager.has_bottle())
	assert_eq(tap.get_prompt(), "Water. You are not thirsty.")
	assert_eq(tap.drink_or_refill(), "You are not thirsty.")
	SurvivalManager.set_stat(HYDRATION, 30.0)
	assert_eq(tap.get_prompt(), "Drink water")
	assert_true(tap.drink_or_refill().begins_with("You drank"))
	assert_eq(SurvivalManager.get_stat(HYDRATION), 70.0)
	assert_eq(EconomyManager.balance, 1000, "it is free")


func test_the_tap_refills_an_empty_bottle_first_then_drinks() -> void:
	var tap: WaterSource = _tap()
	assert_true(InventoryManager.buy_item("water_bottle")["ok"])
	SurvivalManager.set_stat(HYDRATION, 20.0)
	assert_true(InventoryManager.use_item("water_bottle")["ok"], "drink it empty")
	assert_false(InventoryManager.is_bottle_full())
	assert_eq(tap.get_prompt(), "Refill your bottle")
	assert_eq(tap.drink_or_refill(), "You refilled your bottle.")
	assert_true(InventoryManager.is_bottle_full())
	assert_eq(SurvivalManager.get_stat(HYDRATION), 70.0, "refilling does not also drink")
	assert_eq(tap.get_prompt(), "Drink water")
	assert_true(tap.drink_or_refill().begins_with("You drank"))
	assert_eq(SurvivalManager.get_stat(HYDRATION), 100.0)
	assert_eq(tap.drink_or_refill(), "Your bottle is full and you are not thirsty.")


func test_a_broke_player_is_never_stuck_without_water() -> void:
	var tap: WaterSource = _tap()
	assert_true(EconomyManager.spend(1000, "spent it all"))
	assert_eq(EconomyManager.balance, 0)
	SurvivalManager.set_stat(HYDRATION, 0.0)
	assert_true(tap.drink_or_refill().begins_with("You drank"))
	assert_true(SurvivalManager.get_stat(HYDRATION) > 0.0)


# ---- The player and the Autoload ----------------------------------------------

## A player standing on a flat floor (or a ramp) in a bare test world.
func _make_world(ramp_degrees: float = 0.0) -> Dictionary:
	PlayerState.reset()
	var map := GameMap.new()
	map.add_to_group("game_map")
	map.half_extent = 100.0
	var spawn := Marker3D.new()
	spawn.add_to_group("spawn_point")
	spawn.position = Vector3(0, 0.5, 20)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 160)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.5, 0)
	floor_body.rotation.x = deg_to_rad(ramp_degrees)
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	for node: Node in [map, spawn, floor_body]:
		root.add_child(node)
		_nodes.append(node)
	var player: PlayerMovement = PlayerScene.instantiate()
	root.add_child(player)
	_nodes.append(player)
	return {"player": player, "tree": root.get_tree()}


func _frames(count: int) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for _i: int in count:
		await tree.physics_frame


func test_nothing_drains_while_the_player_is_disabled_or_the_game_is_paused() -> void:
	var world: Dictionary = _make_world()
	var player: PlayerMovement = world["player"]
	var tree: SceneTree = world["tree"]
	SurvivalManager.reset()
	await _frames(30)
	var hunger_playing: float = SurvivalManager.get_stat(HUNGER)
	assert_true(hunger_playing < 100.0, "the player ticking drains (it is wired up)")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var frozen: Dictionary = SurvivalManager.to_dict()
	await _frames(30)
	assert_eq(SurvivalManager.to_dict(), frozen, "a job, shop or inventory screen drains nothing")
	player.process_mode = Node.PROCESS_MODE_INHERIT
	await _frames(10)
	assert_true(SurvivalManager.get_stat(HUNGER) < hunger_playing, "it resumes")
	tree.paused = true
	var paused: Dictionary = SurvivalManager.to_dict()
	await _frames(30)
	assert_eq(SurvivalManager.to_dict(), paused, "the pause menu drains nothing")
	tree.paused = false


func test_the_player_cannot_sprint_at_zero_energy() -> void:
	var world: Dictionary = _make_world()
	var player: PlayerMovement = world["player"]
	SurvivalManager.reset()
	await _frames(30)
	SurvivalManager.set_stat(ENERGY, 0.0)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(45)
	var walk_speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	assert_true(walk_speed > player.walk_speed * 0.9, "still moving: %.2f" % walk_speed)
	assert_true(walk_speed <= player.walk_speed + 0.05, "only walking: %.2f" % walk_speed)
	SurvivalManager.reset()
	await _frames(45)
	var sprint_speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	assert_true(sprint_speed > player.walk_speed + 1.0, "sprinting with energy: %.2f" % sprint_speed)
	assert_true(SurvivalManager.get_stat(ENERGY) < 100.0, "sprinting used energy")


func test_climbing_a_slope_uses_energy_and_flat_ground_does_not() -> void:
	# Flat: energy recovers while walking.
	var flat: Dictionary = _make_world(0.0)
	SurvivalManager.reset()
	await _frames(30)
	SurvivalManager.set_stat(ENERGY, 50.0)
	Input.action_press("move_forward")
	await _frames(90)
	Input.action_release("move_forward")
	assert_true(SurvivalManager.get_stat(ENERGY) > 50.0, "flat: %.2f" % SurvivalManager.get_stat(ENERGY))
	_cleanup_world()
	# A 12 degree ramp rising toward -Z is a 21% grade.
	var ramp: Dictionary = _make_world(12.0)
	var player: PlayerMovement = ramp["player"]
	player.global_position = Vector3(0, 3.0, 5)
	SurvivalManager.reset()
	await _frames(120)
	SurvivalManager.set_stat(ENERGY, 50.0)
	Input.action_press("move_forward")
	await _frames(90)
	Input.action_release("move_forward")
	assert_true(SurvivalManager.get_stat(ENERGY) < 50.0, "uphill: %.2f" % SurvivalManager.get_stat(ENERGY))


func _cleanup_world() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node) and node.get_parent() != null:
			node.get_parent().remove_child(node)
			node.free()
	_nodes.clear()
