extends Node
## Health, energy, hunger and hydration, each 0 to 100 (100 is good, 0 is
## bad). Autoload named "SurvivalManager" (no class_name, it would clash with
## the Autoload name).
##
## It has no _process: the player calls advance() every physics step, so
## nothing drains while the Player node is disabled (job, shop and inventory
## screens) or the game is paused. All rates are in a SurvivalSettings Resource.
## It calls nobody; InventoryManager calls it when something is used.
##
## Saved shape: {"health", "energy", "hunger", "hydration", "exhausted"}. A save
## without the section loads full stats.

signal stat_changed(stat: StringName, value: float)
signal stat_low_changed(stat: StringName, is_low: bool)
## Health reached 0. Emitted once; the world wakes the player up and calls
## restore_after_collapse().
signal collapsed

const HEALTH: StringName = &"health"
const ENERGY: StringName = &"energy"
const HUNGER: StringName = &"hunger"
const HYDRATION: StringName = &"hydration"
const STATS: Array[StringName] = [HEALTH, ENERGY, HUNGER, HYDRATION]
const MAX_VALUE: float = 100.0
## A stat this close to 100 counts as full (it shows as 100).
const FULL_MARGIN: float = 0.5
const DEFAULT_SETTINGS_PATH: String = "res://resources/survival/survival_settings.tres"
const STAT_NAMES: Dictionary = {
	&"health": "Health", &"energy": "Energy", &"hunger": "Hunger", &"hydration": "Hydration",
}

var settings: SurvivalSettings = null

var _values: Dictionary = {}
var _low: Dictionary = {}
var _exhausted: bool = false
var _collapse_sent: bool = false


func _init() -> void:
	settings = load(DEFAULT_SETTINGS_PATH) as SurvivalSettings
	_set_all(MAX_VALUE)


func _ready() -> void:
	SaveManager.register(&"survival", self)


# ---- Reading ---------------------------------------------------------------

func get_stat(stat: StringName) -> float:
	return _values.get(stat, 0.0)


func is_low(stat: StringName) -> bool:
	return _low.get(stat, false)


func is_full(stat: StringName) -> bool:
	return get_stat(stat) >= MAX_VALUE - FULL_MARGIN


## Sprinting needs energy and is blocked from 0 until energy recovers to
## `sprint_resume_energy`. Walking is always allowed.
func can_sprint() -> bool:
	return not _exhausted and get_stat(ENERGY) > 0.0


func is_exhausted() -> bool:
	return _exhausted


# ---- Time passing ----------------------------------------------------------

## One physics step of play. Does nothing once the player has collapsed, until
## restore_after_collapse().
func advance(delta: float, activity: SurvivalActivity) -> void:
	if _collapse_sent or delta <= 0.0:
		return
	delta = minf(delta, settings.max_step)
	var uphill: bool = activity.moving and activity.grade >= settings.uphill_grade
	var sprinting: bool = activity.sprinting and activity.moving and can_sprint()
	var effort: float = settings.effort_multiplier if (sprinting or uphill) else 1.0
	var zone_scale: float = settings.village_drain_multiplier \
			if activity.zone == GameMap.SurvivalZone.TOWN else 1.0
	_add(HUNGER, -settings.hunger_drain * zone_scale * effort * delta)
	_add(HYDRATION, -settings.hydration_drain * zone_scale * effort * delta)

	var energy_rate: float = 0.0
	if sprinting:
		energy_rate -= settings.sprint_cost
	if uphill:
		energy_rate -= settings.uphill_cost * activity.uphill_multiplier
	if not activity.moving:
		energy_rate += settings.standing_regen
	elif not sprinting and not uphill:
		energy_rate += settings.walking_regen
	_add(ENERGY, energy_rate * delta)
	if get_stat(ENERGY) <= 0.0:
		_exhausted = true
	elif _exhausted and get_stat(ENERGY) >= settings.sprint_resume_energy:
		_exhausted = false

	var empty: int = int(get_stat(HUNGER) <= 0.0) + int(get_stat(HYDRATION) <= 0.0)
	if empty > 0:
		_add(HEALTH, -settings.health_loss_per_empty_stat * empty * delta)
	elif get_stat(HUNGER) > settings.health_regen_min_stat \
			and get_stat(HYDRATION) > settings.health_regen_min_stat:
		_add(HEALTH, settings.health_regen * delta)
	if get_stat(HEALTH) <= 0.0 and not _collapse_sent:
		_collapse_sent = true
		collapsed.emit()


