class_name ItemData
extends Resource
## One shop item. Pure data: a new item needs a new .tres file and an entry in
## ItemCatalog, no new logic. Weights are whole grams. The survival values are
## stored now and connected to the stats in step 8.

enum Category { GEAR, CONSUMABLE }
## Where an equippable item is worn. Equipped items do not use capacity.
enum Slot { NONE, BACK, FEET, HAND }

@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var category: Category = Category.GEAR
## Price in whole rupees.
@export var price: int = 0
## Whole grams, the same full or empty.
@export var weight: int = 0
## Only stackable items may be owned more than once.
@export var stackable: bool = false
@export_group("Equipment")
@export var equip_slot: Slot = Slot.NONE
## Extra carrying capacity in grams while equipped (a backpack).
@export var capacity_bonus: int = 0
## A flashlight: F toggles its light while it is equipped.
@export var provides_light: bool = false
## A bottle: it is saved as full or empty and refilled at water points.
@export var refillable: bool = false
@export_group("Survival values (used from step 8)")
@export var health_restore: int = 0
@export var hunger_restore: int = 0
@export var hydration_restore: int = 0
## 1.0 = normal. Hiking shoes use less energy uphill.
@export var uphill_energy_multiplier: float = 1.0


## True for items with a survival effect: food, water and first aid.
func is_usable() -> bool:
	return health_restore > 0 or hunger_restore > 0 or hydration_restore > 0


func is_equippable() -> bool:
	return equip_slot != Slot.NONE


## The key used for a slot in the save file and in messages.
static func slot_key(slot: Slot) -> String:
	match slot:
		Slot.BACK:
			return "back"
		Slot.FEET:
			return "feet"
		Slot.HAND:
			return "hand"
	return ""


## "2,800 g" style text for display.
static func format_grams(grams: int) -> String:
	var digits: String = str(absi(grams))
	var grouped: String = ""
	while digits.length() > 3:
		grouped = "," + digits.substr(digits.length() - 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	grouped = digits + grouped
	return "-%s g" % grouped if grams < 0 else "%s g" % grouped
