extends "res://tests/base_test_case.gd"
## Player model tests (step 7B): pose choice and clip speed, the imported
## clips and their loops, the flattened jump, size and facing, standing in
## idle when the Player node is disabled, freezing when the tree is paused,
## and hiding when the camera is very close.

const PlayerScene: PackedScene = preload("res://scenes/player/player.tscn")
const IDLE: String = "Human Armature|Idle"

var _player: Node3D = null
var _helpers: Array[Node] = []
var _saved_pose: Dictionary = PlayerState.to_dict()


func teardown() -> void:
	if get_tree_safe() != null and get_tree_safe().paused:
		get_tree_safe().paused = false
	for helper: Node in _helpers:
		helper.get_parent().remove_child(helper)
		helper.free()
	_helpers.clear()
	if _player != null:
		_player.get_parent().remove_child(_player)
		_player.free()
		_player = null
	PlayerState.from_dict(_saved_pose)


func get_tree_safe() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _make_player() -> PlayerModel:
	var map := GameMap.new()
	map.add_to_group("game_map")
	var spawn := Marker3D.new()
	spawn.add_to_group("spawn_point")
	for helper: Node in [map, spawn]:
		get_tree_safe().root.add_child(helper)
		_helpers.append(helper)
	_player = PlayerScene.instantiate()
	get_tree_safe().root.add_child(_player)
	return _player.get_node("Model") as PlayerModel


func _animation_player(model: PlayerModel) -> AnimationPlayer:
	return model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer


func test_pose_follows_speed_and_floor() -> void:
	var run_from: float = 2.6
	var hysteresis: float = 0.4
	assert_eq(PlayerModel.choose_pose(0.0, false, PlayerModel.Pose.IDLE, run_from, hysteresis),
			PlayerModel.Pose.IDLE)
	assert_eq(PlayerModel.choose_pose(1.5, false, PlayerModel.Pose.IDLE, run_from, hysteresis),
			PlayerModel.Pose.WALK)
	assert_eq(PlayerModel.choose_pose(4.0, false, PlayerModel.Pose.WALK, run_from, hysteresis),
			PlayerModel.Pose.RUN)
	assert_eq(PlayerModel.choose_pose(7.0, true, PlayerModel.Pose.RUN, run_from, hysteresis),
			PlayerModel.Pose.AIR, "in the air is always the jump pose")
	# Hysteresis: 2.3 m/s keeps running, but does not start running.
	assert_eq(PlayerModel.choose_pose(2.3, false, PlayerModel.Pose.RUN, run_from, hysteresis),
			PlayerModel.Pose.RUN)
	assert_eq(PlayerModel.choose_pose(2.3, false, PlayerModel.Pose.WALK, run_from, hysteresis),
			PlayerModel.Pose.WALK)


func test_clip_speed_matches_ground_speed() -> void:
	assert_true(is_equal_approx(PlayerModel.speed_scale_for(5.25, 5.25, 0.5, 2.0), 1.0))
	assert_true(is_equal_approx(PlayerModel.speed_scale_for(7.0, 5.25, 0.5, 2.0), 7.0 / 5.25))
	assert_eq(PlayerModel.speed_scale_for(100.0, 5.25, 0.5, 2.0), 2.0)
	assert_eq(PlayerModel.speed_scale_for(0.1, 5.25, 0.5, 2.0), 0.5)
	assert_eq(PlayerModel.speed_scale_for(3.0, 0.0, 0.5, 2.0), 1.0)
	# The speeds come from player.tscn: walking plays the Walk clip and
	# sprinting the Run clip, both inside the allowed scale range.
	var player: PlayerMovement = PlayerScene.instantiate()
	var model: PlayerModel = player.get_node("Model")
	assert_eq(player.walk_speed, 2.6)
	assert_eq(player.sprint_speed, 6.0)
	assert_eq(model.run_from_speed, 3.5)
	assert_eq(PlayerModel.choose_pose(player.walk_speed, false, PlayerModel.Pose.IDLE,
			model.run_from_speed, model.run_hysteresis), PlayerModel.Pose.WALK)
	assert_eq(PlayerModel.choose_pose(player.sprint_speed, false, PlayerModel.Pose.WALK,
			model.run_from_speed, model.run_hysteresis), PlayerModel.Pose.RUN)
	var walk_scale: float = player.walk_speed / model.walk_clip_speed
	var sprint_scale: float = player.sprint_speed / model.run_clip_speed
	assert_true(walk_scale >= model.min_speed_scale and walk_scale <= model.max_speed_scale,
			"walk %.2f needs no clamping" % walk_scale)
	assert_true(sprint_scale >= model.min_speed_scale and sprint_scale <= model.max_speed_scale,
			"sprint %.2f needs no clamping" % sprint_scale)
	player.free()


