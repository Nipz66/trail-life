class_name CameraRig
extends Node3D
## Third-person camera. Mouse look, wheel zoom, wall collision (SpringArm3D)
## and smoothing. Lives inside the player scene but is top_level, so it does
## not inherit the body's physics-rate movement.
##
## Jitter: the player body moves in physics ticks, the camera in render
## frames. Physics interpolation is on, so the camera follows the body's
## interpolated transform in _process and is itself not interpolated.

@export_group("Look")
@export var mouse_sensitivity: float = 0.003
@export_range(-89.0, 0.0) var min_pitch_degrees: float = -70.0
@export_range(0.0, 89.0) var max_pitch_degrees: float = 35.0
## Higher is snappier. Applies to look only; position follows exactly.
@export var look_smoothing: float = 30.0
@export_group("Position")
@export var pivot_height: float = 1.5
@export_group("Zoom")
@export var default_distance: float = 5.0
@export var min_distance: float = 2.0
@export var max_distance: float = 9.0
@export var zoom_step: float = 0.6
@export var zoom_smoothing: float = 10.0

var _yaw: float = 0.0
var _pitch: float = deg_to_rad(-20.0)
var _target_yaw: float = 0.0
var _target_pitch: float = deg_to_rad(-20.0)
var _target_distance: float = 5.0

## The player body this camera follows (its parent).
@onready var target: CollisionObject3D = get_parent()
@onready var _arm: SpringArm3D = $SpringArm3D


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_target_distance = clampf(default_distance, min_distance, max_distance)
	_arm.spring_length = _target_distance
	# The arm must never collide with the player's own body.
	if target != null:
		_arm.add_excluded_object(target.get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		var motion: InputEventMouseMotion = event
		_target_yaw = wrapf(_target_yaw - motion.relative.x * mouse_sensitivity, -PI, PI)
		_target_pitch = clampf(
				_target_pitch - motion.relative.y * mouse_sensitivity,
				deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))
	elif event.is_action_pressed("zoom_in"):
		_target_distance = clampf(_target_distance - zoom_step, min_distance, max_distance)
	elif event.is_action_pressed("zoom_out"):
		_target_distance = clampf(_target_distance + zoom_step, min_distance, max_distance)


func _process(delta: float) -> void:
	if target != null:
		global_position = target.get_global_transform_interpolated().origin \
				+ Vector3.UP * pivot_height
	# 1 - exp(-k * dt) gives the same smoothing at any frame rate.
	var look_weight: float = 1.0 - exp(-look_smoothing * delta)
	_yaw = lerp_angle(_yaw, _target_yaw, look_weight)
	_pitch = lerpf(_pitch, _target_pitch, look_weight)
	rotation = Vector3(_pitch, _yaw, 0.0)
	var zoom_weight: float = 1.0 - exp(-zoom_smoothing * delta)
	_arm.spring_length = lerpf(_arm.spring_length, _target_distance, zoom_weight)


## The yaw the player currently sees, in radians. Movement uses it.
func get_yaw() -> float:
	return _yaw


## Puts the camera behind a facing at once (spawn, respawn, load, map
## change): position, look and arm length jump straight to their targets, so
## nothing glides in from the old place.
func snap_to(yaw: float) -> void:
	_yaw = wrapf(yaw, -PI, PI)
	_target_yaw = _yaw
	_pitch = _target_pitch
	if target != null:
		global_position = target.global_position + Vector3.UP * pivot_height
	rotation = Vector3(_pitch, _yaw, 0.0)
	if _arm != null:
		_arm.spring_length = _target_distance
