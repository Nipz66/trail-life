extends Node
## Developer tool: renders the gate board close up to user://board_check.png.
func _ready() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 640)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.7, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	viewport.add_child(env)
	var board := SignBoard.new()
	board.sinhala_text = "කඳු පාර"
	board.english_text = "TRAIL"
	board.board_size = Vector2(2.4, 0.95)
	viewport.add_child(board)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(0, 0.475, 2.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png("user://board_check.png")
	get_tree().quit()
