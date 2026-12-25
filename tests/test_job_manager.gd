extends "res://tests/base_test_case.gd"
## JobManager tests. Every test makes its own JobManager and EconomyManager
## (never the Autoloads) and drives time with tick(), so nothing waits.

const JobScript: GDScript = preload("res://scripts/systems/job_manager.gd")
const EconomyScript: GDScript = preload("res://scripts/systems/economy_manager.gd")
const JOB_PATH: String = "res://resources/jobs/cafe_assistant.tres"
const CORRECT: int = JobRules.Outcome.CORRECT
const WRONG: int = JobRules.Outcome.WRONG
const TOO_LATE: int = JobRules.Outcome.TOO_LATE

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _job() -> JobData:
	return load(JOB_PATH)


## A manager with its own economy (balance 1000) and a seeded RNG.
func _make() -> Node:
	var economy: Node = EconomyScript.new()
	var manager: Node = JobScript.new()
	manager.economy = economy
	manager.rng.seed = 7
	_nodes.append(economy)
	_nodes.append(manager)
	return manager


## Serves the waiting customer a right or a wrong tray.
func _answer(manager: Node, right: bool) -> void:
	var wanted: PackedStringArray = manager.get_current_order()
	if right:
		for id: String in wanted:
			assert_true(manager.toggle_product(id))
	else:
		for product: ProductData in _job().products:
			if not wanted.has(product.id):
				assert_true(manager.toggle_product(product.id))
				break
	assert_true(manager.submit_order())


## Plays a whole shift; right[i] says whether customer i gets the right tray.
func _play(manager: Node, right: Array[bool]) -> void:
	for answer: bool in right:
		_answer(manager, answer)
		manager.tick(_job().feedback_seconds + 0.01)


func _capture_summary(manager: Node) -> Array[Dictionary]:
	var captured: Array[Dictionary] = []
	manager.shift_finished.connect(func(summary: Dictionary) -> void: captured.append(summary))
	return captured


func test_perfect_shift_pays_exactly_1500() -> void:
	var manager: Node = _make()
	var summaries: Array[Dictionary] = _capture_summary(manager)
	assert_eq(manager.start_shift(_job()), 1)
	_play(manager, [true, true, true, true, true] as Array[bool])
	assert_eq(manager.economy.balance, 2500)
	assert_eq(summaries.size(), 1)
	assert_eq(summaries[0]["score"], 100)
	assert_eq(summaries[0]["reward"], 1500)
	assert_eq(summaries[0]["correct_orders"], 5)
	assert_eq(summaries[0]["new_balance"], 2500)
	assert_false(manager.is_shift_active())


func test_shift_without_correct_orders_pays_nothing() -> void:
	var manager: Node = _make()
	var summaries: Array[Dictionary] = _capture_summary(manager)
	manager.start_shift(_job())
	_play(manager, [false, false, false, false, false] as Array[bool])
	assert_eq(manager.economy.balance, 1000)
	assert_eq(manager.economy.get_history().size(), 0, "no transaction at all")
	assert_eq(summaries[0]["reward"], 0)
	assert_eq(summaries[0]["score"], 0)


func test_partial_shift_pays_by_score() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	# Only the first order (1 of 9 items) is right: score 11, reward 832.
	_play(manager, [true, false, false, false, false] as Array[bool])
	assert_eq(manager.economy.balance, 1832)
	var done: Array[Dictionary] = manager.get_completed_shifts()
	assert_eq(done[0]["score"], 11)
	assert_eq(done[0]["reward"], 832)


func test_big_orders_are_worth_more() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	# Everything right except the 3-item order: 6 of 9 items, score 66, reward 1245.
	_play(manager, [true, true, true, true, false] as Array[bool])
	assert_eq(manager.economy.balance, 2245)


func test_reward_is_recorded_in_the_economy_history() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	_play(manager, [true, true, true, true, true] as Array[bool])
	var history: Array[Dictionary] = manager.economy.get_history()
	assert_eq(history.size(), 1)
	assert_eq(history[0]["amount"], 1500)


func test_orders_get_bigger_each_customer() -> void:
	var manager: Node = _make()
	var sizes: Array[int] = []
	manager.order_started.connect(func(_i: int, _t: int, wanted: PackedStringArray, _s: float) -> void:
			sizes.append(wanted.size()))
	manager.start_shift(_job())
	_play(manager, [true, true, true, true, true] as Array[bool])
	assert_eq(sizes, [1, 1, 2, 2, 3] as Array[int])


