extends "res://tests/base_test_case.gd"
## Inventory tests. Every test makes its own InventoryManager and EconomyManager
## (never the Autoloads). Save-file tests use a SaveManager pointed at
## user://tests/, so the real save is never touched.

const InventoryScript: GDScript = preload("res://scripts/systems/inventory_manager.gd")
const EconomyScript: GDScript = preload("res://scripts/systems/economy_manager.gd")
const SaveScript: GDScript = preload("res://scripts/systems/save_manager.gd")
const SurvivalScript: GDScript = preload("res://scripts/systems/survival_manager.gd")
const TEST_PATH: String = "user://tests/save.json"
const BACK: int = ItemData.Slot.BACK
const FEET: int = ItemData.Slot.FEET
const HAND: int = ItemData.Slot.HAND

var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()
	for file_name: String in ["save.json", "save.backup.json", "save.tmp"]:
		var path: String = "user://tests/" + file_name
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## A manager with its own economy. The balance starts at 100,000, so tests that
## are not about money never run out.
func _make(balance: int = 100000) -> Node:
	var economy: Node = EconomyScript.new()
	economy.reset()
	if balance > 1000:
		economy.earn(balance - 1000, "test money")
	elif balance < 1000:
		economy.spend(1000 - balance, "test spending")
	var manager: Node = InventoryScript.new()
	manager.economy = economy
	manager.survival = SurvivalScript.new()
	_nodes.append(manager.survival)
	_nodes.append(economy)
	_nodes.append(manager)
	return manager


func _buy(manager: Node, item_id: String, times: int = 1) -> void:
	for index: int in times:
		var result: Dictionary = manager.buy_item(item_id)
		assert_true(result["ok"], "buying %s: %s" % [item_id, result["message"]])


func _balance(manager: Node) -> int:
	return manager.economy.balance


## What the player has, money included, to prove a refusal changed nothing.
func _snapshot(manager: Node) -> Dictionary:
	return {"inventory": manager.to_dict(), "balance": _balance(manager),
			"history": manager.economy.get_history().size()}


## 2,800 g carried with no backpack: a bottle, 2 food and 2 water.
func _carry_2800(manager: Node) -> void:
	_buy(manager, "water_bottle")
	_buy(manager, "food_pack", 2)
	_buy(manager, "water", 2)
	assert_eq(manager.get_weight(), 2800)


# ---- Catalog ---------------------------------------------------------------

func test_catalog_matches_the_step_list() -> void:
	var expected: Dictionary = {
		"small_backpack": 2500, "hiking_shoes": 4000, "water_bottle": 500,
		"flashlight": 1000, "tent": 6000, "first_aid_kit": 1200,
		"food_pack": 300, "water": 150,
	}
	var items: Array[ItemData] = ItemCatalog.all()
	assert_eq(items.size(), expected.size())
	for item: ItemData in items:
		assert_true(expected.has(item.id), "unexpected item %s" % item.id)
		assert_eq(item.price, expected[item.id], item.id)
		assert_true(item.weight > 0, "%s needs a weight" % item.id)
		assert_eq(typeof(item.weight), TYPE_INT)
	for item_id: String in ["food_pack", "water", "first_aid_kit"]:
		assert_true(ItemCatalog.get_item(item_id).stackable, item_id)
	for item_id: String in ["small_backpack", "hiking_shoes", "water_bottle", "flashlight", "tent"]:
		assert_false(ItemCatalog.get_item(item_id).stackable, item_id)
	assert_eq(ItemCatalog.get_item("small_backpack").equip_slot, ItemData.Slot.BACK)
	assert_eq(ItemCatalog.get_item("hiking_shoes").equip_slot, ItemData.Slot.FEET)
	assert_eq(ItemCatalog.get_item("flashlight").equip_slot, ItemData.Slot.HAND)
	assert_true(ItemCatalog.get_item("nonsense") == null)


func test_bottle_weighs_1000_grams_full_or_empty() -> void:
	assert_eq(ItemCatalog.get_item("water_bottle").weight, 1000)
	var manager: Node = _make()
	_buy(manager, "water_bottle")
	assert_true(manager.is_bottle_full())
	assert_eq(manager.get_weight(), 1000)
	assert_true(manager.set_bottle_full(false))
	assert_false(manager.is_bottle_full())
	assert_eq(manager.get_weight(), 1000, "an empty bottle weighs the same")
	assert_true(manager.set_bottle_full(true))
	assert_eq(manager.get_weight(), 1000)


