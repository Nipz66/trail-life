extends Node
## Keeps the player's saved position and facing, so Continue can restore them
## before the player node exists. Autoload named "PlayerState" (no class_name,
## it would clash with the Autoload name). It owns data only: the player node
## writes its pose here every physics tick and reads it again when it spawns.
##
## Saved shape: {"has_pose": false} or
## {"has_pose": true, "x": .., "y": .., "z": .., "yaw": ..} (yaw in radians).

## Saved numbers beyond this are rejected as corrupt. It also keeps every value
## inside float32 range, which Vector3 uses.
const MAX_ABS_VALUE: float = 1000000.0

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


## New Game: no pose, so the player uses the normal spawn point.
func reset() -> void:
	has_pose = false
	pose_position = Vector3.ZERO
	pose_yaw = 0.0


func to_dict() -> Dictionary:
	if not has_pose:
		return {"has_pose": false}
	return {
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
	has_pose = parsed["has_pose"]
	pose_position = parsed["position"]
	pose_yaw = parsed["yaw"]
	return true


## Returns clean values ({has_pose, position, yaw}) or null if invalid.
func _parse_dict(data: Dictionary) -> Variant:
	var flag: Variant = data.get("has_pose")
	if typeof(flag) != TYPE_BOOL:
		return null
	if not flag:
		return {"has_pose": false, "position": Vector3.ZERO, "yaw": 0.0}

	var x: Variant = _to_bounded_number(data.get("x"))
	var y: Variant = _to_bounded_number(data.get("y"))
	var z: Variant = _to_bounded_number(data.get("z"))
	var yaw: Variant = _to_bounded_number(data.get("yaw"))
	if x == null or y == null or z == null or yaw == null:
		return null
	return {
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
