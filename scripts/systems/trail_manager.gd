extends Node
## Progress on the trail: which checkpoints have been reached, which
## discoveries found, the last checkpoint (where a collapse on the trail wakes
## the player) and whether the player has ever arrived at the campsite (Step 9
## needs it). Autoload named "TrailManager" (no class_name, it would clash with
## the Autoload name). It owns data only: the trail's Area3D nodes call it, and
## the world listens to its signals for the HUD messages. It calls nobody.
##
## Saved shape: {"checkpoints": [id, ..], "discoveries": [id, ..],
## "last_checkpoint": id or "", "finished": bool}. A save without the section
## loads with nothing reached.

## A checkpoint became the last checkpoint (not sent when the player walks
## through the one that already is). first_time: never reached before.
signal checkpoint_reached(checkpoint_id: StringName, first_time: bool)
## A discovery was found for the first time.
signal discovery_found(discovery_id: StringName, display_name: String)
## The player arrived at the campsite (once per hike).
signal campsite_reached(first_time: bool)

## Saved lists longer than this are rejected as corrupt.
const MAX_SAVED_IDS: int = 64

var last_checkpoint: StringName = &""
var finished: bool = false

var _checkpoints: Array[StringName] = []
var _discoveries: Array[StringName] = []
## Not saved: the campsite message shows once per hike.
var _at_campsite_this_hike: bool = false


func _ready() -> void:
	SaveManager.register(&"trail", self)


func has_reached(checkpoint_id: StringName) -> bool:
	return _checkpoints.has(checkpoint_id)


func has_found(discovery_id: StringName) -> bool:
	return _discoveries.has(discovery_id)


func get_reached() -> Array[StringName]:
	return _checkpoints.duplicate()


func get_found() -> Array[StringName]:
	return _discoveries.duplicate()


## A new hike starts at the gate: the last checkpoint is forgotten, so a
## collapse before the first checkpoint wakes the player in the village.
## Reached checkpoints and discoveries stay reached.
func start_hike() -> void:
	last_checkpoint = &""
	_at_campsite_this_hike = false


## The player walked into a checkpoint. Returns true when it became the last
## checkpoint (and the signal was sent).
func reach_checkpoint(checkpoint_id: StringName) -> bool:
	if checkpoint_id.is_empty() or last_checkpoint == checkpoint_id:
		return false
	var first_time: bool = not _checkpoints.has(checkpoint_id)
	if first_time:
		_checkpoints.append(checkpoint_id)
	last_checkpoint = checkpoint_id
	checkpoint_reached.emit(checkpoint_id, first_time)
	return true


## The player came close to a discovery. Returns true the first time only.
func find_discovery(discovery_id: StringName, display_name: String) -> bool:
	if discovery_id.is_empty() or _discoveries.has(discovery_id):
		return false
	_discoveries.append(discovery_id)
	discovery_found.emit(discovery_id, display_name)
	return true


## The player walked onto the campsite pad. Returns true once per hike.
func arrive_at_campsite() -> bool:
	if _at_campsite_this_hike:
		return false
	_at_campsite_this_hike = true
	var first_time: bool = not finished
	finished = true
	campsite_reached.emit(first_time)
	return true


# ---- Save ------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"checkpoints": _to_strings(_checkpoints),
		"discoveries": _to_strings(_discoveries),
		"last_checkpoint": String(last_checkpoint),
		"finished": finished,
	}


func validate_dict(data: Dictionary) -> bool:
	return _parse_dict(data) != null


## On bad data returns false and changes nothing.
func from_dict(data: Dictionary) -> bool:
	var parsed_data: Variant = _parse_dict(data)
	if parsed_data == null:
		return false
	var parsed: Dictionary = parsed_data
	_checkpoints = parsed["checkpoints"]
	_discoveries = parsed["discoveries"]
	last_checkpoint = parsed["last_checkpoint"]
	finished = parsed["finished"]
	_at_campsite_this_hike = false
	return true


## New Game: nothing reached.
func reset() -> void:
	_checkpoints.clear()
	_discoveries.clear()
	last_checkpoint = &""
	finished = false
	_at_campsite_this_hike = false


func _parse_dict(data: Dictionary) -> Variant:
	var checkpoints: Variant = _parse_ids(data.get("checkpoints"))
	var discoveries: Variant = _parse_ids(data.get("discoveries"))
	var last: Variant = data.get("last_checkpoint")
	var done: Variant = data.get("finished")
	if checkpoints == null or discoveries == null or not last is String or not done is bool:
		return null
	var last_id: StringName = StringName(last as String)
	if not last_id.is_empty() and not (checkpoints as Array[StringName]).has(last_id):
		return null
	return {"checkpoints": checkpoints, "discoveries": discoveries,
			"last_checkpoint": last_id, "finished": done}


## A list of unique, non-empty strings, or null.
func _parse_ids(value: Variant) -> Variant:
	if not value is Array or (value as Array).size() > MAX_SAVED_IDS:
		return null
	var ids: Array[StringName] = []
	for item: Variant in value as Array:
		if not item is String or (item as String).is_empty():
			return null
		var id: StringName = StringName(item as String)
		if ids.has(id):
			return null
		ids.append(id)
	return ids


func _to_strings(ids: Array[StringName]) -> Array:
	var result: Array = []
	for id: StringName in ids:
		result.append(String(id))
	return result