func test_bottle_cannot_be_filled_without_owning_one() -> void:
	var manager: Node = _make()
	assert_false(manager.set_bottle_full(false))
	assert_true(manager.is_bottle_full())


# ---- Buying ----------------------------------------------------------------

func test_buy_pays_and_adds() -> void:
	var manager: Node = _make(10000)
	var result: Dictionary = manager.buy_item("water_bottle")
	assert_true(result["ok"])
	assert_eq(_balance(manager), 9500)
	assert_eq(manager.get_quantity("water_bottle"), 1)
	assert_eq(manager.get_weight(), 1000)


func test_buy_without_enough_money_changes_nothing() -> void:
	var manager: Node = _make(499)
	var before: Dictionary = _snapshot(manager)
	var result: Dictionary = manager.buy_item("water_bottle")
	assert_false(result["ok"])
	assert_true(String(result["message"]).contains("Not enough money"), result["message"])
	assert_eq(_snapshot(manager), before)


func test_buy_without_space_changes_nothing() -> void:
	var manager: Node = _make()
	_carry_2800(manager)
	var before: Dictionary = _snapshot(manager)
	var result: Dictionary = manager.buy_item("food_pack")
	assert_false(result["ok"])
	assert_true(String(result["message"]).contains("Not enough room"), result["message"])
	assert_eq(_snapshot(manager), before)


func test_unknown_item_is_refused() -> void:
	var manager: Node = _make()
	var before: Dictionary = _snapshot(manager)
	assert_false(manager.buy_item("gold_bar")["ok"])
	assert_eq(_snapshot(manager), before)


func test_signals_follow_a_purchase() -> void:
	var manager: Node = _make()
	var log: Array[String] = []
	manager.item_added.connect(func(item_id: String, quantity: int) -> void:
			log.append("added %s %d" % [item_id, quantity]))
	manager.equipment_changed.connect(func(slot: int, item_id: String) -> void:
			log.append("equip %d %s" % [slot, item_id]))
	_buy(manager, "flashlight")
	assert_eq(log, ["added flashlight 1", "equip %d flashlight" % HAND] as Array[String])
	# A refused buy emits nothing.
	log.clear()
	manager.buy_item("flashlight")
	assert_eq(log.size(), 0)


# ---- Change 1: equip slot items are equipped at once -----------------------

func test_buying_an_equip_item_equips_it_straight_away() -> void:
	var manager: Node = _make()
	var result: Dictionary = manager.buy_item("small_backpack")
	assert_true(result["ok"])
	assert_true(manager.is_equipped("small_backpack"))
	assert_eq(manager.get_equipped_id(BACK), "small_backpack")
	assert_eq(manager.get_quantity("small_backpack"), 0, "not carried")
	assert_eq(manager.get_weight(), 0, "equipped items use no capacity")
	assert_eq(manager.get_capacity(), 3000 + 7000)
	_buy(manager, "hiking_shoes")
	_buy(manager, "flashlight")
	assert_eq(manager.get_equipped_id(FEET), "hiking_shoes")
	assert_eq(manager.get_equipped_id(HAND), "flashlight")
	assert_eq(manager.get_weight(), 0)


func test_backpack_can_be_bought_while_carrying_2800_grams() -> void:
	var manager: Node = _make()
	_carry_2800(manager)
	# Without the equip-first rule the backpack (800 g) would not fit: 3,600 g.
	var result: Dictionary = manager.buy_item("small_backpack")
	assert_true(result["ok"], result["message"])
	assert_eq(manager.get_equipped_id(BACK), "small_backpack")
	assert_eq(manager.get_weight(), 2800)
	assert_eq(manager.get_capacity(), 10000)


func test_equip_item_in_a_full_bag_is_still_bought() -> void:
	var manager: Node = _make()
	_carry_2800(manager)
	_buy(manager, "hiking_shoes")
	_buy(manager, "flashlight")
	assert_eq(manager.get_weight(), 2800)


# ---- Change 2 and 3: backpack, tent ---------------------------------------

func test_tent_without_a_backpack_is_refused_with_a_clear_message() -> void:
	var manager: Node = _make()
	var before: Dictionary = _snapshot(manager)
	var result: Dictionary = manager.buy_item("tent")
	assert_false(result["ok"])
	assert_true(String(result["message"]).contains("Small Backpack"), result["message"])
	assert_eq(_snapshot(manager), before)


