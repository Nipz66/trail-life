extends Node
## What the player owns: carried items, equipment, the bottle and the
## flashlight. Autoload named "InventoryManager" (no class_name, it would clash
## with the Autoload name), listed after EconomyManager, which it calls to pay.
##
## Carried items use capacity (whole grams); equipped items do not. Capacity is
## the base value plus the bonus of equipped items (the backpack). Only items
## marked stackable can be owned more than once.
##
## Every action checks everything first and only then changes anything, so a
## refused action leaves the inventory (and the money) exactly as it was. Actions
## return {"ok": bool, "message": String}; the UI shows the message as it is.
##
## A save that holds more than the capacity (weights may change in a later
## version) still loads: the player keeps everything but cannot add anything
## until there is room.

signal item_added(item_id: String, quantity: int)
signal item_removed(item_id: String, quantity: int)
## item_id is "" when the slot is now empty. slot is an ItemData.Slot value.
signal equipment_changed(slot: int, item_id: String)
signal bottle_changed(is_full: bool)
signal flashlight_changed(is_on: bool)
## Emitted once after every change, for screens that redraw.
signal inventory_changed

## Sanity limit for a saved quantity.
const MAX_SAVED_QUANTITY: int = 9999
## Largest whole number a float can hold exactly; JSON numbers arrive as floats.
const MAX_SAFE_INT: float = 9007199254740991.0
const SLOTS: Array[int] = [ItemData.Slot.BACK, ItemData.Slot.FEET, ItemData.Slot.HAND]

## Tests give it their own EconomyManager and SurvivalManager. Null means the
## Autoload.
var economy: Node = null
var survival: Node = null

## item id -> quantity, for carried items only.
var _carried: Dictionary = {}
## ItemData.Slot -> item id, for equipped items only.
var _equipped: Dictionary = {}
var _bottle_full: bool = true
var _flashlight_on: bool = false


func _ready() -> void:
	SaveManager.register(&"inventory", self)


# ---- Reading the state (for the UI) ----------------------------------------

func get_quantity(item_id: String) -> int:
	return _carried.get(item_id, 0)


func is_equipped(item_id: String) -> bool:
	return _equipped.values().has(item_id)


## Carried or equipped.
func has_item(item_id: String) -> bool:
	return get_quantity(item_id) > 0 or is_equipped(item_id)


## The id in the slot, or "" when it is empty.
func get_equipped_id(slot: int) -> String:
	return _equipped.get(slot, "")


## Carried item ids, in the shop's order.
func get_carried_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for item: ItemData in ItemCatalog.all():
		if _carried.has(item.id):
			ids.append(item.id)
	return ids


## Grams carried. Equipped items are not counted.
func get_weight() -> int:
	return _weight_of(_carried)


func get_capacity() -> int:
	return _capacity_of(_equipped)


func get_free_capacity() -> int:
	return maxi(get_capacity() - get_weight(), 0)


func is_bottle_full() -> bool:
	return _bottle_full


func has_bottle() -> bool:
	for item_id: String in _carried:
		var item: ItemData = ItemCatalog.get_item(item_id)
		if item != null and item.refillable:
			return true
	return false


## True with a full bottle or a Water item to drink (the trail gate warns
## without either).
func has_drinking_water() -> bool:
	return (has_bottle() and _bottle_full) or get_quantity("water") > 0


func is_flashlight_on() -> bool:
	return _flashlight_on


func is_flashlight_equipped() -> bool:
	return _is_light_equipped(_equipped)


# ---- Actions ---------------------------------------------------------------

