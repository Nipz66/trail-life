extends Node
## Keeps the player's map, saved position and facing, so Continue can restore
## them before the world and the player node exist. Autoload named
## "PlayerState" (no class_name, it would clash with the Autoload name). It
## owns data only: the world sets the map when it changes it, the player node
## writes its pose here every physics tick and reads it again when it spawns.
##
## Saved shape: {"map": id, "has_pose": false} or
## {"map": id, "has_pose": true, "x": .., "y": .., "z": .., "yaw": ..} (yaw in
## radians). A save without "map" is in the village. An unknown map id loads
## the village with no pose (its spawn point) and a warning.

## Saved numbers beyond this are rejected as corrupt. It also keeps every value
## inside float32 range, which Vector3 uses.
const MAX_ABS_VALUE: float = 1000000.0

## Id of the map the player is on (see MapCatalog).
var map_id: StringName = MapCatalog.VILLAGE
var has_pose: bool = false
var pose_position: Vector3 = Vector3.ZERO
## Facing as a rotation around the Y axis, in radians, between -PI and PI.
var pose_yaw: float = 0.0


func _ready() -> void:
	SaveManager.register(&"player", self)


## Called by the player every physics tick. Ignores a pose that is not finite.
func update_pose(new_position: Vector3, yaw: float) -> void:
	if not new_position.is_finite() or not is_finite(yaw):
		return
	has_pose = true
	pose_position = new_position
	pose_yaw = wrapf(yaw, -PI, PI)


## The world moved the player to another map (the pose follows at once).
func set_map(new_map_id: StringName) -> void:
	if not MapCatalog.has_map(new_map_id):
		push_error("PlayerState: unknown map '%s'." % new_map_id)
		return
	map_id = new_map_id


## New Game: the village, no pose, so the player uses its spawn point.
func reset() -> void:
	map_id = MapCatalog.VILLAGE
	has_pose = false
	pose_position = Vector3.ZERO
	pose_yaw = 0.0


func to_dict() -> Dictionary:
	if not has_pose:
		return {"map": String(map_id), "has_pose": false}
	return {
		"map": String(map_id),
		"has_pose": true,
		"x": pose_position.x,
		"y": pose_position.y,
		"z": pose_position.z,
		"yaw": pose_yaw,
	}


## Checks save data without changing anything. Same rules as from_dict().
func validate_dict(data: Dictionary) -> bool:
	return _parse_dict(data) != null


## On any problem returns false and leaves the current state untouched.
func from_dict(data: Dictionary) -> bool:
	var parsed_data: Variant = _parse_dict(data)
	if parsed_data == null:
		return false
	var parsed: Dictionary = parsed_data
	if parsed["unknown_map"]:
		push_warning("PlayerState: unknown map '%s' in the save; loading the village." \
				% data.get("map"))
	map_id = parsed["map"]
	has_pose = parsed["has_pose"]
	pose_position = parsed["position"]
	pose_yaw = parsed["yaw"]
	return true


## Returns clean values ({map, unknown_map, has_pose, position, yaw}) or null
## if invalid.
func _parse_dict(data: Dictionary) -> Variant:
	var flag: Variant = data.get("has_pose")
	if typeof(flag) != TYPE_BOOL:
		return null
	var saved_map: Variant = data.get("map", String(MapCatalog.VILLAGE))
	if typeof(saved_map) != TYPE_STRING:
		return null
	var map: StringName = StringName(saved_map as String)
	if not MapCatalog.has_map(map):
		# A map this version does not know: its spawn point in the village.
		return {"map": MapCatalog.VILLAGE, "unknown_map": true, "has_pose": false,
				"position": Vector3.ZERO, "yaw": 0.0}
	if not flag:
		return {"map": map, "unknown_map": false, "has_pose": false,
				"position": Vector3.ZERO, "yaw": 0.0}

	var x: Variant = _to_bounded_number(data.get("x"))
	var y: Variant = _to_bounded_number(data.get("y"))
	var z: Variant = _to_bounded_number(data.get("z"))
	var yaw: Variant = _to_bounded_number(data.get("yaw"))
	if x == null or y == null or z == null or yaw == null:
		return null
	return {
		"map": map,
		"unknown_map": false,
		"has_pose": true,
		"position": Vector3(x, y, z),
		"yaw": wrapf(float(yaw), -PI, PI),
	}


## Returns the number as a float, or null if it is not a number, is NaN or
## infinite, or is absurdly large.
func _to_bounded_number(value: Variant) -> Variant:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return null
	var number: float = value
	if not is_finite(number) or absf(number) > MAX_ABS_VALUE:
		return null
	return number
