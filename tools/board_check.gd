extends Node
## Developer tool: renders sign boards close up, one image each, so Sinhala
## glyphs can be checked for clipping: the village gate board (step 7) to
## user://board_check.png and the trail's signs (step 8B1) to
## user://board_check_<name>.png, and a
## checkpoint banner (step 8B2) to user://board_check_checkpoint.png.

const BOARDS: Array[Dictionary] = [
	{"file": "board_check", "sinhala": "කඳු පාර", "english": "TRAIL", "size": Vector2(2.4, 0.95)},
	{"file": "board_check_campsite", "sinhala": "කඳවුරු බිම", "english": "Campsite 1,200 m",
		"size": Vector2(2.8, 1.0)},
	{"file": "board_check_village", "sinhala": "ගම", "english": "Village 1,200 m",
		"size": Vector2(2.8, 1.0)},
	{"file": "board_check_water", "sinhala": "වතුර", "english": "Water", "size": Vector2(1.8, 0.9)},
	{"file": "board_check_return", "sinhala": "ගමට ආපසු", "english": "Return to village",
		"size": Vector2(2.8, 1.0)},
	{"file": "board_check_checkpoint", "sinhala": "නැවතුම 1", "english": "CHECKPOINT 1",
		"size": Vector2(4.6, 0.95)},
]


func _ready() -> void:
	for spec: Dictionary in BOARDS:
		await _render(spec)
	get_tree().quit()


func _render(spec: Dictionary) -> void:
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
	board.sinhala_text = spec["sinhala"]
	board.english_text = spec["english"]
	board.board_size = spec["size"]
	viewport.add_child(board)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	var size: Vector2 = spec["size"]
	camera.position = Vector3(0, size.y * 0.5, size.x * 0.83)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png("user://%s.png" % spec["file"])
	viewport.queue_free()
	await get_tree().process_frame