## Buys one unit. Checks the item, the stacking rule, the room and the money
## first; only then pays and adds. An item with an equip slot is equipped at
## once if its slot is empty, and the room check uses that result.
func buy_item(item_id: String) -> Dictionary:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if item == null:
		return _refuse("That item does not exist.")
	var stack_problem: String = _stack_refusal(item)
	if not stack_problem.is_empty():
		return _refuse(stack_problem)

	var carried: Dictionary = _carried.duplicate()
	var equipped: Dictionary = _equipped.duplicate()
	var auto_equip: bool = item.is_equippable() and not equipped.has(item.equip_slot)
	if auto_equip:
		equipped[item.equip_slot] = item.id
	else:
		_give(carried, item.id)
	if not _is_change_allowed(carried, equipped):
		return _refuse(_room_refusal(item))

	var bank: Node = _get_economy()
	if not bank.call("can_afford", item.price):
		return _refuse("Not enough money. The %s costs %s and you have %s." % [
				item.display_name, bank.call("format_money", item.price),
				bank.call("format_money", bank.get("balance"))])
	if not bank.call("spend", item.price, "Bought %s" % item.display_name):
		return _refuse("The payment was refused.")

	_commit(carried, equipped)
	if item.refillable:
		_bottle_full = true
		bottle_changed.emit(true)
	item_added.emit(item.id, 1)
	if auto_equip:
		equipment_changed.emit(item.equip_slot, item.id)
	inventory_changed.emit()
	var text: String = "Bought the %s for %s." % [
			item.display_name, bank.call("format_money", item.price)]
	if auto_equip:
		text += " It is equipped."
	return _ok(text)


## Moves a carried item into its slot. A different item already there goes back
## into the bag.
func equip(item_id: String) -> Dictionary:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if item == null:
		return _refuse("That item does not exist.")
	if is_equipped(item_id):
		return _refuse("The %s is already equipped." % item.display_name)
	if get_quantity(item_id) < 1:
		return _refuse("You do not have a %s." % item.display_name)
	if not item.is_equippable():
		return _refuse("The %s cannot be equipped." % item.display_name)

	var carried: Dictionary = _carried.duplicate()
	var equipped: Dictionary = _equipped.duplicate()
	_take(carried, item_id)
	var old_id: String = equipped.get(item.equip_slot, "")
	if not old_id.is_empty():
		_give(carried, old_id)
	equipped[item.equip_slot] = item_id
	if not _is_change_allowed(carried, equipped):
		return _refuse("Not enough room for what you would take off.")
	_commit(carried, equipped)
	equipment_changed.emit(item.equip_slot, item_id)
	inventory_changed.emit()
	return _ok("Equipped the %s." % item.display_name)


## Takes an equipped item off and puts it in the bag. Its own weight counts
## again from then on, and so does the capacity it gave.
func unequip(item_id: String) -> Dictionary:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if item == null:
		return _refuse("That item does not exist.")
	if not is_equipped(item_id):
		return _refuse("The %s is not equipped." % item.display_name)

	var carried: Dictionary = _carried.duplicate()
	var equipped: Dictionary = _equipped.duplicate()
	equipped.erase(item.equip_slot)
	_give(carried, item_id)
	if not _is_change_allowed(carried, equipped):
		if item.capacity_bonus > 0:
			return _refuse("You cannot take off the %s: your other items would not fit without it." % item.display_name)
		return _refuse("Not enough room in your bag for the %s." % item.display_name)
	_commit(carried, equipped)
	equipment_changed.emit(item.equip_slot, "")
	inventory_changed.emit()
	return _ok("Took off the %s." % item.display_name)


## Gets rid of one unit (a carried one first, else the equipped one). The item
## is gone for good. The UI asks the player to confirm before calling this.
func drop(item_id: String) -> Dictionary:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if item == null:
		return _refuse("That item does not exist.")
	var carried: Dictionary = _carried.duplicate()
	var equipped: Dictionary = _equipped.duplicate()
	var was_equipped: bool = false
	if get_quantity(item_id) > 0:
		_take(carried, item_id)
	elif is_equipped(item_id):
		equipped.erase(item.equip_slot)
		was_equipped = true
	else:
		return _refuse("You do not have a %s." % item.display_name)
	if not _is_change_allowed(carried, equipped):
		return _refuse("You cannot drop the %s: your other items would not fit without it." % item.display_name)
	_commit(carried, equipped)
	if item.refillable and not has_bottle():
		_bottle_full = true
	item_removed.emit(item_id, 1)
	if was_equipped:
		equipment_changed.emit(item.equip_slot, "")
	inventory_changed.emit()
	return _ok("Dropped the %s." % item.display_name)