# ---- Using things ----------------------------------------------------------

## Whether an effect (whole points) would do anything. Refused when every stat
## it restores is already full, so nothing is wasted.
func can_apply(health: int, hunger: int, hydration: int) -> Dictionary:
	var effects: Dictionary = {HEALTH: health, HUNGER: hunger, HYDRATION: hydration}
	var restores: bool = false
	var first_full: String = ""
	for stat: StringName in effects:
		if effects[stat] <= 0:
			continue
		if is_full(stat):
			if first_full.is_empty():
				first_full = String(STAT_NAMES[stat])
		else:
			restores = true
	if restores:
		return {"ok": true, "message": ""}
	if first_full.is_empty():
		return {"ok": false, "message": "That has no effect."}
	return {"ok": false, "message": "Your %s is already full." % first_full.to_lower()}


## Adds whole points to health, hunger and hydration (never above 100).
func apply_effects(health: int, hunger: int, hydration: int) -> void:
	if health > 0:
		_add(HEALTH, float(health))
	if hunger > 0:
		_add(HUNGER, float(hunger))
	if hydration > 0:
		_add(HYDRATION, float(hydration))


## Sets one stat directly (the HUD preview tool and tests). Clamped to 0..100.
func set_stat(stat: StringName, value: float) -> void:
	if STATS.has(stat):
		_add(stat, value - get_stat(stat))


## After a collapse: every stat to the wake value, ready to play again.
func restore_after_collapse() -> void:
	_collapse_sent = false
	_exhausted = false
	_set_all(settings.wake_value)


# ---- Save ------------------------------------------------------------------

func to_dict() -> Dictionary:
	var data: Dictionary = {}
	for stat: StringName in STATS:
		data[String(stat)] = get_stat(stat)
	data["exhausted"] = _exhausted
	return data


func validate_dict(data: Dictionary) -> bool:
	return _parse_dict(data) != null


## On bad data returns false and changes nothing.
func from_dict(data: Dictionary) -> bool:
	var parsed_data: Variant = _parse_dict(data)
	if parsed_data == null:
		return false
	var parsed: Dictionary = parsed_data
	_collapse_sent = false
	_exhausted = parsed["exhausted"]
	for stat: StringName in STATS:
		_assign(stat, parsed[String(stat)])
	return true


## New Game: everything full.
func reset() -> void:
	_collapse_sent = false
	_exhausted = false
	_set_all(MAX_VALUE)


# ---- Inside ----------------------------------------------------------------

func _parse_dict(data: Dictionary) -> Variant:
	var parsed: Dictionary = {}
	for stat: StringName in STATS:
		var key: String = String(stat)
		if not data.has(key) or not (data[key] is float or data[key] is int):
			return null
		var value: float = float(data[key])
		if not is_finite(value) or value < 0.0 or value > MAX_VALUE:
			return null
		parsed[key] = value
	var exhausted: Variant = data.get("exhausted", false)
	if not exhausted is bool:
		return null
	parsed["exhausted"] = exhausted
	# A saved game is of a living player.
	parsed[String(HEALTH)] = maxf(parsed[String(HEALTH)], 1.0)
	return parsed


func _set_all(value: float) -> void:
	for stat: StringName in STATS:
		_assign(stat, value)


func _add(stat: StringName, amount: float) -> void:
	_assign(stat, get_stat(stat) + amount)


func _assign(stat: StringName, value: float) -> void:
	value = clampf(value, 0.0, MAX_VALUE)
	var changed: bool = not _values.has(stat) or not is_equal_approx(_values[stat], value)
	_values[stat] = value
	var low: bool = value <= settings.low_threshold
	var low_changed: bool = _low.get(stat, false) != low
	_low[stat] = low
	if changed:
		stat_changed.emit(stat, value)
	if low_changed:
		stat_low_changed.emit(stat, low)
