extends Node
## Developer tool (step 7B), not part of the game. Poses the character in the
## village (real lighting) and saves side and rear screenshots of idle, walk,
## run and jump to user://step7b_screenshots/, then measures how fast the
## planted foot moves relative to the body for walk and run (it should equal
## the ground speed, otherwise the feet slide). Run in a window:
##   <godot> --path . res://tools/model_preview.tscn

const SHOT_DIR: String = "user://step7b_screenshots"

var _world: Node
var _player: PlayerMovement
var _model: PlayerModel


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	await get_tree().process_frame
	PlayerState.reset()
	_world = (load("res://scenes/main/game_world.tscn") as PackedScene).instantiate()
	add_child(_world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_player = _world.get_node("Player") as PlayerMovement
	_model = _player.get_node("Model") as PlayerModel
	_player.camera_rig.set_process_unhandled_input(false)
	_player.set_physics_process(false)
	_model.set_process(false)
	for i: int in 3:
		var zoom := InputEventAction.new()
		zoom.action = &"zoom_in"
		zoom.pressed = true
		_player.camera_rig._unhandled_input(zoom)
	for m: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = m.global_transform * m.get_aabb()
		print("MESH ", m.name, " visible ", m.is_visible_in_tree(), " layers ", m.layers, " aabb ", box,
				" override ", m.material_override, " shadow ", m.cast_shadow, " skel ", m.skeleton, " cam ",
				_player.camera_rig.get_node("SpringArm3D/Camera3D").global_position, " player ", _player.global_position)
	var poses: Dictionary = {
		"idle": [0.0, 0.0, true], "walk": [_player.walk_speed, 0.0, true],
		"run": [_player.sprint_speed, 0.0, true], "jump": [4.0, 6.0, false]}
	for pose_name: String in poses:
		for view: String in ["side", "back"]:
			_player.global_position = Vector3(0, 0.05, 32)
			_player.rotation = Vector3(0, -PI / 2.0 if view == "side" else 0.0, 0)
			_player.velocity = Vector3.ZERO
			_player.reset_physics_interpolation()
			_player.camera_rig.snap_to(0.0)
			await _hold(pose_name, poses[pose_name], 1.1 if pose_name != "jump" else 0.9)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [SHOT_DIR, pose_name, view])
	for speed: float in [1.0, 1.5, 2.0, _player.walk_speed, 3.2]:
		await _measure_sliding("walk", speed)
	for speed: float in [3.6, 4.5, _player.sprint_speed, 7.0]:
		await _measure_sliding("run", speed)
	get_tree().quit()


func _hold(_name: String, setup: Array, seconds: float) -> void:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	var last: int = Time.get_ticks_msec()
	_model.stand_idle()
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		var now: int = Time.get_ticks_msec()
		_model.apply_motion(setup[0], setup[1], setup[2], float(now - last) / 1000.0)
		_model.update_camera_visibility()
		last = now


## Planted foot speed relative to the body, from the skeleton, over frames
## stepped at 120 Hz (the character is not moved; only the pose changes).
func _measure_sliding(label: String, speed: float) -> void:
	_player.rotation = Vector3.ZERO
	_model.stand_idle()
	var skeleton: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	var animation_player: AnimationPlayer = _model.find_children("*", "AnimationPlayer", true, false)[0]
	var bones: Array[int] = []
	for bone_name: String in ["LeftFoot", "LeftToeBase", "LeftToe_End", "RightFoot", "RightToeBase", "RightToe_End"]:
		bones.append(skeleton.find_bone(bone_name))
	var delta: float = 1.0 / 240.0
	var previous: Array[Vector3] = []
	var speeds: Array[float] = []
	# Two seconds of settling, then three seconds recorded. A point on the
	# foot is in contact when it is within 2.5 cm of the ground (the soles are
	# at the model's origin height); a planted point moves toward +Z at the
	# ground speed, because the body moves toward -Z.
	for frame: int in int(5.0 / delta):
		_model.apply_motion(speed, 0.0, true, delta)
		animation_player.advance(delta)
		skeleton.force_update_all_bone_transforms()
		var current: Array[Vector3] = []
		for bone: int in bones:
			current.append(_model.to_local(skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)))
		if frame > int(2.0 / delta) and not previous.is_empty():
			for index: int in bones.size():
				# The ankle bone is about 6 cm above the sole, the toes touch it.
				var contact_height: float = 0.085 if index % 3 == 0 else 0.025
				if current[index].y < contact_height and previous[index].y < contact_height:
					speeds.append((current[index].z - previous[index].z) / delta)
		previous = current
	speeds.sort()
	var median: float = speeds[speeds.size() / 2] if not speeds.is_empty() else NAN
	print("SLIDE %s ground speed %.2f m/s: contact point moves %.2f m/s (%d samples), pose %s scale %.2f" % [
			label, speed, median, speeds.size(), _model.pose, animation_player.speed_scale])