## Whether the item can be used now, with the reason when it cannot. Food,
## water and first aid act on the survival stats and are refused (nothing is
## spent) when every stat they restore is already full. The bottle is a drink:
## it needs to be full, and it is empty afterwards.
func can_use(item_id: String) -> Dictionary:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if item == null:
		return _refuse("That item does not exist.")
	if get_quantity(item_id) < 1:
		return _refuse("You do not have any %s." % item.display_name)
	if not item.is_usable():
		return _refuse("The %s cannot be used." % item.display_name)
	if item.refillable and not _bottle_full:
		return _refuse("The bottle is empty. Refill it at a water point.")
	return _get_survival().call("can_apply", item.health_restore,
			item.hunger_restore, item.hydration_restore)


func use_item(item_id: String) -> Dictionary:
	var check: Dictionary = can_use(item_id)
	if not check["ok"]:
		return check
	var item: ItemData = ItemCatalog.get_item(item_id)
	_get_survival().call("apply_effects", item.health_restore, item.hunger_restore,
			item.hydration_restore)
	if item.refillable:
		_bottle_full = false
		bottle_changed.emit(false)
	else:
		var carried: Dictionary = _carried.duplicate()
		_take(carried, item_id)
		_commit(carried, _equipped)
		item_removed.emit(item_id, 1)
	inventory_changed.emit()
	return _ok(_use_message(item))


## How much shoes save when walking uphill (1.0 with none).
func get_uphill_multiplier() -> float:
	var shoes: ItemData = ItemCatalog.get_item(get_equipped_id(ItemData.Slot.FEET))
	return shoes.uphill_energy_multiplier if shoes != null else 1.0


## Sets the bottle full or empty (water points and drinking come in step 8).
## False when the player has no bottle.
func set_bottle_full(full: bool) -> bool:
	if not has_bottle():
		return false
	if _bottle_full != full:
		_bottle_full = full
		bottle_changed.emit(full)
		inventory_changed.emit()
	return true


## Switches the flashlight on or off. Refused unless it is equipped.
func toggle_flashlight() -> Dictionary:
	if not is_flashlight_equipped():
		return _refuse("Equip a flashlight first.")
	_flashlight_on = not _flashlight_on
	flashlight_changed.emit(_flashlight_on)
	return _ok("Flashlight on." if _flashlight_on else "Flashlight off.")


# ---- Saving ----------------------------------------------------------------

## The flashlight's on/off state is not saved: it starts off.
func to_dict() -> Dictionary:
	var items: Dictionary = {}
	for item_id: String in _carried:
		items[item_id] = _carried[item_id]
	var equipped: Dictionary = {}
	for slot: int in SLOTS:
		equipped[ItemData.slot_key(slot as ItemData.Slot)] = _equipped.get(slot, "")
	return {"items": items, "equipped": equipped, "bottle_full": _bottle_full}


## Checks save data without changing anything. Same rules as from_dict().
func validate_dict(data: Dictionary) -> bool:
	return _parse_dict(data) != null


## On bad data returns false and changes nothing. Unknown item ids are skipped
## with a warning, and a save over capacity loads with a warning.
func from_dict(data: Dictionary) -> bool:
	var parsed_data: Variant = _parse_dict(data)
	if parsed_data == null:
		return false
	var parsed: Dictionary = parsed_data
	for warning: String in parsed["warnings"]:
		push_warning("InventoryManager: %s" % warning)
	_carried = parsed["carried"]
	_equipped = parsed["equipped"]
	_bottle_full = parsed["bottle_full"]
	_flashlight_on = false
	flashlight_changed.emit(false)
	bottle_changed.emit(_bottle_full)
	inventory_changed.emit()
	return true


## New Game: nothing owned, a full bottle waiting for its owner.
func reset() -> void:
	_carried = {}
	_equipped = {}
	_bottle_full = true
	_flashlight_on = false
	flashlight_changed.emit(false)
	bottle_changed.emit(true)
	inventory_changed.emit()