func test_tent_with_an_unequipped_backpack_says_equip_it_first() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	assert_true(manager.unequip("small_backpack")["ok"])
	assert_eq(manager.get_quantity("small_backpack"), 1)
	var before: Dictionary = _snapshot(manager)
	var result: Dictionary = manager.buy_item("tent")
	assert_false(result["ok"])
	assert_eq(result["message"], "Equip your Small Backpack first.")
	assert_eq(_snapshot(manager), before)
	# After equipping it, the same purchase works.
	assert_true(manager.equip("small_backpack")["ok"])
	assert_true(manager.buy_item("tent")["ok"])
	assert_eq(manager.get_quantity("tent"), 1)


func test_tent_is_fine_with_the_backpack_equipped() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	_buy(manager, "tent")
	assert_eq(manager.get_weight(), 3500)


func test_unequipping_the_backpack_counts_its_own_weight() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	_buy(manager, "water_bottle")
	_buy(manager, "food_pack", 4)
	# The rest weighs 2,600 g, under the 3,000 g base. With the backpack's own
	# 800 g it is 3,400 g, which does not fit.
	assert_eq(manager.get_weight(), 2600)
	var before: Dictionary = _snapshot(manager)
	var result: Dictionary = manager.unequip("small_backpack")
	assert_false(result["ok"])
	assert_eq(_snapshot(manager), before)
	assert_true(manager.is_equipped("small_backpack"))


func test_unequipping_the_backpack_works_when_everything_fits() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	_buy(manager, "water_bottle")
	_buy(manager, "food_pack", 3)
	# 2,200 g + 800 g = exactly 3,000 g.
	assert_true(manager.unequip("small_backpack")["ok"])
	assert_eq(manager.get_weight(), 3000)
	assert_eq(manager.get_capacity(), 3000)


func test_dropping_the_backpack_is_refused_if_the_rest_does_not_fit() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	_buy(manager, "tent")
	var before: Dictionary = _snapshot(manager)
	assert_false(manager.drop("small_backpack")["ok"])
	assert_eq(_snapshot(manager), before)
	assert_false(manager.unequip("small_backpack")["ok"])
	assert_eq(_snapshot(manager), before)


func test_dropping_the_backpack_counts_only_the_rest() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	_buy(manager, "water_bottle")
	_buy(manager, "food_pack", 4)
	# The pack is gone after the drop, so only the 2,600 g must fit.
	assert_true(manager.drop("small_backpack")["ok"])
	assert_false(manager.has_item("small_backpack"))
	assert_eq(manager.get_capacity(), 3000)


# ---- Stacking --------------------------------------------------------------

func test_only_food_water_and_first_aid_stack() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	_buy(manager, "food_pack", 2)
	_buy(manager, "water", 2)
	_buy(manager, "first_aid_kit", 2)
	assert_eq(manager.get_quantity("food_pack"), 2)
	assert_eq(manager.get_quantity("water"), 2)
	assert_eq(manager.get_quantity("first_aid_kit"), 2)


func test_second_copy_of_a_single_item_is_refused() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	_buy(manager, "water_bottle")
	_buy(manager, "tent")
	for item_id: String in ["small_backpack", "water_bottle", "tent"]:
		var before: Dictionary = _snapshot(manager)
		var result: Dictionary = manager.buy_item(item_id)
		assert_false(result["ok"], item_id)
		assert_true(String(result["message"]).contains("already have"), result["message"])
		assert_eq(_snapshot(manager), before, item_id)


func test_stack_limit_is_enforced() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	var limit: int = ItemCatalog.settings().max_stack
	_buy(manager, "food_pack", limit)
	var before: Dictionary = _snapshot(manager)
	var result: Dictionary = manager.buy_item("food_pack")
	assert_false(result["ok"])
	assert_true(String(result["message"]).contains("cannot carry more"), result["message"])
	assert_eq(_snapshot(manager), before)


# ---- Equip, unequip, drop --------------------------------------------------

func test_equip_and_unequip_move_items_between_bag_and_slot() -> void:
	var manager: Node = _make()
	_buy(manager, "flashlight")
	assert_true(manager.unequip("flashlight")["ok"])
	assert_eq(manager.get_quantity("flashlight"), 1)
	assert_eq(manager.get_weight(), 300)
	assert_eq(manager.get_equipped_id(HAND), "")
	assert_true(manager.equip("flashlight")["ok"])
	assert_eq(manager.get_quantity("flashlight"), 0)
	assert_eq(manager.get_weight(), 0)
	assert_false(manager.equip("flashlight")["ok"], "already equipped")
	assert_false(manager.equip("tent")["ok"], "not owned")
	assert_false(manager.unequip("hiking_shoes")["ok"], "not equipped")


