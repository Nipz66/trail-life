extends Node
## Owns the player's money: an integer balance and a transaction history.
## Autoload named "EconomyManager" (no class_name, it would clash with the
## Autoload name). Money changes only through earn() and spend().

signal money_changed(new_balance: int)

const STARTING_BALANCE: int = 1000
const MAX_HISTORY: int = 200
## Largest whole number a float can hold exactly; JSON numbers arrive as floats.
const MAX_SAFE_INT: float = 9007199254740991.0

## Read-only from outside. Writing to it is refused with an error.
var balance: int:
	get:
		return _balance
	set(_value):
		push_error("EconomyManager.balance is read-only. Use earn() or spend().")

var _balance: int = STARTING_BALANCE
var _history: Array[Dictionary] = []
var _next_id: int = 1


func _ready() -> void:
	SaveManager.register(&"economy", self)


## Starts a fresh game: balance 1000, empty history.
func reset() -> void:
	_balance = STARTING_BALANCE
	_history.clear()
	_next_id = 1
	money_changed.emit(_balance)


func can_afford(amount: int) -> bool:
	return amount > 0 and amount <= _balance


## Adds money. Returns false (and changes nothing) if amount is not positive.
func earn(amount: int, reason: String) -> bool:
	if amount <= 0:
		return false
	_apply(amount, reason)
	return true


## Removes money. Returns false (and changes nothing) if amount is not
## positive or is more than the balance.
func spend(amount: int, reason: String) -> bool:
	if not can_afford(amount):
		return false
	_apply(-amount, reason)
	return true


## A copy, so callers cannot change the real history.
func get_history() -> Array[Dictionary]:
	return _history.duplicate(true)


## "Rs. 1,000" style text for display.
func format_money(amount: int) -> String:
	var digits: String = str(absi(amount))
	var grouped: String = ""
	while digits.length() > 3:
		grouped = "," + digits.substr(digits.length() - 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	grouped = digits + grouped
	return "Rs. -%s" % grouped if amount < 0 else "Rs. %s" % grouped


func to_dict() -> Dictionary:
	return {
		"balance": _balance,
		"next_id": _next_id,
		"history": _history.duplicate(true),
	}


## Checks save data without changing anything. Same rules as from_dict().
func validate_dict(data: Dictionary) -> bool:
	return _parse_dict(data) != null


## Validates everything first. On any problem returns false and leaves the
## current state untouched. Whole floats (1000.0) are accepted, fractions
## (10.5) are not. Emits money_changed after a successful load.
func from_dict(data: Dictionary) -> bool:
	var parsed_data: Variant = _parse_dict(data)
	if parsed_data == null:
		return false
	var parsed: Dictionary = parsed_data
	_balance = parsed["balance"]
	_next_id = parsed["next_id"]
	var history: Array[Dictionary] = []
	history.assign(parsed["history"])
	_history = history
	money_changed.emit(_balance)
	return true


## Returns clean values ({balance, next_id, history}) or null if invalid.
func _parse_dict(data: Dictionary) -> Variant:
	var balance_value: Variant = _to_int(data.get("balance"))
	var next_id_value: Variant = _to_int(data.get("next_id"))
	var raw_history: Variant = data.get("history")
	if balance_value == null or next_id_value == null or not raw_history is Array:
		return null
	if balance_value < 0 or next_id_value < 1:
		return null
	var source: Array = raw_history
	if source.size() > MAX_HISTORY:
		return null

	var parsed: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	var highest_id: int = 0
	for item: Variant in source:
		var entry: Variant = _parse_entry(item)
		if entry == null:
			return null
		var entry_id: int = entry["id"]
		if seen_ids.has(entry_id):
			return null
		seen_ids[entry_id] = true
		highest_id = maxi(highest_id, entry_id)
		parsed.append(entry)
	if next_id_value <= highest_id:
		return null
	return {"balance": balance_value, "next_id": next_id_value, "history": parsed}


func _apply(signed_amount: int, reason: String) -> void:
	_balance += signed_amount
	_history.append({
		"id": _next_id,
		"amount": signed_amount,
		"reason": reason,
		"balance_after": _balance,
	})
	_next_id += 1
	while _history.size() > MAX_HISTORY:
		_history.pop_front()
	money_changed.emit(_balance)


func _parse_entry(item: Variant) -> Variant:
	if not item is Dictionary:
		return null
	var raw: Dictionary = item
	var entry_id: Variant = _to_int(raw.get("id"))
	var amount: Variant = _to_int(raw.get("amount"))
	var balance_after: Variant = _to_int(raw.get("balance_after"))
	var reason: Variant = raw.get("reason")
	if entry_id == null or amount == null or balance_after == null:
		return null
	if not reason is String:
		return null
	if entry_id < 1 or amount == 0 or balance_after < 0:
		return null
	return {
		"id": entry_id,
		"amount": amount,
		"reason": reason,
		"balance_after": balance_after,
	}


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