# ---- Inside ----------------------------------------------------------------

func _get_economy() -> Node:
	return economy if economy != null else EconomyManager


func _get_survival() -> Node:
	return survival if survival != null else SurvivalManager


func _use_message(item: ItemData) -> String:
	var parts: PackedStringArray = []
	if item.health_restore > 0:
		parts.append("health +%d" % item.health_restore)
	if item.hunger_restore > 0:
		parts.append("hunger +%d" % item.hunger_restore)
	if item.hydration_restore > 0:
		parts.append("hydration +%d" % item.hydration_restore)
	var verb: String = "Drank" if item.hydration_restore > 0 and item.health_restore == 0 \
			and item.hunger_restore == 0 else "Used"
	if item.hunger_restore > 0 and item.hydration_restore == 0:
		verb = "Ate"
	return "%s the %s: %s." % [verb, item.display_name, ", ".join(parts)]


func _ok(message: String) -> Dictionary:
	return {"ok": true, "message": message}


func _refuse(message: String) -> Dictionary:
	return {"ok": false, "message": message}


func _give(carried: Dictionary, item_id: String) -> void:
	carried[item_id] = carried.get(item_id, 0) + 1


func _take(carried: Dictionary, item_id: String) -> void:
	var left: int = carried.get(item_id, 0) - 1
	if left > 0:
		carried[item_id] = left
	else:
		carried.erase(item_id)


func _weight_of(carried: Dictionary) -> int:
	var total: int = 0
	for item_id: String in carried:
		var item: ItemData = ItemCatalog.get_item(item_id)
		if item != null:
			total += item.weight * int(carried[item_id])
	return total


func _capacity_of(equipped: Dictionary) -> int:
	var total: int = ItemCatalog.settings().base_capacity
	for item_id: String in equipped.values():
		var item: ItemData = ItemCatalog.get_item(item_id)
		if item != null:
			total += item.capacity_bonus
	return total


func _is_light_equipped(equipped: Dictionary) -> bool:
	for item_id: String in equipped.values():
		var item: ItemData = ItemCatalog.get_item(item_id)
		if item != null and item.provides_light:
			return true
	return false


## The room rule for any change. It is fine when everything fits afterwards. A
## save that was over capacity may still make changes that do not make it worse.
func _is_change_allowed(after_carried: Dictionary, after_equipped: Dictionary) -> bool:
	var weight: int = _weight_of(after_carried)
	var capacity: int = _capacity_of(after_equipped)
	if weight <= capacity:
		return true
	return weight <= get_weight() and capacity >= get_capacity()


func _commit(carried: Dictionary, equipped: Dictionary) -> void:
	_carried = carried
	_equipped = equipped
	if _flashlight_on and not _is_light_equipped(_equipped):
		_flashlight_on = false
		flashlight_changed.emit(false)


## The reason a second copy (or a too big stack) is refused, or "".
func _stack_refusal(item: ItemData) -> String:
	if not item.stackable:
		if has_item(item.id):
			return "You already have a %s." % item.display_name
		return ""
	var limit: int = ItemCatalog.settings().max_stack
	if get_quantity(item.id) >= limit:
		return "You cannot carry more than %d of the %s." % [limit, item.display_name]
	return ""