func test_things_that_cannot_be_equipped_are_refused() -> void:
	var manager: Node = _make()
	_buy(manager, "food_pack")
	var before: Dictionary = _snapshot(manager)
	assert_false(manager.equip("food_pack")["ok"])
	assert_eq(_snapshot(manager), before)


func test_unequip_is_refused_when_the_bag_is_full() -> void:
	var manager: Node = _make()
	_buy(manager, "flashlight")
	_carry_2800(manager)
	var before: Dictionary = _snapshot(manager)
	assert_false(manager.unequip("flashlight")["ok"])
	assert_eq(_snapshot(manager), before)


func test_drop_removes_one_unit() -> void:
	var manager: Node = _make()
	_buy(manager, "food_pack", 3)
	assert_true(manager.drop("food_pack")["ok"])
	assert_eq(manager.get_quantity("food_pack"), 2)
	assert_eq(manager.get_weight(), 800)
	assert_false(manager.drop("tent")["ok"], "not owned")


func test_drop_works_on_an_equipped_item() -> void:
	var manager: Node = _make()
	_buy(manager, "hiking_shoes")
	assert_true(manager.drop("hiking_shoes")["ok"])
	assert_false(manager.has_item("hiking_shoes"))
	# The money is not refunded, and the shoes can be bought again.
	assert_true(manager.buy_item("hiking_shoes")["ok"])


func test_dropping_the_bottle_makes_the_next_one_full() -> void:
	var manager: Node = _make()
	_buy(manager, "water_bottle")
	manager.set_bottle_full(false)
	assert_true(manager.drop("water_bottle")["ok"])
	_buy(manager, "water_bottle")
	assert_true(manager.is_bottle_full())


# ---- Use -------------------------------------------------------------------

func test_use_at_zero_quantity_is_refused() -> void:
	var manager: Node = _make()
	var before: Dictionary = _snapshot(manager)
	var result: Dictionary = manager.use_item("food_pack")
	assert_false(result["ok"])
	assert_true(String(result["message"]).contains("do not have"), result["message"])
	assert_eq(_snapshot(manager), before)


func test_food_water_and_first_aid_restore_their_stat_and_are_consumed() -> void:
	var manager: Node = _make()
	var survival: Node = manager.survival
	_buy(manager, "first_aid_kit")
	_buy(manager, "food_pack", 2)
	_buy(manager, "water")
	survival.set_stat(&"health", 30.0)
	survival.set_stat(&"hunger", 40.0)
	survival.set_stat(&"hydration", 50.0)
	assert_true(manager.use_item("first_aid_kit")["ok"])
	assert_eq(survival.get_stat(&"health"), 70.0)
	assert_eq(manager.get_quantity("first_aid_kit"), 0)
	assert_true(manager.use_item("food_pack")["ok"])
	assert_eq(survival.get_stat(&"hunger"), 75.0)
	assert_eq(manager.get_quantity("food_pack"), 1)
	assert_true(manager.use_item("water")["ok"])
	assert_eq(survival.get_stat(&"hydration"), 80.0)
	assert_eq(manager.get_quantity("water"), 0)
	assert_false(manager.use_item("water")["ok"], "none left")


func test_using_never_goes_above_100() -> void:
	var manager: Node = _make()
	_buy(manager, "food_pack")
	manager.survival.set_stat(&"hunger", 90.0)
	assert_true(manager.use_item("food_pack")["ok"])
	assert_eq(manager.survival.get_stat(&"hunger"), 100.0)


func test_an_item_is_not_wasted_when_its_stat_is_full() -> void:
	var manager: Node = _make()
	for item_id: String in ["first_aid_kit", "food_pack", "water"]:
		_buy(manager, item_id)
	for item_id: String in ["first_aid_kit", "food_pack", "water"]:
		var before: Dictionary = _snapshot(manager)
		var result: Dictionary = manager.use_item(item_id)
		assert_false(result["ok"], item_id)
		assert_true(String(result["message"]).contains("already full"), result["message"])
		assert_eq(_snapshot(manager), before, "%s must not be spent" % item_id)
		assert_false(manager.can_use(item_id)["ok"])