func test_order_time_limits() -> void:
	var manager: Node = _make()
	var limits: Array[float] = []
	manager.order_started.connect(func(_i: int, _t: int, _w: PackedStringArray, limit: float) -> void:
			limits.append(limit))
	manager.start_shift(_job())
	_play(manager, [true, true, true, true, true] as Array[bool])
	assert_eq(limits, [9.0, 9.0, 12.0, 12.0, 15.0] as Array[float])


func test_correct_wrong_and_late_feedback() -> void:
	var manager: Node = _make()
	var outcomes: Array[int] = []
	manager.order_resolved.connect(func(outcome: int, _w: PackedStringArray) -> void:
			outcomes.append(outcome))
	manager.start_shift(_job())
	_answer(manager, true)
	manager.tick(2.0)
	_answer(manager, false)
	manager.tick(2.0)
	manager.tick(100.0)  # customer 3 runs out of time
	assert_eq(outcomes, [CORRECT, WRONG, TOO_LATE] as Array[int])


func test_late_order_counts_as_wrong_for_the_score() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	for index: int in 5:
		manager.tick(100.0)  # the order times out
		manager.tick(100.0)  # the feedback ends
	assert_eq(manager.economy.balance, 1000)
	assert_eq(manager.get_completed_shifts()[0]["reward"], 0)


func test_timer_counts_down_only_while_an_order_waits() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	assert_eq(manager.get_time_left(), 9.0)
	manager.tick(2.5)
	assert_eq(manager.get_time_left(), 6.5)
	_answer(manager, true)
	manager.tick(1.0)  # still showing feedback
	assert_eq(manager.get_state(), JobScript.State.FEEDBACK)
	manager.tick(1.0)  # feedback over (1.5 s)
	assert_eq(manager.get_state(), JobScript.State.ORDER)
	assert_eq(manager.get_time_left(), 9.0, "feedback time must not use up the next order's time")


func test_held_timer_does_not_run() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	manager.set_timer_held(true)
	manager.tick(50.0)
	assert_eq(manager.get_time_left(), 9.0)
	assert_eq(manager.get_state(), JobScript.State.ORDER)
	manager.set_timer_held(false)
	manager.tick(1.0)
	assert_eq(manager.get_time_left(), 8.0)


func test_held_timer_also_stops_feedback() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	_answer(manager, true)
	manager.set_timer_held(true)
	manager.tick(50.0)
	assert_eq(manager.get_state(), JobScript.State.FEEDBACK)


func test_hold_is_cleared_when_the_shift_ends() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	manager.set_timer_held(true)
	manager.cancel_shift()
	assert_false(manager.is_timer_held())
	manager.set_timer_held(true)
	assert_false(manager.is_timer_held(), "nothing to hold without a shift")
	manager.start_shift(_job())
	assert_false(manager.is_timer_held())


func test_a_long_frame_cannot_make_an_order_late() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	manager._process(30.0)
	assert_eq(manager.get_time_left(), 9.0 - JobScript.MAX_FRAME_DELTA)
	assert_eq(manager.get_state(), JobScript.State.ORDER)


func test_serving_twice_quickly_counts_once() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	for id: String in manager.get_current_order():
		manager.toggle_product(id)
	assert_true(manager.submit_order())
	assert_false(manager.submit_order(), "second press while the answer is shown")
	assert_false(manager.toggle_product("plain_tea"), "no picking during feedback")
	assert_eq(manager.get_state(), JobScript.State.FEEDBACK)


func test_empty_tray_is_refused_and_costs_nothing() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	assert_false(manager.submit_order())
	assert_eq(manager.get_state(), JobScript.State.ORDER)
	assert_eq(manager.get_time_left(), 9.0)


func test_toggle_adds_and_removes_and_refuses_unknown_products() -> void:
	var manager: Node = _make()
	assert_false(manager.toggle_product("plain_tea"), "no shift yet")
	manager.start_shift(_job())
	assert_false(manager.toggle_product("pizza"))
	assert_true(manager.toggle_product("plain_tea"))
	assert_eq(manager.get_tray(), PackedStringArray(["plain_tea"]))
	assert_true(manager.toggle_product("plain_tea"))
	assert_eq(manager.get_tray(), PackedStringArray())


func test_tray_is_empty_for_each_new_customer() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	_answer(manager, false)
	manager.tick(2.0)
	assert_eq(manager.get_tray(), PackedStringArray())