func test_clips_exist_and_loop() -> void:
	var model: PlayerModel = _make_player()
	var animation_player: AnimationPlayer = _animation_player(model)
	for clip: String in ["Idle", "Walk", "Run", "Jump"]:
		assert_true(animation_player.has_animation("Human Armature|" + clip), "clip " + clip)
	for clip: String in ["Idle", "Walk", "Run"]:
		assert_eq(animation_player.get_animation("Human Armature|" + clip).loop_mode,
				Animation.LOOP_LINEAR, clip + " loops")
	assert_eq(animation_player.get_animation("Human Armature|Jump").loop_mode, Animation.LOOP_NONE)


func test_jump_clip_does_not_lift_the_hips() -> void:
	var model: PlayerModel = _make_player()
	var animation: Animation = _animation_player(model).get_animation("Human Armature|Jump")
	var checked: int = 0
	for track: int in animation.get_track_count():
		if animation.track_get_type(track) == Animation.TYPE_POSITION_3D \
				and str(animation.track_get_path(track)).ends_with(":Hips"):
			for key: int in animation.track_get_key_count(track):
				var value: Vector3 = animation.track_get_key_value(track, key)
				assert_true(is_equal_approx(value.y, PlayerModel.JUMP_HIPS_HEIGHT), "hips key %d" % key)
				checked += 1
	assert_true(checked > 0, "found the hips position track")


func test_model_is_175_cm_stands_on_the_ground_and_faces_forward() -> void:
	var model: PlayerModel = _make_player()
	var mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var box: AABB = mesh.global_transform * mesh.get_aabb()
	var body_y: float = _player.global_position.y
	assert_true(absf(box.size.y - 1.75) < 0.03, "height %.3f" % box.size.y)
	assert_true(absf(box.position.y - body_y) < 0.02, "feet %.3f above the body origin" % (box.position.y - body_y))
	# Facing: the toes are in front of the ankle, and the player's forward is -Z.
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	_animation_player(model).play(IDLE)
	_animation_player(model).seek(0.0, true)
	skeleton.force_update_all_bone_transforms()
	var ankle: Vector3 = model.to_local(skeleton.to_global(
			skeleton.get_bone_global_pose(skeleton.find_bone("LeftFoot")).origin))
	var toe: Vector3 = model.to_local(skeleton.to_global(
			skeleton.get_bone_global_pose(skeleton.find_bone("LeftToeBase")).origin))
	assert_true(toe.z < ankle.z - 0.05, "toes point toward -Z (forward)")


func test_stands_in_idle_when_the_player_is_disabled() -> void:
	var model: PlayerModel = _make_player()
	model.apply_motion(7.0, 0.0, true, 0.016)
	assert_eq(model.pose, PlayerModel.Pose.RUN)
	var animation_player: AnimationPlayer = _animation_player(model)
	animation_player.advance(0.2)
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	assert_eq(model.pose, PlayerModel.Pose.IDLE, "idle as soon as the Player is disabled")
	assert_eq(String(animation_player.current_animation), IDLE)
	assert_eq(animation_player.current_animation_position, 0.0)
	assert_false(animation_player.is_processing(), "it really is frozen")
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	model.apply_motion(7.0, 0.0, true, 0.016)
	assert_eq(model.pose, PlayerModel.Pose.RUN, "moves again afterwards")


func test_pausing_the_game_freezes_the_model() -> void:
	var model: PlayerModel = _make_player()
	assert_true(model.can_process(), "runs while playing")
	get_tree_safe().paused = true
	assert_false(model.can_process(), "frozen while paused")
	assert_false(_animation_player(model).can_process(), "animation frozen while paused")
	get_tree_safe().paused = false
	assert_eq(model.pose, PlayerModel.Pose.IDLE, "pausing does not reset the pose")


func test_hides_when_the_camera_is_very_close() -> void:
	var model: PlayerModel = _make_player()
	var camera: Camera3D = model.camera
	camera.global_position = _player.global_position + Vector3(0, 1.2, 0.5)
	model.update_camera_visibility()
	assert_true(model.is_model_hidden())
	var mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	assert_eq(mesh.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
			"still casts a shadow")
	camera.global_position = _player.global_position + Vector3(0, 1.2, 1.1)
	model.update_camera_visibility()
	assert_true(model.is_model_hidden(), "stays hidden between the two distances")
	camera.global_position = _player.global_position + Vector3(0, 1.5, 3.0)
	model.update_camera_visibility()
	assert_false(model.is_model_hidden())
	assert_eq(mesh.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