## Why buying this item does not fit, as a clear message.
func _room_refusal(item: ItemData) -> String:
	# A backpack the player owns but is not wearing would make room.
	for owned_id: String in _carried:
		var owned: ItemData = ItemCatalog.get_item(owned_id)
		if owned == null or owned.capacity_bonus <= 0 or not owned.is_equippable() \
				or _equipped.has(owned.equip_slot):
			continue
		var carried: Dictionary = _carried.duplicate()
		var equipped: Dictionary = _equipped.duplicate()
		_take(carried, owned_id)
		equipped[owned.equip_slot] = owned_id
		_give(carried, item.id)
		if _is_change_allowed(carried, equipped):
			return "Equip your %s first." % owned.display_name
	# Too heavy for the bag as it is, but a backpack from the shop would do.
	if item.weight > ItemCatalog.settings().base_capacity \
			and _capacity_of(_equipped) == ItemCatalog.settings().base_capacity:
		for helper: ItemData in ItemCatalog.all():
			if helper.capacity_bonus <= 0 or not helper.is_equippable():
				continue
			var carried_with: Dictionary = _carried.duplicate()
			var equipped_with: Dictionary = _equipped.duplicate()
			_give(carried_with, item.id)
			equipped_with[helper.equip_slot] = helper.id
			if _is_change_allowed(carried_with, equipped_with):
				return "The %s is too heavy to carry without the %s." % [
						item.display_name, helper.display_name]
	return "Not enough room. The %s weighs %s and you have %s free." % [
			item.display_name, ItemData.format_grams(item.weight),
			ItemData.format_grams(get_free_capacity())]


## Returns clean values or null if the data is invalid. Unknown ids are skipped
## (and listed in "warnings"), they do not make the data invalid.
func _parse_dict(data: Dictionary) -> Variant:
	var raw_items: Variant = data.get("items")
	var raw_equipped: Variant = data.get("equipped")
	var bottle_full: Variant = data.get("bottle_full")
	if not raw_items is Dictionary or not raw_equipped is Dictionary \
			or typeof(bottle_full) != TYPE_BOOL:
		return null
	var warnings: PackedStringArray = PackedStringArray()
	var max_stack: int = ItemCatalog.settings().max_stack

	var carried: Dictionary = {}
	var item_source: Dictionary = raw_items
	for key: Variant in item_source:
		if not key is String:
			return null
		var item_id: String = key
		var item: ItemData = ItemCatalog.get_item(item_id)
		if item == null:
			warnings.append("skipped unknown item '%s' in the save." % item_id)
			continue
		var quantity: Variant = _to_int(item_source[key])
		if quantity == null or quantity < 1 or quantity > MAX_SAVED_QUANTITY:
			return null
		if not item.stackable and quantity > 1:
			return null
		if quantity > max_stack:
			warnings.append("%d of '%s' is more than the stack limit of %d." % [
					quantity, item_id, max_stack])
		carried[item_id] = quantity

	var equipped: Dictionary = {}
	var slot_source: Dictionary = raw_equipped
	for key: Variant in slot_source:
		if not key is String:
			return null
		var slot: int = _slot_from_key(key)
		var value: Variant = slot_source[key]
		if not value is String:
			return null
		var item_id: String = value
		if slot == ItemData.Slot.NONE:
			if not item_id.is_empty():
				warnings.append("skipped unknown slot '%s' in the save." % key)
			continue
		if item_id.is_empty():
			continue
		var item: ItemData = ItemCatalog.get_item(item_id)
		if item == null:
			warnings.append("skipped unknown item '%s' in the save." % item_id)
			continue
		# An item must be in the slot it belongs to, and in one place only.
		if item.equip_slot != slot or carried.has(item_id):
			return null
		equipped[slot] = item_id

	var weight: int = _weight_of(carried)
	var capacity: int = _capacity_of(equipped)
	if weight > capacity:
		warnings.append("the save holds %s but the capacity is %s. Nothing can be added until there is room." % [
				ItemData.format_grams(weight), ItemData.format_grams(capacity)])
	return {
		"carried": carried, "equipped": equipped,
		"bottle_full": bottle_full, "warnings": warnings,
	}


## The ItemData.Slot for a save key, or NONE.
func _slot_from_key(key: String) -> int:
	for slot: int in SLOTS:
		if ItemData.slot_key(slot as ItemData.Slot) == key:
			return slot
	return ItemData.Slot.NONE


## Returns an int for ints and whole floats, otherwise null.
func _to_int(value: Variant) -> Variant:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_FLOAT:
		var number: float = value
		if is_finite(number) and number == floorf(number) \
				and absf(number) <= MAX_SAFE_INT:
			return int(number)
	return null
