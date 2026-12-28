class_name PlayerInteraction
extends Node3D
## Finds the nearest Interactable in front of the player (a ShapeCast3D box
## that covers low and high objects), ignores any behind a wall, and interacts with
## the "interact" action. Tells listeners what to show through prompt_changed.
## The box faces where the camera looks, not where the body last turned.

## Empty text means: hide the prompt.
signal prompt_changed(text: String)

const PROMPT_FORMAT: String = "[E] %s"
## Physics layer 1: solid world geometry blocks the line of sight.
const WORLD_LAYER_MASK: int = 1

## Where the line of sight starts, above the body's feet.
@export var eye_height: float = 1.4

var _target: Interactable = null
var _shown_text: String = ""

@onready var camera_rig: CameraRig = $"../CameraRig"
@onready var _body: CollisionObject3D = get_parent()
@onready var _reach: ShapeCast3D = $Reach


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and _is_usable(_target):
		_target.interact(_body)
		_refresh_prompt()
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if camera_rig != null:
		global_rotation = Vector3(0.0, camera_rig.get_yaw(), 0.0)
	_target = _find_nearest()
	_refresh_prompt()


func _find_nearest() -> Interactable:
	var nearest: Interactable = null
	var nearest_distance: float = INF
	_reach.force_shapecast_update()
	for index: int in _reach.get_collision_count():
		var candidate: Interactable = _reach.get_collider(index) as Interactable
		if not _is_usable(candidate) or not _has_line_of_sight(candidate):
			continue
		var distance: float = _body.global_position.distance_squared_to(
				candidate.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = candidate
	return nearest


func _is_usable(candidate: Interactable) -> bool:
	return candidate != null and is_instance_valid(candidate) \
			and candidate.is_inside_tree() and candidate.enabled


## True when no world geometry sits between the player's eyes and the object.
func _has_line_of_sight(candidate: Interactable) -> bool:
	var space: PhysicsDirectSpaceState3D = _body.get_world_3d().direct_space_state
	var from: Vector3 = _body.global_position + Vector3.UP * eye_height
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			from, candidate.global_position, WORLD_LAYER_MASK,
			[_body.get_rid(), candidate.get_rid()])
	return space.intersect_ray(query).is_empty()


func _refresh_prompt() -> void:
	var text: String = ""
	if _is_usable(_target):
		text = PROMPT_FORMAT % _target.get_prompt()
	if text != _shown_text:
		_shown_text = text
		prompt_changed.emit(text)