func test_nothing_can_be_served_or_paid_after_the_shift_ends() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	_play(manager, [true, true, true, true, true] as Array[bool])
	assert_eq(manager.economy.balance, 2500)
	assert_false(manager.submit_order())
	assert_false(manager.toggle_product("plain_tea"))
	assert_false(manager.cancel_shift())
	manager.tick(100.0)
	assert_eq(manager.economy.balance, 2500, "paid only once")
	assert_eq(manager.get_completed_shifts().size(), 1)


func test_cancel_pays_nothing_and_records_nothing() -> void:
	var manager: Node = _make()
	var cancelled: Array[bool] = []
	manager.shift_cancelled.connect(func() -> void: cancelled.append(true))
	manager.start_shift(_job())
	_answer(manager, true)
	manager.tick(2.0)
	_answer(manager, true)
	assert_true(manager.cancel_shift())
	assert_eq(cancelled.size(), 1)
	assert_eq(manager.economy.balance, 1000)
	assert_eq(manager.get_completed_shifts().size(), 0)
	assert_false(manager.is_shift_active())
	manager.tick(100.0)
	assert_eq(manager.economy.balance, 1000)


func test_cancel_during_the_last_answer_pays_nothing() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	_play(manager, [true, true, true, true] as Array[bool])
	_answer(manager, true)  # last answer is showing
	assert_true(manager.cancel_shift())
	assert_eq(manager.economy.balance, 1000)


func test_second_start_is_refused_while_a_shift_runs() -> void:
	var manager: Node = _make()
	assert_eq(manager.start_shift(_job()), 1)
	assert_eq(manager.start_shift(_job()), 0)
	_answer(manager, true)
	assert_eq(manager.start_shift(_job()), 0, "also while the answer is shown")


func test_invalid_job_is_refused() -> void:
	var manager: Node = _make()
	assert_eq(manager.start_shift(null), 0)
	assert_eq(manager.start_shift(JobData.new()), 0)
	assert_false(manager.is_shift_active())


func test_shift_ids_are_unique_even_after_a_cancel() -> void:
	var manager: Node = _make()
	assert_eq(manager.start_shift(_job()), 1)
	manager.cancel_shift()
	assert_eq(manager.start_shift(_job()), 2)
	_play(manager, [true, true, true, true, true] as Array[bool])
	assert_eq(manager.start_shift(_job()), 3)
	manager.cancel_shift()
	var ids: Array[int] = []
	for entry: Dictionary in manager.get_completed_shifts():
		ids.append(entry["id"])
	assert_eq(ids, [2] as Array[int])


func test_job_completed_signal_carries_the_reward() -> void:
	var manager: Node = _make()
	var rewards: Array[int] = []
	manager.job_completed.connect(func(_id: String, reward: int) -> void: rewards.append(reward))
	manager.start_shift(_job())
	_play(manager, [true, true, true, true, true] as Array[bool])
	assert_eq(rewards, [1500] as Array[int])


func test_completed_list_keeps_only_the_latest_50() -> void:
	var manager: Node = _make()
	for index: int in 55:
		manager.start_shift(_job())
		_play(manager, [false, false, false, false, false] as Array[bool])
	var done: Array[Dictionary] = manager.get_completed_shifts()
	assert_eq(done.size(), 50)
	assert_eq(done[0]["id"], 6)
	assert_eq(done[49]["id"], 55)


func test_manager_is_pausable_so_pausing_stops_the_timer() -> void:
	var manager: Node = _make()
	assert_eq(manager.process_mode, Node.PROCESS_MODE_PAUSABLE)
	var autoload: Node = Engine.get_main_loop().root.get_node_or_null("JobManager")
	assert_true(autoload != null, "JobManager Autoload is missing")
	if autoload != null:
		assert_eq(autoload.process_mode, Node.PROCESS_MODE_PAUSABLE)


# ---- Saving ----------------------------------------------------------------

func test_round_trip_through_json() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	_play(manager, [true, true, true, true, true] as Array[bool])
	manager.start_shift(_job())
	_play(manager, [true, false, false, false, false] as Array[bool])
	var text: String = JSON.stringify(manager.to_dict())
	var json: JSON = JSON.new()
	assert_eq(json.parse(text), OK)
	var other: Node = _make()
	assert_true(other.validate_dict(json.data))
	assert_true(other.from_dict(json.data))
	assert_eq(other.get_completed_shifts(), manager.get_completed_shifts())
	assert_eq(other.start_shift(_job()), 3, "ids continue after loading")
	assert_eq(typeof(other.get_completed_shifts()[0]["reward"]), TYPE_INT)


