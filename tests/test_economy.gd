extends "res://tests/base_test_case.gd"
## Economy tests. Every test makes its own EconomyManager (not the Autoload)
## so tests never share state. teardown() frees every instance.

const EconomyScript: GDScript = preload("res://scripts/systems/economy_manager.gd")

var _instances: Array[Node] = []
var _signal_balances: Array[int] = []


func teardown() -> void:
	for instance: Node in _instances:
		instance.free()
	_instances.clear()


func _make() -> Node:
	var manager: Node = EconomyScript.new()
	_instances.append(manager)
	return manager


func _record_signals(manager: Node) -> void:
	manager.money_changed.connect(func(new_balance: int) -> void:
		_signal_balances.append(new_balance))


func test_starting_balance_is_1000() -> void:
	var manager: Node = _make()
	assert_eq(manager.balance, 1000)
	assert_eq(manager.get_history().size(), 0)


func test_earn_adds_and_records() -> void:
	var manager: Node = _make()
	_record_signals(manager)
	assert_true(manager.earn(300, "shift"))
	assert_eq(manager.balance, 1300)
	assert_eq(_signal_balances, [1300] as Array[int])
	var history: Array[Dictionary] = manager.get_history()
	assert_eq(history.size(), 1)
	assert_eq(history[0]["amount"], 300)
	assert_eq(history[0]["reason"], "shift")
	assert_eq(history[0]["balance_after"], 1300)


func test_spend_subtracts_and_records() -> void:
	var manager: Node = _make()
	_record_signals(manager)
	assert_true(manager.spend(400, "snack"))
	assert_eq(manager.balance, 600)
	assert_eq(_signal_balances, [600] as Array[int])
	var entry: Dictionary = manager.get_history()[0]
	assert_eq(entry["amount"], -400)
	assert_eq(entry["balance_after"], 600)


func test_spend_exact_balance() -> void:
	var manager: Node = _make()
	assert_true(manager.can_afford(1000))
	assert_true(manager.spend(1000, "everything"))
	assert_eq(manager.balance, 0)


func test_too_expensive_is_refused() -> void:
	var manager: Node = _make()
	_record_signals(manager)
	assert_false(manager.can_afford(1001))
	assert_false(manager.spend(1001, "too much"))
	assert_eq(manager.balance, 1000)
	assert_eq(manager.get_history().size(), 0)
	assert_eq(_signal_balances.size(), 0)


func test_invalid_amounts_are_refused() -> void:
	var manager: Node = _make()
	_record_signals(manager)
	for amount: int in [0, -1, -500]:
		assert_false(manager.earn(amount, "bad"), "earn %d" % amount)
		assert_false(manager.spend(amount, "bad"), "spend %d" % amount)
		assert_false(manager.can_afford(amount), "can_afford %d" % amount)
	assert_eq(manager.balance, 1000)
	assert_eq(manager.get_history().size(), 0)
	assert_eq(_signal_balances.size(), 0)


func test_balance_is_read_only() -> void:
	var manager: Node = _make()
	# Assigning logs an error (expected) and must not change the balance.
	manager.set("balance", 999999)
	assert_eq(manager.balance, 1000)


func test_history_ids_are_unique_and_increasing() -> void:
	var manager: Node = _make()
	manager.earn(10, "a")
	manager.spend(5, "b")
	manager.earn(1, "c")
	var history: Array[Dictionary] = manager.get_history()
	assert_eq(history[0]["id"], 1)
	assert_eq(history[1]["id"], 2)
	assert_eq(history[2]["id"], 3)


func test_history_is_capped_at_200() -> void:
	var manager: Node = _make()
	for i: int in 250:
		manager.earn(1, "tick")
	var history: Array[Dictionary] = manager.get_history()
	assert_eq(history.size(), 200)
	assert_eq(history[0]["id"], 51)
	assert_eq(history[199]["id"], 250)
	assert_eq(manager.balance, 1250)


func test_get_history_returns_a_copy() -> void:
	var manager: Node = _make()
	manager.earn(10, "a")
	var copy: Array[Dictionary] = manager.get_history()
	copy.clear()
	assert_eq(manager.get_history().size(), 1)


