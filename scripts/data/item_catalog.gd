class_name ItemCatalog
extends RefCounted
## Every item of v0.1, loaded once. Saves hold ids; this turns an id back into
## its ItemData. The list is explicit (not a folder scan) so it also works in
## an exported game. The shop sells everything listed here, in this order.

const SETTINGS_PATH: String = "res://resources/items/inventory_settings.tres"
const ITEM_PATHS: PackedStringArray = [
	"res://resources/items/small_backpack.tres",
	"res://resources/items/hiking_shoes.tres",
	"res://resources/items/water_bottle.tres",
	"res://resources/items/flashlight.tres",
	"res://resources/items/tent.tres",
	"res://resources/items/first_aid_kit.tres",
	"res://resources/items/food_pack.tres",
	"res://resources/items/water.tres",
]

static var _items: Array[ItemData] = []
static var _by_id: Dictionary = {}
static var _settings: InventorySettings = null


static func all() -> Array[ItemData]:
	_load()
	return _items.duplicate()


## The item with this id, or null.
static func get_item(id: String) -> ItemData:
	_load()
	var found: Variant = _by_id.get(id)
	return found as ItemData


static func settings() -> InventorySettings:
	_load()
	return _settings


static func _load() -> void:
	if _settings != null:
		return
	_settings = load(SETTINGS_PATH) as InventorySettings
	if _settings == null:
		push_error("ItemCatalog: cannot load %s." % SETTINGS_PATH)
		_settings = InventorySettings.new()
	for path: String in ITEM_PATHS:
		var item: ItemData = load(path) as ItemData
		if item == null or item.id.is_empty() or _by_id.has(item.id):
			push_error("ItemCatalog: bad or duplicate item at %s." % path)
			continue
		_items.append(item)
		_by_id[item.id] = item
