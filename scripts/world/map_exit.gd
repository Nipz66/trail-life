class_name MapExit
extends Interactable
## A way to another map, used with E: the village's trail gate and the trail's
## "Return to village" signs. It only asks: the world (GameWorld) does the
## fade and the move when it hears travel_requested. Nodes in the group
## "map_exits" are wired by the world.
##
## The gate warns a player who carries no water (no full bottle, no Water
## item): the first E shows the warning, a second E within WARNING_SECONDS
## goes anyway. It never blocks.

signal travel_requested(map_id: StringName, entry: StringName)
## Text for the HUD message line.
signal used(message: String)

const WARNING_SECONDS: float = 6.0
const NO_WATER_MESSAGE: String = "You have no water. You can fill a bottle at the tap in the village. Press E again within 6 s to go anyway."

## Map id (see MapCatalog) and entry marker name (see GameMap.get_spawn).
@export var target_map: StringName = &""
@export var target_entry: StringName = &""
@export var warn_without_water: bool = false

var _warned_at_msec: int = -1


func interact(by: Node3D) -> void:
	super.interact(by)
	press(Time.get_ticks_msec())


## One E press at `now_msec`. Returns true when the trip was asked for, false
## when it only showed the water warning. Public so tests can pass the time.
func press(now_msec: int) -> bool:
	if warn_without_water and not InventoryManager.has_drinking_water():
		var warned_recently: bool = _warned_at_msec >= 0 \
				and now_msec - _warned_at_msec <= int(WARNING_SECONDS * 1000.0)
		if not warned_recently:
			_warned_at_msec = now_msec
			used.emit(NO_WATER_MESSAGE)
			return false
	_warned_at_msec = -1
	travel_requested.emit(target_map, target_entry)
	return true
