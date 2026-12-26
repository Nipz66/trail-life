extends Node
## Developer tool (step 8B1), not part of the game. Runs the game world in a
## real window: enters the trail through the village gate (timing it from the
## press that goes to the player getting control, with a cold trail build),
## then walks a few metres through each checkpoint and onto the campsite pad,
## saving a screenshot at the start, at each checkpoint and at the campsite to
## user://step8b1_screenshots/ with the average FPS of each view. Then it
## returns to the village from the campsite sign and, after entering again,
## from the start sign, timing both. Run (not headless):
##   <godot> --path . res://tools/trail_capture.tscn
## It resets PlayerState, TrailManager and the inventory and never saves. It
## presses forward itself, so do not type while it runs.

const SHOT_DIR: String = "user://step8b1_screenshots"
const WORLD_SCENE: String = "res://scenes/main/game_world.tscn"
const TRAIL: TrailData = preload("res://resources/trails/easy_trail.tres")
const MEASURE_SECONDS: float = 3.0

var _world: Node = null
var _frame_times: PackedFloat32Array = PackedFloat32Array()
var _recording: bool = false
var _report: PackedStringArray = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	await get_tree().process_frame
	_line("Adapter: %s, window %s" % [RenderingServer.get_video_adapter_name(),
			DisplayServer.window_get_size()])
	PlayerState.reset()
	TrailManager.reset()
	InventoryManager.reset()
	SurvivalManager.reset()
	TrailShape.clear_cache()
	_world = (load(WORLD_SCENE) as PackedScene).instantiate()
	add_child(_world)
	await _wait(1.5)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_player().camera_rig.set_process_unhandled_input(false)

	# Enter through the gate: no water, so the first press warns.
	var gate: MapExit = _first_exit()
	_line("Gate prompt: %s" % gate.get_prompt())
	var went: bool = gate.press(Time.get_ticks_msec())
	_line("First press goes: %s (warning expected)" % went)
	var seconds: float = await _travel(func() -> void: gate.press(Time.get_ticks_msec()))
	_line("Enter the trail (cold build): %.2f s" % seconds)

	await _shot("start")
	var path: TrailPath = TrailShape.for_trail(TRAIL).path
	for spot: TrailSpot in TRAIL.get_spots(TrailSpot.Kind.CHECKPOINT):
		await _walk_through(path, spot.distance - 4.5, 2.3)
		_line("  %s reached: %s, last checkpoint %s" % [spot.id,
				TrailManager.has_reached(spot.id), TrailManager.last_checkpoint])
		await _shot(String(spot.id))
	await _walk_through(path, path.length - 9.0, 3.5)
	_line("  campsite reached: %s" % TrailManager.finished)
	await _shot("campsite")

	var campsite_exit: MapExit = _world.call("get_map").get_node("Features/ReturnSignCampsite")
	seconds = await _travel(func() -> void: campsite_exit.press(Time.get_ticks_msec()))
	_line("Return from the campsite sign: %.2f s, now on %s at %s" % [seconds,
			PlayerState.map_id, _player().global_position])
	await _shot("village_return")
	var gate_again: MapExit = _first_exit()
	gate_again.press(Time.get_ticks_msec())
	seconds = await _travel(func() -> void: gate_again.press(Time.get_ticks_msec()))
	_line("Enter the trail again (warm): %.2f s" % seconds)
	var start_exit: MapExit = _world.call("get_map").get_node("Features/ReturnSignStart")
	seconds = await _travel(func() -> void: start_exit.press(Time.get_ticks_msec()))
	_line("Return from the start sign: %.2f s, now on %s" % [seconds, PlayerState.map_id])

	# map_changed is still being sent; free the world on a later frame.
	await get_tree().process_frame
	remove_child(_world)
	_world.free()
	var file: FileAccess = FileAccess.open(SHOT_DIR + "/results.txt", FileAccess.WRITE)
	file.store_string("\n".join(_report) + "\n")
	file.close()
	_line("Screenshots and results: %s" % ProjectSettings.globalize_path(SHOT_DIR))
	get_tree().quit()


func _process(delta: float) -> void:
	# The pause menu opens when the window loses focus; keep the run going.
	if get_tree().paused:
		get_tree().paused = false
		if _world != null and _world.has_node("PauseMenu"):
			(_world.get_node("PauseMenu") as CanvasLayer).hide()
	if _recording:
		_frame_times.append(delta)


func _player() -> PlayerMovement:
	return _world.get_node("Player") as PlayerMovement


func _first_exit() -> MapExit:
	return get_tree().get_first_node_in_group("map_exits") as MapExit


## Runs `press`, waits for the map change and returns its length in seconds
## (from the press to the player getting control).
func _travel(press: Callable) -> float:
	var started: int = Time.get_ticks_usec()
	press.call()
	await _world.map_changed
	var seconds: float = float(Time.get_ticks_usec() - started) / 1000000.0
	_player().camera_rig.set_process_unhandled_input(false)
	return seconds


## Puts the player on the path at `from_s` facing along it, then walks
## forward for `seconds` (through a checkpoint banner or onto the pad).
func _walk_through(path: TrailPath, from_s: float, seconds: float) -> void:
	var shape: TrailShape = TrailShape.for_trail(TRAIL)
	_player().teleport_to(shape.ground(path.position_at(from_s)) + Vector3.UP * 0.05,
			path.yaw_at(from_s))
	await _wait(0.3)
	Input.action_press("move_forward")
	await _wait(seconds)
	Input.action_release("move_forward")
	await _wait(0.4)


## Saves a screenshot first (while the HUD message is still up), then
## measures the FPS of the view.
func _shot(view_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [SHOT_DIR, view_name])
	_frame_times.clear()
	_recording = true
	await _wait(MEASURE_SECONDS)
	_recording = false
	var total: float = 0.0
	for t: float in _frame_times:
		total += t
	_line("%-16s avg %6.1f fps | %d prims, %d draws" % [view_name,
			float(_frame_times.size()) / maxf(total, 0.001),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


func _wait(seconds: float) -> void:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame


func _line(text: String) -> void:
	print(text)
	_report.append(text)
