extends Node
## Developer tool (step 7), not part of the game. Runs the worlds in a real
## window with VSync off, measures FPS at fixed viewpoints and during a sprint
## along the road, and saves a screenshot of each viewpoint to
## user://step7_screenshots/. First the greybox test scene (baseline), then
## the village, then (step 8B2) six views on the trail and a sprint along its
## path, saved to user://step8b2_screenshots/. Run (not headless):
##   <godot> --path . res://tools/capture_views.tscn
## Only the trail:   <godot> --path . res://tools/capture_views.tscn -- --trail
## It resets PlayerState and never saves the game. During the still views the
## player body is frozen; the sprint presses forward + sprint itself, so do not
## type while it runs.

const SHOT_DIR: String = "user://step7_screenshots"
const TRAIL_SHOT_DIR: String = "user://step8b2_screenshots"
const TRAIL: TrailData = preload("res://resources/trails/easy_trail.tres")
const GREYBOX_WORLD: String = "res://scenes/main/greybox_test.tscn"
const VILLAGE_WORLD: String = "res://scenes/main/game_world.tscn"
const WARMUP_SECONDS: float = 2.0
const MEASURE_SECONDS: float = 6.0
const SPRINT_SECONDS: float = 7.0

var _world: Node = null
var _frame_times: PackedFloat32Array = PackedFloat32Array()
var _recording: bool = false
var _report: PackedStringArray = []
var _shot_dir: String = SHOT_DIR


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	DirAccess.make_dir_recursive_absolute(TRAIL_SHOT_DIR)
	await get_tree().process_frame
	_line("Adapter: %s (%s)" % [RenderingServer.get_video_adapter_name(),
			RenderingServer.get_video_adapter_vendor()])
	_line("Window: %s, VSync: %s, driver: %s" % [DisplayServer.window_get_size(),
			DisplayServer.window_get_vsync_mode(), RenderingServer.get_current_rendering_driver_name()])

	var trail_only: bool = OS.get_cmdline_user_args().has("--trail")
	if not trail_only:
		await _open_world(GREYBOX_WORLD)
		await _view("greybox_spawn", Vector3.INF, 0.0)
		_close_world()

		await _open_world(VILLAGE_WORLD)
		await _view("spawn", Vector3(0, 0.05, 32), 0.0)
		await _view("cafe", Vector3(1.5, 0.05, 22), 0.753)
		await _view("kade", Vector3(-1.5, 0.05, 21), -0.918)
		await _view("trail_entrance", _ground(0, -47), 0.0)
		await _view("overlook_south", _ground(0, -50), PI)
		await _view("terraces_east", _ground(45, 20), PI / 2.0)
		await _sprint()
		_close_world()
		_save_report(SHOT_DIR)

	_report.clear()
	_shot_dir = TRAIL_SHOT_DIR
	await _trail_views()
	_save_report(TRAIL_SHOT_DIR)
	get_tree().quit()


func _save_report(directory: String) -> void:
	var file: FileAccess = FileAccess.open(directory + "/results.txt", FileAccess.WRITE)
	file.store_string("\n".join(_report) + "\n")
	file.close()
	_line("Screenshots and results: %s" % ProjectSettings.globalize_path(directory))


## The six trail views (step 8B2) and a sprint along the path, steering along
## it like a player would.
func _trail_views() -> void:
	await _open_world(VILLAGE_WORLD, MapCatalog.TRAIL)
	var shape: TrailShape = TrailShape.for_trail(TRAIL)
	var path: TrailPath = shape.path
	_line("Trail: %s" % TRAIL.display_name)
	await _trail_view("trail_start", path, 4.0)
	await _trail_view("trail_forest", path, 128.0)
	# The waterfall: from the path just before the footbridge, facing the pool.
	var pool: Vector2 = shape.pool_centre()
	var stand: Vector2 = path.position_at(452.0)
	await _view("trail_waterfall", shape.ground(stand) + Vector3.UP * 0.05, _yaw_toward(stand, pool))
	await _trail_view("trail_tea", path, 612.0)
	# The viewpoint: on the platform, facing the view.
	var platform: Vector2 = shape.viewpoint_centre()
	var facing: Vector2 = shape.vista_direction()
	await _view("trail_viewpoint", shape.ground(platform) + Vector3.UP * 0.05, atan2(-facing.x, -facing.y))
	await _trail_view("trail_campsite", path, path.length - 14.0)
	await _trail_sprint(path, 700.0, 7.0)
	_close_world()


func _trail_view(view_name: String, path: TrailPath, s: float) -> void:
	var shape: TrailShape = TrailShape.for_trail(TRAIL)
	await _view(view_name, shape.ground(path.position_at(s)) + Vector3.UP * 0.05, path.yaw_at(s))


