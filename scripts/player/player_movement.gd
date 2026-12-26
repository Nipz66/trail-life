class_name PlayerMovement
extends CharacterBody3D
## Walk, sprint, jump and gravity for the player body. Movement is relative to
## the camera's yaw. Everything uses delta, so it behaves the same at any
## frame rate. The body is placed on spawn from PlayerState (Continue) or the
## spawn point (New Game, old saves, bad positions) and returns to the spawn
## point if it falls out of the map. The map's size and fall limit come from
## the GameMap node (group "game_map"), so each map brings its own.

## Anything higher than this is treated as outside the map.
const MAX_HEIGHT: float = 200.0
## Used only when the scene has no GameMap.
const DEFAULT_HALF_EXTENT: float = 52.0
const DEFAULT_FALL_LIMIT: float = -20.0
## Physics layer 1: solid world geometry.
const WORLD_LAYER_MASK: int = 1
## The start check uses a capsule a little thinner than the body (radius 0.4)
## and raised off its feet, so standing on a floor or a slope never counts as
## being inside geometry.
const START_CHECK_RADIUS: float = 0.34
const START_CHECK_HEIGHT: float = 1.4
const START_CHECK_LIFT: float = 0.25
## Slower than this (m/s) counts as standing still for energy and drain.
const MOVING_SPEED: float = 0.3
## Seconds over which the measured slope is smoothed.
const GRADE_SMOOTHING: float = 0.15
## A start position needs ground below it within this distance.
const GROUND_SEARCH_DEPTH: float = 60.0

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

## Read from the map on spawn (see GameMap).
var map_half_extent: float = DEFAULT_HALF_EXTENT
var fall_limit: float = DEFAULT_FALL_LIMIT
var survival_zone: int = GameMap.SurvivalZone.TOWN

var _start_check_pending: bool = false
var _activity: SurvivalActivity = SurvivalActivity.new()
## Smoothed rise over run of the ground under the feet (uphill detection).
var _grade: float = 0.0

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


## True when a body standing with its feet at `feet` would be free: a slightly
## smaller, raised capsule touches no world geometry, and there is ground
## below (so a position inside a building or under the terrain is refused).
static func is_start_clear(space: PhysicsDirectSpaceState3D, feet: Vector3,
		exclude: Array[RID] = []) -> bool:
	if not feet.is_finite():
		return false
	var capsule := CapsuleShape3D.new()
	capsule.radius = START_CHECK_RADIUS
	capsule.height = START_CHECK_HEIGHT
	var shape_query := PhysicsShapeQueryParameters3D.new()
	shape_query.shape = capsule
	shape_query.transform = Transform3D(Basis.IDENTITY,
			feet + Vector3.UP * (START_CHECK_LIFT + START_CHECK_HEIGHT * 0.5))
	shape_query.collision_mask = WORLD_LAYER_MASK
	shape_query.exclude = exclude
	if not space.intersect_shape(shape_query, 1).is_empty():
		return false
	var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * START_CHECK_LIFT,
			feet + Vector3.DOWN * GROUND_SEARCH_DEPTH, WORLD_LAYER_MASK, exclude)
	ray.hit_back_faces = false
	return not space.intersect_ray(ray).is_empty()


func _ready() -> void:
	floor_snap_length = 0.4
	_read_map_limits()
	if PlayerState.has_pose and not needs_respawn(
			PlayerState.pose_position, fall_limit, map_half_extent):
		_place(PlayerState.pose_position, PlayerState.pose_yaw)
		# Large collision shapes (the terrain) cannot be queried until the
		# physics server has synced once, so the check waits for the first
		# physics tick (it runs before the body moves).
		_start_check_pending = true
	else:
		go_to_spawn_point()


## True while a saved position still has to be checked against the map.
func is_start_check_pending() -> bool:
	return _start_check_pending


func _read_map_limits() -> void:
	var map: GameMap = get_tree().get_first_node_in_group("game_map") as GameMap
	if map == null:
		push_warning("PlayerMovement: no GameMap in group 'game_map'; using default limits.")
		map_half_extent = DEFAULT_HALF_EXTENT
		fall_limit = DEFAULT_FALL_LIMIT
		return
	map_half_extent = map.half_extent
	fall_limit = map.fall_limit
	survival_zone = map.survival_zone


func _physics_process(delta: float) -> void:
	if _start_check_pending:
		_start_check_pending = false
		if not is_start_clear(get_world_3d().direct_space_state, global_position, [get_rid()]):
			go_to_spawn_point()
	if needs_respawn(global_position, fall_limit, map_half_extent):
		go_to_spawn_point()

	var input_vector: Vector2 = Input.get_vector(
			"move_left", "move_right", "move_forward", "move_back")
	var camera_yaw: float = camera_rig.get_yaw() if camera_rig != null else rotation.y
	var direction: Vector3 = Vector3(input_vector.x, 0.0, input_vector.y) \
			.rotated(Vector3.UP, camera_yaw)

	var on_floor: bool = is_on_floor()
	var sprint_wanted: bool = Input.is_action_pressed("sprint") and SurvivalManager.can_sprint()
	var speed: float = sprint_speed if sprint_wanted else walk_speed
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
	_report_activity(delta, direction != Vector3.ZERO, sprint_wanted)


## Tells SurvivalManager what this step was: still, walking, sprinting, and the
## grade being climbed. Nothing drains while this node is disabled or paused,
## because then this function does not run.
func _report_activity(delta: float, wants_to_move: bool, sprint_wanted: bool) -> void:
	var real: Vector3 = get_real_velocity()
	var ground_speed: float = Vector2(real.x, real.z).length()
	var moving: bool = wants_to_move and ground_speed > MOVING_SPEED
	var raw_grade: float = 0.0
	if is_on_floor() and moving:
		raw_grade = real.y / ground_speed
	_grade = lerpf(_grade, raw_grade, 1.0 - exp(-delta / GRADE_SMOOTHING))
	_activity.moving = moving
	_activity.sprinting = sprint_wanted and moving and is_on_floor()
	_activity.grade = _grade
	_activity.uphill_multiplier = InventoryManager.get_uphill_multiplier()
	_activity.zone = survival_zone
	SurvivalManager.advance(delta, _activity)


## Moves the player to a new pose at once (a map change, waking at a
## checkpoint): clears the velocity, resets physics interpolation (the body and
## the model) and the camera, re-reads the map's limits and survival zone (the
## map may have changed) and records the pose.
func teleport_to(new_position: Vector3, yaw: float) -> void:
	_read_map_limits()
	_start_check_pending = false
	_grade = 0.0
	_place(new_position, yaw)
	PlayerState.update_pose(global_position, rotation.y)


## Puts the player at the map's spawn point (a collapse, a fall out of the map).
func go_to_spawn_point() -> void:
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
