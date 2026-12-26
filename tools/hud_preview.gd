extends Node
## Developer tool (step 8A), not part of the game. Opens the village in a real
## window and saves screenshots of the HUD to user://step8_screenshots/: full
## stats, low stats (the bars pulse) at the water tap with its prompt, and the
## message line after using the tap. Run in a window:
##   <godot> --path . res://tools/hud_preview.tscn

const SHOT_DIR: String = "user://step8_screenshots"

var _world: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	await get_tree().process_frame
	PlayerState.reset()
	SurvivalManager.reset()
	_world = (load("res://scenes/main/game_world.tscn") as PackedScene).instantiate()
	add_child(_world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var player: PlayerMovement = _world.get_node("Player")
	player.camera_rig.set_process_unhandled_input(false)
	player.set_physics_process(false)

	player.global_position = Vector3(-3.9, 0.05, 27.4)
	player.rotation = Vector3(0, PI, 0)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(PI)
	await _shot("hud_1_full", 1.0)

	SurvivalManager.set_stat(&"health", 82.0)
	SurvivalManager.set_stat(&"energy", 12.0)
	SurvivalManager.set_stat(&"hunger", 58.0)
	SurvivalManager.set_stat(&"hydration", 18.0)
	await _shot("hud_2_low", 1.0)
	await _shot("hud_2_low_b", 0.35)

	var tap: WaterSource = get_tree().get_first_node_in_group("water_sources")
	tap.interact(player)
	await _shot("hud_3_message", 0.5)
	print("PROMPT after use: ", tap.get_prompt())
	get_tree().quit()


func _shot(file_name: String, wait_seconds: float) -> void:
	var end: int = Time.get_ticks_msec() + int(wait_seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, file_name])