func test_round_trip_through_json() -> void:
	var source: Node = _make()
	source.earn(500, "shift")
	source.spend(120, "snack")
	var json_text: String = JSON.stringify(source.to_dict())
	var parsed: Variant = JSON.parse_string(json_text)
	assert_true(parsed is Dictionary, "JSON parses to a Dictionary")
	var target: Node = _make()
	_record_signals(target)
	assert_true(target.from_dict(parsed))
	assert_eq(target.balance, 1380)
	assert_eq(target.get_history(), source.get_history())
	assert_eq(_signal_balances, [1380] as Array[int])
	# next_id continues after load.
	target.earn(1, "after load")
	assert_eq(target.get_history()[2]["id"], 3)


func test_from_dict_accepts_whole_floats() -> void:
	var manager: Node = _make()
	var data: Dictionary = {
		"balance": 1000.0, "next_id": 2.0,
		"history": [{"id": 1.0, "amount": 5.0, "reason": "x", "balance_after": 1000.0}],
	}
	assert_true(manager.from_dict(data))
	assert_eq(manager.balance, 1000)
	assert_eq(manager.get_history()[0]["id"], 1)


func test_from_dict_rejects_bad_data() -> void:
	var entry: Dictionary = {"id": 1, "amount": 5, "reason": "x", "balance_after": 5}
	var bad_cases: Array[Dictionary] = [
		{},
		{"balance": 10.5, "next_id": 1, "history": []},
		{"balance": "10", "next_id": 1, "history": []},
		{"balance": -1, "next_id": 1, "history": []},
		{"balance": 10, "next_id": 1, "history": "no"},
		{"balance": 10, "next_id": 1, "history": [entry]},  # next_id not above id 1
		{"balance": 10, "next_id": 5, "history": [entry, entry]},  # duplicate id
		{"balance": 10, "next_id": 5, "history": [{"id": 1, "amount": 5.5, "reason": "x", "balance_after": 5}]},
		{"balance": 10, "next_id": 5, "history": [{"id": 1, "amount": 0, "reason": "x", "balance_after": 5}]},
		{"balance": 10, "next_id": 5, "history": [{"id": 1, "amount": 5, "reason": 7, "balance_after": 5}]},
		{"balance": 10, "next_id": 5, "history": [{"id": 1, "amount": 5, "reason": "x", "balance_after": -5}]},
		{"balance": 10, "next_id": 5, "history": ["nope"]},
	]
	for i: int in bad_cases.size():
		var manager: Node = _make()
		manager.earn(7, "before")
		_signal_balances.clear()
		assert_false(manager.from_dict(bad_cases[i]), "case %d accepted" % i)
		assert_eq(manager.balance, 1007, "case %d changed balance" % i)
		assert_eq(manager.get_history().size(), 1, "case %d changed history" % i)
		assert_eq(_signal_balances.size(), 0, "case %d emitted" % i)


func test_validate_dict_changes_nothing() -> void:
	var manager: Node = _make()
	manager.earn(7, "before")
	_signal_balances.clear()
	_record_signals(manager)
	var good: Dictionary = {"balance": 50, "next_id": 1, "history": []}
	assert_true(manager.validate_dict(good))
	assert_false(manager.validate_dict({"balance": "x"}))
	assert_eq(manager.balance, 1007)
	assert_eq(manager.get_history().size(), 1)
	assert_eq(_signal_balances.size(), 0)


func test_from_dict_rejects_oversized_history() -> void:
	var manager: Node = _make()
	var history: Array = []
	for i: int in 201:
		history.append({"id": i + 1, "amount": 1, "reason": "x", "balance_after": 1})
	assert_false(manager.from_dict({"balance": 1, "next_id": 300, "history": history}))


func test_format_money() -> void:
	var manager: Node = _make()
	assert_eq(manager.format_money(0), "Rs. 0")
	assert_eq(manager.format_money(999), "Rs. 999")
	assert_eq(manager.format_money(1000), "Rs. 1,000")
	assert_eq(manager.format_money(1250000), "Rs. 1,250,000")


func test_autoload_exists_and_reset_restores_new_game_state() -> void:
	var autoload: Node = Engine.get_main_loop().root.get_node_or_null("EconomyManager")
	assert_true(autoload != null, "EconomyManager Autoload is missing")
	if autoload == null:
		return
	autoload.reset()
	autoload.earn(500, "test")
	autoload.spend(100, "test")
	autoload.reset()
	assert_eq(autoload.balance, 1000)
	assert_eq(autoload.get_history().size(), 0)
	assert_true(autoload.earn(1, "test"))
	assert_eq(autoload.get_history()[0]["id"], 1, "id counter was reset")
	autoload.reset()
