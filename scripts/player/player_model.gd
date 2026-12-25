class_name PlayerModel
extends Node3D
## The player's character (step 7B): picks idle, walk, run or the jump pose
## from how the body moves, blends between them, and matches the clip speed
## to the real ground speed so the feet do not slide. It also stands in idle
## when the Player node is disabled (job, shop and inventory screens), and
## hides when the camera is pushed very close. It only reads the body; it
## never moves it.
##
## The imported clips have no fall pose, so falling holds the jump tuck pose.
## The Jump clip carries a baked 1 m rise in the hips; that is flattened here
## because the physics body already does the rising.

enum Pose { IDLE, WALK, RUN, AIR }

const CLIP_PREFIX: String = "Human Armature|"
const IDLE_CLIP: StringName = &"Idle"
const WALK_CLIP: StringName = &"Walk"
const RUN_CLIP: StringName = &"Run"
const JUMP_CLIP: StringName = &"Jump"
## Hips height written into every key of the Jump clip (the clip's lowest).
const JUMP_HIPS_HEIGHT: float = 0.036
## Below this ground speed (m/s) the character stands still.
const STAND_SPEED: float = 0.15

## Ground speed the Walk clip covers at speed_scale 1, measured from the
## planted foot in the imported clip (model scale 0.316,
## checked with tools/model_preview).
@export var walk_clip_speed: float = 1.57
## The same for the Run clip.
@export var run_clip_speed: float = 4.17
## From this speed up, the Run clip is used (with a little hysteresis). The
## game's walk_speed (4 m/s) is far above the Walk clip's natural pace
## (1.57 m/s) but close to the Run clip's (4.17 m/s), so walking in the game
## plays Run at about 0.96x and sprinting plays it at 1.7x. The Walk clip
## shows while speeding up, slowing down or at low (analog) speeds.
@export var run_from_speed: float = 2.6
@export var run_hysteresis: float = 0.4
@export_range(0.0, 0.5) var blend_time: float = 0.18
@export_range(0.0, 0.5) var landing_blend_time: float = 0.12
@export var min_speed_scale: float = 0.5
@export var max_speed_scale: float = 2.0
@export_group("Air")
## Seconds in the air before the jump pose shows (stops flicker on bumps).
@export var air_delay: float = 0.08
## Clip time where the jump pose starts after a jump, and after walking off
## an edge, and where it is held while the body is still in the air.
@export var jump_start_time: float = 0.12
@export var fall_start_time: float = 0.3
@export var air_hold_time: float = 0.4
@export_group("Camera")
## The model hides (still casting its shadow) when the camera is closer
## than hide_distance to the chest, and shows again beyond show_distance.
@export var hide_distance: float = 1.0
@export var show_distance: float = 1.25
@export var chest_height: float = 1.2
@export var camera: Camera3D
@export_group("Look")
## Replaces the imported material (the village clothes palette).
@export var clothes_material: Material

var pose: Pose = Pose.IDLE

var _body: CharacterBody3D
var _player: AnimationPlayer
var _clips: Dictionary = {}
var _meshes: Array[MeshInstance3D] = []
var _air_time: float = 0.0
var _model_hidden: bool = false


## Which pose a ground speed and floor state call for. Pure, so tests can
## call it without a scene.
static func choose_pose(ground_speed: float, airborne: bool, previous: Pose,
		run_from: float, hysteresis: float) -> Pose:
	if airborne:
		return Pose.AIR
	if ground_speed < STAND_SPEED:
		return Pose.IDLE
	var run_edge: float = run_from - hysteresis if previous == Pose.RUN \
			else run_from
	return Pose.RUN if ground_speed >= run_edge else Pose.WALK


## Playback speed that makes a clip's planted foot match the ground.
static func speed_scale_for(ground_speed: float, clip_speed: float,
		lowest: float, highest: float) -> float:
	if clip_speed <= 0.0:
		return 1.0
	return clampf(ground_speed / clip_speed, lowest, highest)


func _ready() -> void:
	_body = get_parent() as CharacterBody3D
	for node: Node in find_children("*", "AnimationPlayer", true, false):
		_player = node as AnimationPlayer
	if _player == null:
		push_error("PlayerModel: the character has no AnimationPlayer.")
		set_process(false)
		return
	for node: Node in find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		_meshes.append(mesh)
		if clothes_material != null:
			mesh.material_override = clothes_material
	_find_clips()
	_player.playback_default_blend_time = blend_time
	_play(Pose.IDLE, 0.0)