func test_the_bottle_is_a_drink_that_needs_water_in_it() -> void:
	var manager: Node = _make()
	_buy(manager, "water_bottle")
	var survival: Node = manager.survival
	var before: Dictionary = _snapshot(manager)
	assert_false(manager.use_item("water_bottle")["ok"], "not thirsty")
	assert_eq(_snapshot(manager), before, "a full bottle is not wasted")
	survival.set_stat(&"hydration", 20.0)
	var result: Dictionary = manager.use_item("water_bottle")
	assert_true(result["ok"], result["message"])
	assert_eq(survival.get_stat(&"hydration"), 70.0)
	assert_false(manager.is_bottle_full(), "empty after drinking")
	assert_eq(manager.get_quantity("water_bottle"), 1, "the bottle is kept")
	var empty: Dictionary = manager.use_item("water_bottle")
	assert_false(empty["ok"])
	assert_true(String(empty["message"]).contains("empty"), empty["message"])
	manager.set_bottle_full(true)
	assert_true(manager.use_item("water_bottle")["ok"], "works again after a refill")


func test_things_that_are_not_consumables_cannot_be_used() -> void:
	var manager: Node = _make()
	_buy(manager, "flashlight")
	assert_false(manager.use_item("flashlight")["ok"])
	assert_false(manager.use_item("nothing")["ok"])


func test_shoes_set_the_uphill_multiplier() -> void:
	var manager: Node = _make()
	assert_eq(manager.get_uphill_multiplier(), 1.0)
	_buy(manager, "hiking_shoes")
	assert_true(manager.is_equipped("hiking_shoes"))
	assert_eq(manager.get_uphill_multiplier(), 0.75)
	manager.unequip("hiking_shoes")
	assert_eq(manager.get_uphill_multiplier(), 1.0)


# ---- Flashlight ------------------------------------------------------------

func test_flashlight_toggles_only_while_equipped() -> void:
	var manager: Node = _make()
	assert_false(manager.toggle_flashlight()["ok"], "none owned")
	_buy(manager, "flashlight")
	var changes: Array[bool] = []
	manager.flashlight_changed.connect(func(is_on: bool) -> void: changes.append(is_on))
	assert_false(manager.is_flashlight_on())
	assert_true(manager.toggle_flashlight()["ok"])
	assert_true(manager.is_flashlight_on())
	assert_true(manager.toggle_flashlight()["ok"])
	assert_false(manager.is_flashlight_on())
	assert_eq(changes, [true, false] as Array[bool])


func test_flashlight_not_equipped_cannot_be_switched_on() -> void:
	var manager: Node = _make()
	_buy(manager, "flashlight")
	manager.unequip("flashlight")
	assert_false(manager.toggle_flashlight()["ok"])
	assert_false(manager.is_flashlight_on())


func test_unequipping_or_dropping_turns_the_flashlight_off() -> void:
	var manager: Node = _make()
	_buy(manager, "flashlight")
	manager.toggle_flashlight()
	manager.unequip("flashlight")
	assert_false(manager.is_flashlight_on())
	manager.equip("flashlight")
	manager.toggle_flashlight()
	assert_true(manager.is_flashlight_on())
	manager.drop("flashlight")
	assert_false(manager.is_flashlight_on())


# ---- Saving ----------------------------------------------------------------

func test_round_trip_keeps_everything() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	_buy(manager, "hiking_shoes")
	_buy(manager, "flashlight")
	_buy(manager, "water_bottle")
	_buy(manager, "tent")
	_buy(manager, "food_pack", 3)
	manager.unequip("hiking_shoes")
	manager.set_bottle_full(false)
	var saved: Dictionary = manager.to_dict()

	var other: Node = _make()
	assert_true(other.validate_dict(saved))
	assert_true(other.from_dict(saved))
	assert_eq(other.to_dict(), saved)
	assert_eq(other.get_quantity("food_pack"), 3)
	assert_eq(other.get_quantity("hiking_shoes"), 1)
	assert_eq(other.get_equipped_id(BACK), "small_backpack")
	assert_eq(other.get_equipped_id(HAND), "flashlight")
	assert_false(other.is_bottle_full())
	assert_eq(other.get_weight(), manager.get_weight())
	assert_false(other.is_flashlight_on(), "the light starts off")


