class_name PlayerMovement
extends CharacterBody3D
## Walk, sprint, jump and gravity for the player body. Movement is relative to
## the camera's yaw. Everything uses delta, so it behaves the same at any
## frame rate. The body is placed on spawn from PlayerState (Continue) or the
## spawn point (New Game, old saves, bad positions) and returns to the spawn
## point if it falls out of the map.

## Anything higher than this is treated as outside the map.
const MAX_HEIGHT: float = 200.0

@export_group("Speed")
@export var walk_speed: float = 4.0
@export var sprint_speed: float = 7.0
## Metres per second gained per second.
@export var ground_acceleration: float = 40.0
@export var ground_deceleration: float = 50.0
@export var air_acceleration: float = 12.0
## How fast the body turns toward its movement direction.
@export var turn_speed: float = 12.0
@export_group("Jump")
@export var jump_velocity: float = 7.5
@export var gravity: float = 22.0
@export var max_fall_speed: float = 40.0
@export_group("Map limits")
@export var fall_limit: float = -20.0
## Half the width of the playable square. Beyond this the player respawns.
@export var map_half_extent: float = 52.0

@onready var camera_rig: CameraRig = $CameraRig
@onready var interaction: PlayerInteraction = $Interaction


## True when a position is not inside the playable map. Pure, so tests can
## call it without a scene.
static func needs_respawn(position: Vector3, fall_limit_y: float,
		half_extent: float) -> bool:
	if not position.is_finite():
		return true
	return position.y < fall_limit_y or position.y > MAX_HEIGHT \
			or absf(position.x) > half_extent or absf(position.z) > half_extent


func _ready() -> void:
	floor_snap_length = 0.4
	if PlayerState.has_pose and not needs_respawn(
			PlayerState.pose_position, fall_limit, map_half_extent):
		_place(PlayerState.pose_position, PlayerState.pose_yaw)
	else:
		_go_to_spawn_point()


func _physics_process(delta: float) -> void:
	if needs_respawn(global_position, fall_limit, map_half_extent):
		_go_to_spawn_point()

	var input_vector: Vector2 = Input.get_vector(
			"move_left", "move_right", "move_forward", "move_back")
	var camera_yaw: float = camera_rig.get_yaw() if camera_rig != null else rotation.y
	var direction: Vector3 = Vector3(input_vector.x, 0.0, input_vector.y) \
			.rotated(Vector3.UP, camera_yaw)

	var on_floor: bool = is_on_floor()
	var speed: float = sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var wanted: Vector2 = Vector2(direction.x, direction.z) * speed
	var acceleration: float = air_acceleration
	if on_floor:
		acceleration = ground_acceleration if direction != Vector3.ZERO \
				else ground_deceleration
	var horizontal: Vector2 = Vector2(velocity.x, velocity.z) \
			.move_toward(wanted, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y

	if on_floor:
		velocity.y = maxf(velocity.y, 0.0)
		if Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity
	else:
		velocity.y = maxf(velocity.y - gravity * delta, -max_fall_speed)

	if direction.length_squared() > 0.01:
		var wanted_yaw: float = atan2(-direction.x, -direction.z)
		rotation.y = lerp_angle(rotation.y, wanted_yaw, 1.0 - exp(-turn_speed * delta))

	move_and_slide()
	PlayerState.update_pose(global_position, rotation.y)


func _go_to_spawn_point() -> void:
	var spawn: Node3D = get_tree().get_first_node_in_group("spawn_point") as Node3D
	if spawn == null:
		push_warning("PlayerMovement: no node in group 'spawn_point'; using the origin.")
		_place(Vector3(0.0, 0.5, 0.0), 0.0)
		return
	_place(spawn.global_position, spawn.global_rotation.y)


func _place(new_position: Vector3, yaw: float) -> void:
	global_position = new_position
	rotation = Vector3(0.0, yaw, 0.0)
	velocity = Vector3.ZERO
	# Without this the body would be drawn sliding in from its old position.
	reset_physics_interpolation()
	if camera_rig != null:
		camera_rig.snap_to(yaw)