func _find_clips() -> void:
	for clip_name: StringName in [IDLE_CLIP, WALK_CLIP, RUN_CLIP, JUMP_CLIP]:
		var full: StringName = StringName(CLIP_PREFIX + String(clip_name))
		if not _player.has_animation(full):
			push_error("PlayerModel: clip '%s' is missing." % full)
			continue
		_clips[clip_name] = full
		var animation: Animation = _player.get_animation(full)
		if clip_name == JUMP_CLIP:
			animation.loop_mode = Animation.LOOP_NONE
			_flatten_hips(animation)
		else:
			animation.loop_mode = Animation.LOOP_LINEAR


## Sets the hips' height to a constant in every key of a clip.
func _flatten_hips(animation: Animation) -> void:
	for track: int in animation.get_track_count():
		if animation.track_get_type(track) != Animation.TYPE_POSITION_3D \
				or not str(animation.track_get_path(track)).ends_with(":Hips"):
			continue
		for key: int in animation.track_get_key_count(track):
			var value: Vector3 = animation.track_get_key_value(track, key)
			value.y = JUMP_HIPS_HEIGHT
			animation.track_set_key_value(track, key, value)


func _notification(what: int) -> void:
	# A screen (job, shop, inventory) disables the Player node, which would
	# freeze the model mid-step. Stand in idle first. A paused game does not
	# send this, so pausing still freezes the pose.
	if what == NOTIFICATION_DISABLED and _player != null:
		stand_idle()


## Snaps to the first idle frame at once, with no blend.
func stand_idle() -> void:
	_air_time = 0.0
	_play(Pose.IDLE, 0.0)
	_player.seek(0.0, true)


func _process(delta: float) -> void:
	if _body == null:
		return
	var horizontal: float = Vector2(_body.velocity.x, _body.velocity.z).length()
	apply_motion(horizontal, _body.velocity.y, _body.is_on_floor(), delta)
	update_camera_visibility()


## Chooses and plays the pose for one frame of motion. Called by _process;
## public so the screenshot tool can pose the character.
func apply_motion(ground_speed: float, vertical_speed: float, on_floor: bool,
		delta: float) -> void:
	if on_floor:
		_air_time = 0.0
	else:
		_air_time += delta
	var airborne: bool = not on_floor and (_air_time > air_delay or vertical_speed > 2.0)
	var wanted: Pose = choose_pose(ground_speed, airborne, pose, run_from_speed, run_hysteresis)
	if wanted != pose:
		var started_in_air: bool = wanted == Pose.AIR
		var blend: float = blend_time if started_in_air or pose != Pose.AIR \
				else landing_blend_time
		_play(wanted, blend, vertical_speed)
	match pose:
		Pose.WALK:
			_player.speed_scale = speed_scale_for(ground_speed, walk_clip_speed,
					min_speed_scale, max_speed_scale)
		Pose.RUN:
			_player.speed_scale = speed_scale_for(ground_speed, run_clip_speed,
					min_speed_scale, max_speed_scale)
		Pose.IDLE:
			_player.speed_scale = 1.0
		Pose.AIR:
			# Hold the tuck pose while still in the air.
			if _player.current_animation_position >= air_hold_time:
				_player.seek(air_hold_time, true)
				_player.pause()
			else:
				_player.speed_scale = 1.0


func _play(new_pose: Pose, blend: float, vertical_speed: float = 0.0) -> void:
	pose = new_pose
	var clip: StringName
	match new_pose:
		Pose.WALK:
			clip = WALK_CLIP
		Pose.RUN:
			clip = RUN_CLIP
		Pose.AIR:
			clip = JUMP_CLIP
		_:
			clip = IDLE_CLIP
	if not _clips.has(clip):
		return
	_player.play(_clips[clip], blend)
	if new_pose == Pose.AIR:
		_player.seek(jump_start_time if vertical_speed > 1.0 else fall_start_time, false)


func update_camera_visibility() -> void:
	if camera == null:
		return
	var chest: Vector3 = global_position + Vector3.UP * chest_height
	var distance: float = camera.global_position.distance_to(chest)
	var hide_now: bool = _model_hidden
	if distance < hide_distance:
		hide_now = true
	elif distance > show_distance:
		hide_now = false
	if hide_now == _model_hidden:
		return
	_model_hidden = hide_now
	var mode: GeometryInstance3D.ShadowCastingSetting = \
			GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if hide_now \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for mesh: MeshInstance3D in _meshes:
		mesh.cast_shadow = mode


## True while the model is hidden because the camera is very close.
func is_model_hidden() -> bool:
	return _model_hidden