func test_bottle_is_saved_full_or_empty() -> void:
	for full: bool in [true, false]:
		var manager: Node = _make()
		_buy(manager, "water_bottle")
		manager.set_bottle_full(full)
		var data: Dictionary = manager.to_dict()
		assert_eq(data["bottle_full"], full)
		var other: Node = _make()
		assert_true(other.from_dict(data))
		assert_eq(other.is_bottle_full(), full)


func test_json_round_trip_with_whole_floats() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	_buy(manager, "food_pack", 2)
	var text: String = JSON.stringify(manager.to_dict())
	var parsed: Variant = JSON.parse_string(text)
	var other: Node = _make()
	assert_true(other.from_dict(parsed))
	assert_eq(other.get_quantity("food_pack"), 2)
	assert_eq(typeof(other.get_quantity("food_pack")), TYPE_INT)


func test_unknown_ids_are_skipped_not_rejected() -> void:
	var data: Dictionary = {
		"items": {"food_pack": 2, "golden_idol": 1},
		"equipped": {"back": "jetpack", "feet": "hiking_shoes", "hand": ""},
		"bottle_full": true,
	}
	var manager: Node = _make()
	assert_true(manager.validate_dict(data))
	assert_true(manager.from_dict(data))
	assert_eq(manager.get_quantity("food_pack"), 2)
	assert_eq(manager.get_quantity("golden_idol"), 0)
	assert_eq(manager.get_equipped_id(BACK), "")
	assert_eq(manager.get_equipped_id(FEET), "hiking_shoes")


func test_bad_data_is_rejected_and_changes_nothing() -> void:
	var manager: Node = _make()
	_buy(manager, "food_pack", 2)
	var before: Dictionary = _snapshot(manager)
	var good_equipped: Dictionary = {"back": "", "feet": "", "hand": ""}
	var bad_cases: Array[Dictionary] = [
		{},
		{"items": [], "equipped": good_equipped, "bottle_full": true},
		{"items": {}, "equipped": [], "bottle_full": true},
		{"items": {}, "equipped": good_equipped, "bottle_full": "yes"},
		{"items": {}, "equipped": good_equipped},
		{"items": {"food_pack": 0}, "equipped": good_equipped, "bottle_full": true},
		{"items": {"food_pack": -2}, "equipped": good_equipped, "bottle_full": true},
		{"items": {"food_pack": 1.5}, "equipped": good_equipped, "bottle_full": true},
		{"items": {"food_pack": "two"}, "equipped": good_equipped, "bottle_full": true},
		{"items": {"food_pack": 100000}, "equipped": good_equipped, "bottle_full": true},
		{"items": {"tent": 2}, "equipped": good_equipped, "bottle_full": true},
		{"items": {}, "equipped": {"back": "hiking_shoes"}, "bottle_full": true},
		{"items": {"flashlight": 1}, "equipped": {"hand": "flashlight"}, "bottle_full": true},
		{"items": {}, "equipped": {"back": 5}, "bottle_full": true},
	]
	for index: int in bad_cases.size():
		var data: Dictionary = bad_cases[index]
		assert_false(manager.validate_dict(data), "case %d" % index)
		assert_false(manager.from_dict(data), "case %d" % index)
		assert_eq(_snapshot(manager), before, "case %d changed state" % index)


## Change 4: a save over capacity loads, and the player keeps everything.
func test_save_over_capacity_loads_and_keeps_everything() -> void:
	var data: Dictionary = {
		"items": {"tent": 1, "water_bottle": 1, "food_pack": 3},
		"equipped": {"back": "", "feet": "", "hand": ""},
		"bottle_full": false,
	}
	var manager: Node = _make()
	assert_true(manager.validate_dict(data))
	assert_true(manager.from_dict(data))
	assert_eq(manager.get_weight(), 3500 + 1000 + 1200)
	assert_true(manager.get_weight() > manager.get_capacity())
	assert_eq(manager.get_quantity("tent"), 1)
	assert_eq(manager.get_free_capacity(), 0)
	assert_eq(manager.to_dict()["items"], data["items"])