func test_running_shift_is_not_saved() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	_answer(manager, true)
	var data: Dictionary = manager.to_dict()
	assert_eq(data["completed"], [])
	assert_eq(data.keys().size(), 2, "only the counter and the completed shifts")


func test_loading_cancels_a_running_shift() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	assert_true(manager.from_dict({"next_shift_id": 4, "completed": []}))
	assert_false(manager.is_shift_active())
	assert_eq(manager.economy.balance, 1000)
	manager.start_shift(_job())
	assert_eq(manager.get_state(), JobScript.State.ORDER)
	manager.reset()
	assert_false(manager.is_shift_active())
	assert_eq(manager.start_shift(_job()), 1, "reset starts the ids again")


func test_bad_save_data_is_rejected_and_changes_nothing() -> void:
	var manager: Node = _make()
	manager.start_shift(_job())
	_play(manager, [true, true, true, true, true] as Array[bool])
	var before: Dictionary = manager.to_dict()
	var entry: Dictionary = {"id": 1, "job_id": "cafe_assistant", "score": 100, "reward": 1500}
	var bad: Array[Dictionary] = [
		{},
		{"next_shift_id": 2},
		{"completed": []},
		{"next_shift_id": 0, "completed": []},
		{"next_shift_id": 2.5, "completed": []},
		{"next_shift_id": "2", "completed": []},
		{"next_shift_id": 2, "completed": "x"},
		{"next_shift_id": 2, "completed": [5]},
		{"next_shift_id": 1, "completed": [entry]},
		{"next_shift_id": 2, "completed": [entry, entry]},
		{"next_shift_id": 2, "completed": [{"id": 1, "job_id": "", "score": 1, "reward": 1}]},
		{"next_shift_id": 2, "completed": [{"id": 1, "job_id": "x", "score": 101, "reward": 1}]},
		{"next_shift_id": 2, "completed": [{"id": 1, "job_id": "x", "score": 1, "reward": -1}]},
		{"next_shift_id": 2, "completed": [{"id": 1, "job_id": "x", "score": 1, "reward": 1.5}]},
		{"next_shift_id": 2, "completed": [{"id": 1, "job_id": "x", "score": 1, "reward": 2000000}]},
		{"next_shift_id": 2, "completed": [{"id": 0, "job_id": "x", "score": 1, "reward": 1}]},
	]
	for data: Dictionary in bad:
		assert_false(manager.validate_dict(data), "validate accepted %s" % var_to_str(data))
		assert_false(manager.from_dict(data), "from_dict accepted %s" % var_to_str(data))
	var too_many: Array = []
	for index: int in 51:
		too_many.append({"id": index + 1, "job_id": "x", "score": 1, "reward": 1})
	assert_false(manager.from_dict({"next_shift_id": 100, "completed": too_many}))
	assert_eq(manager.to_dict(), before)


func test_whole_floats_from_json_are_accepted() -> void:
	var manager: Node = _make()
	var data: Dictionary = {"next_shift_id": 3.0, "completed": [
			{"id": 2.0, "job_id": "cafe_assistant", "score": 100.0, "reward": 1500.0}]}
	assert_true(manager.from_dict(data))
	assert_eq(manager.get_completed_shifts()[0]["reward"], 1500)
	assert_eq(typeof(manager.get_completed_shifts()[0]["id"]), TYPE_INT)


func test_autoload_exists_and_starts_clean() -> void:
	var autoload: Node = Engine.get_main_loop().root.get_node_or_null("JobManager")
	assert_true(autoload != null, "JobManager Autoload is missing")
	if autoload == null:
		return
	autoload.reset()
	assert_false(autoload.is_shift_active())
	assert_eq(autoload.get_completed_shifts().size(), 0)


func test_cannot_quit_during_feedback_of_the_last_order() -> void:
	var manager: Node = _make()
	assert_false(manager.can_quit_shift())
	assert_true(manager.start_shift(_job()) > 0)
	assert_true(manager.can_quit_shift())
	var orders: int = _job().order_item_counts.size()
	for index: int in orders - 1:
		_answer(manager, true)
		assert_true(manager.can_quit_shift(), "feedback of order %d" % index)
		manager.tick(_job().feedback_seconds + 0.01)
	_answer(manager, true)
	assert_false(manager.can_quit_shift())