static func _yaw_toward(from: Vector2, to: Vector2) -> float:
	var d: Vector2 = to - from
	return atan2(-d.x, -d.y)


## Sprints along the path from `from_s`, turning the camera toward a point a
## few metres ahead every frame.
func _trail_sprint(path: TrailPath, from_s: float, seconds: float) -> void:
	var shape: TrailShape = TrailShape.for_trail(TRAIL)
	var player: PlayerMovement = _player()
	player.teleport_to(shape.ground(path.position_at(from_s)) + Vector3.UP * 0.05, path.yaw_at(from_s))
	player.set_physics_process(true)
	await _wait(1.0)
	var steer: Callable = func() -> void:
		var p: Vector3 = player.global_position
		var nearest := PackedFloat32Array([from_s])
		path.distance_to(p.x, p.z, 10.0, nearest)
		var ahead: Vector2 = path.position_at(nearest[0] + 5.0)
		player.camera_rig.snap_to(_yaw_toward(Vector2(p.x, p.z), ahead))
	get_tree().process_frame.connect(steer)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _measure("trail_sprint", seconds)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	get_tree().process_frame.disconnect(steer)
	var nearest_end := PackedFloat32Array([0.0])
	var end: Vector3 = player.global_position
	path.distance_to(end.x, end.z, 10.0, nearest_end)
	_line("  sprint went from %.0f m to %.0f m along the path" % [from_s, nearest_end[0]])


func _process(delta: float) -> void:
	# The pause menu opens when the window loses focus; keep the run going.
	if get_tree().paused:
		get_tree().paused = false
		if _world != null and _world.has_node("PauseMenu"):
			(_world.get_node("PauseMenu") as CanvasLayer).hide()
	if _recording:
		_frame_times.append(delta)


func _open_world(path: String, map_id: StringName = MapCatalog.VILLAGE) -> void:
	PlayerState.reset()
	PlayerState.set_map(map_id)
	_world = (load(path) as PackedScene).instantiate()
	add_child(_world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	# The window takes focus on a laptop in use; stray mouse moves and wheel
	# turns must not turn or zoom the camera (every view uses the default
	# distance and pitch).
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var player: Node = _world.get_node_or_null("Player")
	if player != null:
		(player as PlayerMovement).camera_rig.set_process_unhandled_input(false)


func _close_world() -> void:
	remove_child(_world)
	_world.free()
	_world = null


func _player() -> PlayerMovement:
	return _world.get_node("Player") as PlayerMovement


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, TerrainShape.mesh_height(x, z) + 0.05, z)


## Puts the player at a pose (INF: stay at the spawn), waits, measures, and
## takes a screenshot.
func _view(view_name: String, feet: Vector3, yaw: float) -> void:
	var player: PlayerMovement = _player()
	if feet.is_finite():
		player.global_position = feet
		player.rotation = Vector3(0, yaw, 0)
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.camera_rig.snap_to(yaw)
	# Still views: the body stays put even if a key is pressed meanwhile.
	player.set_physics_process(false)
	await _wait(WARMUP_SECONDS)
	await _measure(view_name, MEASURE_SECONDS)
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png("%s/%s.png" % [_shot_dir, view_name])


func _sprint() -> void:
	var player: PlayerMovement = _player()
	player.global_position = Vector3(0, 0.05, 40)
	player.rotation = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(0.0)
	player.set_physics_process(true)
	await _wait(1.0)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _measure("sprint_road", SPRINT_SECONDS)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_line("  sprint ended at %s" % player.global_position)


func _wait(seconds: float) -> void:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame


func _measure(label: String, seconds: float) -> void:
	_frame_times.clear()
	_recording = true
	await _wait(seconds)
	_recording = false
	var total: float = 0.0
	var worst: float = 0.0
	var sorted: Array = Array(_frame_times)
	for t: float in _frame_times:
		total += t
		worst = maxf(worst, t)
	sorted.sort()
	var p99: float = sorted[int(floor(sorted.size() * 0.99)) - 1] if sorted.size() > 1 else worst
	# Lowest one-second average.
	var lowest_second: float = INF
	var window: float = 0.0
	var frames: int = 0
	for t: float in _frame_times:
		window += t
		frames += 1
		if window >= 1.0:
			lowest_second = minf(lowest_second, float(frames) / window)
			window = 0.0
			frames = 0
	_line("%-16s avg %6.1f fps | lowest 1 s %6.1f | 1%% low %6.1f | worst frame %5.1f ms | %d prims, %d draws, %d objects" % [
		label, float(_frame_times.size()) / total, lowest_second, 1.0 / p99, worst * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])


func _line(text: String) -> void:
	print(text)
	_report.append(text)