func test_save_over_capacity_cannot_add_until_there_is_room() -> void:
	var data: Dictionary = {
		"items": {"tent": 1, "water_bottle": 1, "food_pack": 3},
		"equipped": {"back": "", "feet": "", "hand": ""},
		"bottle_full": true,
	}
	var manager: Node = _make()
	assert_true(manager.from_dict(data))
	var before: Dictionary = _snapshot(manager)
	var refused: Dictionary = manager.buy_item("water")
	assert_false(refused["ok"])
	assert_eq(_snapshot(manager), before)
	# Equipment that adds no weight is still fine to buy.
	assert_true(manager.buy_item("hiking_shoes")["ok"])
	# Dropping makes room again, bit by bit.
	assert_true(manager.drop("tent")["ok"])
	assert_true(manager.drop("food_pack")["ok"])
	assert_eq(manager.get_weight(), 1800)
	assert_true(manager.buy_item("water")["ok"])


func test_save_over_capacity_cannot_make_it_worse() -> void:
	var data: Dictionary = {
		"items": {"tent": 1, "small_backpack": 1, "food_pack": 5},
		"equipped": {"back": "", "feet": "", "hand": ""},
		"bottle_full": true,
	}
	var manager: Node = _make()
	assert_true(manager.from_dict(data))
	assert_true(manager.get_weight() > manager.get_capacity())
	# Wearing the backpack lifts the limit, so this is allowed and fits.
	assert_true(manager.equip("small_backpack")["ok"])
	assert_true(manager.get_weight() <= manager.get_capacity())
	# Taking it off again would be over capacity, so it is refused.
	assert_false(manager.unequip("small_backpack")["ok"])


func test_reset_gives_an_empty_inventory() -> void:
	var manager: Node = _make()
	_buy(manager, "small_backpack")
	_buy(manager, "water_bottle")
	manager.set_bottle_full(false)
	manager.reset()
	assert_eq(manager.get_weight(), 0)
	assert_eq(manager.get_capacity(), 3000)
	assert_false(manager.has_item("small_backpack"))
	assert_true(manager.is_bottle_full())
	assert_false(manager.has_bottle())


func _make_save(manager: Node) -> Node:
	var save: Node = SaveScript.new()
	save.save_path = TEST_PATH
	assert_true(save.save_path.begins_with("user://tests/"), "test path must be under user://tests/")
	_nodes.append(save)
	assert_true(save.register(&"economy", manager.economy))
	assert_true(save.register(&"inventory", manager))
	return save


func test_inventory_survives_save_and_load_through_the_save_manager() -> void:
	var manager: Node = _make()
	var save: Node = _make_save(manager)
	_buy(manager, "small_backpack")
	_buy(manager, "water_bottle")
	manager.set_bottle_full(false)
	_buy(manager, "food_pack", 2)
	var balance: int = _balance(manager)
	assert_true(save.save_game()["ok"])
	manager.reset()
	manager.economy.reset()
	assert_true(save.load_game()["ok"])
	assert_eq(_balance(manager), balance)
	assert_eq(manager.get_equipped_id(BACK), "small_backpack")
	assert_eq(manager.get_quantity("food_pack"), 2)
	assert_false(manager.is_bottle_full())


func test_old_save_without_an_inventory_section_still_loads() -> void:
	var manager: Node = _make()
	var save: Node = _make_save(manager)
	_buy(manager, "water_bottle")
	var economy_only: Dictionary = {"version": 1, "managers": {
			"economy": manager.economy.to_dict()}}
	DirAccess.make_dir_recursive_absolute("user://tests")
	var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(economy_only))
	file.close()
	var result: Dictionary = save.load_game()
	assert_true(result["ok"], "an old save has no inventory section")
	assert_false(manager.has_item("water_bottle"), "missing section gives an empty inventory")


func test_save_with_an_unknown_item_still_loads_through_the_save_manager() -> void:
	var manager: Node = _make()
	var save: Node = _make_save(manager)
	var saved: Dictionary = {"version": 1, "managers": {
			"economy": manager.economy.to_dict(),
			"inventory": {"items": {"food_pack": 1, "mystery": 4},
					"equipped": {"back": "", "feet": "", "hand": ""},
					"bottle_full": true}}}
	DirAccess.make_dir_recursive_absolute("user://tests")
	var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	assert_true(save.load_game()["ok"])
	assert_eq(manager.get_quantity("food_pack"), 1)


func test_autoload_exists_and_starts_clean() -> void:
	var autoload: Node = Engine.get_main_loop().root.get_node_or_null("InventoryManager")
	assert_true(autoload != null, "InventoryManager Autoload is missing")
	if autoload == null:
		return
	autoload.reset()
	assert_eq(autoload.get_weight(), 0)
	assert_false(autoload.has_item("tent"))
