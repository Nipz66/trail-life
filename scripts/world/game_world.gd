extends Node3D
## The running game: holds the current map, moves the player between maps,
## wakes the player after a collapse, connects the world's signals to the HUD,
## and hands the world over to whichever screen is open (job, shop or
## inventory): while one is open the player (and with it the camera,
## interaction and flashlight key) is switched off and the mouse is free. All
## screens go through the same two functions below, so the rule exists once.
## Only one screen is open at a time.
##
## Maps: the map named by PlayerState.map_id is put into MapHost in
## _enter_tree(), so it exists before the Player's _ready() reads its limits.
## change_map() fades out, frees the old map, adds the new one, teleports the
## player to the entry marker and fades back in. A world without a MapHost
## (the greybox test scene) keeps its one map.

signal map_changed(map_id: StringName)

const COLLAPSE_FADE_SECONDS: float = 0.8
const MAP_FADE_SECONDS: float = 0.25
const COLLAPSE_MESSAGE: String = "You collapsed and woke up in the village. Your stats are half restored. You kept all your items."
const COLLAPSE_AT_CHECKPOINT_MESSAGE: String = "You collapsed and woke up at the last checkpoint. Your stats are half restored. You kept all your items."
const CHECKPOINT_MESSAGE: String = "Checkpoint reached. You can save from the pause menu."
const DISCOVERY_MESSAGE: String = "Discovered: %s."
const CAMPSITE_MESSAGE: String = "You reached the campsite."
## The trail gate's entry: walking through it starts a new hike.
const TRAIL_START_ENTRY: StringName = &"start"

## Seconds from the request to the player getting control, for the last map
## change (printed, and read by the tests and the capture tool).
var last_map_change_seconds: float = 0.0

@onready var _player: PlayerMovement = $Player
@onready var _hud: Hud = $Hud
@onready var _pause_menu: PauseMenu = $PauseMenu
@onready var _job_screen: JobScreen = $JobScreen
@onready var _shop_screen: ShopScreen = $ShopScreen
@onready var _inventory_screen: InventoryScreen = $InventoryScreen
@onready var _fade: ScreenFade = $ScreenFade

var _open_screen: ModalScreen = null
## True during a map change or a collapse (the player is switched off).
var _busy: bool = false


func _enter_tree() -> void:
	var host: Node = get_node_or_null("MapHost")
	if host == null or host.get_child_count() > 0:
		return
	var map_id: StringName = PlayerState.map_id
	if not MapCatalog.has_map(map_id):
		push_warning("GameWorld: unknown map '%s'; loading the village." % map_id)
		map_id = MapCatalog.VILLAGE
		PlayerState.reset()
	host.add_child(MapCatalog.instantiate(map_id))


func _ready() -> void:
	_player.interaction.prompt_changed.connect(_hud.set_prompt)
	for screen: ModalScreen in [_job_screen, _shop_screen, _inventory_screen]:
		screen.opened.connect(_on_screen_opened.bind(screen))
		screen.closed.connect(_on_screen_closed.bind(screen))
	SurvivalManager.collapsed.connect(_on_player_collapsed)
	TrailManager.checkpoint_reached.connect(_on_checkpoint_reached)
	TrailManager.discovery_found.connect(_on_discovery_found)
	TrailManager.campsite_reached.connect(_on_campsite_reached)
	_wire_map()


## Leaving the world (Main Menu) ends any shift without pay.
func _exit_tree() -> void:
	for connection: Array in [
			[SurvivalManager.collapsed, _on_player_collapsed],
			[TrailManager.checkpoint_reached, _on_checkpoint_reached],
			[TrailManager.discovery_found, _on_discovery_found],
			[TrailManager.campsite_reached, _on_campsite_reached]]:
		var signal_ref: Signal = connection[0]
		if signal_ref.is_connected(connection[1]):
			signal_ref.disconnect(connection[1])
	JobManager.cancel_shift()


## The map the player is on.
func get_map() -> GameMap:
	return get_tree().get_first_node_in_group("game_map") as GameMap


## True while a map change or a collapse is running.
func is_busy() -> bool:
	return _busy


## Fades out, swaps the map, puts the player at `entry`, fades in. Ignored
## while another change or a collapse runs, or for an unknown map.
func change_map(map_id: StringName, entry: StringName) -> void:
	if _busy or get_node_or_null("MapHost") == null or not MapCatalog.has_map(map_id):
		return
	_busy = true
	var started: int = Time.get_ticks_usec()
	_freeze_player()
	await _fade.fade_out(MAP_FADE_SECONDS)
	if map_id == MapCatalog.TRAIL and entry == TRAIL_START_ENTRY:
		TrailManager.start_hike()
	_swap_map(map_id)
	_teleport_to_entry(entry)
	# Large collision shapes can be used only after the physics server syncs.
	await get_tree().physics_frame
	await _fade.fade_in(MAP_FADE_SECONDS)
	_unfreeze_player()
	_busy = false
	last_map_change_seconds = float(Time.get_ticks_usec() - started) / 1000000.0
	print("Map change to %s/%s: %.2f s" % [map_id, entry, last_map_change_seconds])
	map_changed.emit(map_id)


## Health reached 0: fade out, wake at the last checkpoint (on the trail, if
## one was reached this hike) or at the village spawn (from any map), with
## half stats and all items and money kept, fade in. The player only collapses
## while playing, so no screen is open.
func _on_player_collapsed() -> void:
	if _busy:
		return
	_busy = true
	_freeze_player()
	await _fade.fade_out(COLLAPSE_FADE_SECONDS)
	var message: String = COLLAPSE_MESSAGE
	var map: GameMap = get_map()
	var checkpoint: StringName = TrailManager.last_checkpoint
	if PlayerState.map_id == MapCatalog.TRAIL and not checkpoint.is_empty() \
			and map != null and map.has_entry(checkpoint):
		_teleport_to_entry(checkpoint)
		message = COLLAPSE_AT_CHECKPOINT_MESSAGE
	else:
		if PlayerState.map_id != MapCatalog.VILLAGE and get_node_or_null("MapHost") != null:
			_swap_map(MapCatalog.VILLAGE)
		_teleport_to_entry(GameMap.DEFAULT_ENTRY)
	SurvivalManager.restore_after_collapse()
	await get_tree().physics_frame
	await _fade.fade_in(COLLAPSE_FADE_SECONDS)
	_unfreeze_player()
	_busy = false
	_hud.show_message(message)


func _swap_map(map_id: StringName) -> void:
	var host: Node = get_node("MapHost")
	for old: Node in host.get_children():
		# Removed before it is freed, so the groups never hold two maps.
		host.remove_child(old)
		old.free()
	host.add_child(MapCatalog.instantiate(map_id))
	PlayerState.set_map(map_id)
	_wire_map()


func _teleport_to_entry(entry: StringName) -> void:
	var map: GameMap = get_map()
	var spawn: Node3D = map.get_spawn(entry) if map != null else null
	if spawn == null:
		_player.go_to_spawn_point()
		return
	_player.teleport_to(spawn.global_position, spawn.global_rotation.y)


## Connects the current map's counters, taps and exits (once each).
func _wire_map() -> void:
	for counter: Node in get_tree().get_nodes_in_group("shop_counters"):
		_connect_once((counter as Interactable).interacted, _on_shop_counter_used)
	for source: Node in get_tree().get_nodes_in_group("water_sources"):
		_connect_once((source as WaterSource).used, _hud.show_message)
	for exit: Node in get_tree().get_nodes_in_group("map_exits"):
		_connect_once((exit as MapExit).travel_requested, change_map)
		_connect_once((exit as MapExit).used, _hud.show_message)


func _connect_once(signal_ref: Signal, callable: Callable) -> void:
	if not signal_ref.is_connected(callable):
		signal_ref.connect(callable)


func _freeze_player() -> void:
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_hud.set_prompt_hidden(true)


func _unfreeze_player() -> void:
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	_hud.set_prompt_hidden(false)


func _on_checkpoint_reached(_checkpoint_id: StringName, _first_time: bool) -> void:
	_hud.show_message(CHECKPOINT_MESSAGE)


func _on_discovery_found(_discovery_id: StringName, display_name: String) -> void:
	_hud.show_message(DISCOVERY_MESSAGE % display_name)


func _on_campsite_reached(_first_time: bool) -> void:
	_hud.show_message(CAMPSITE_MESSAGE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory") and _open_screen == null \
			and not _busy and not get_tree().paused:
		_inventory_screen.open_screen()
		get_viewport().set_input_as_handled()


func _on_shop_counter_used(_by: Node3D) -> void:
	if _open_screen == null:
		_shop_screen.open_screen()


func _on_screen_opened(screen: ModalScreen) -> void:
	_open_screen = screen
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_hud.set_prompt_hidden(true)
	_pause_menu.capture_mouse_on_resume = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_screen_closed(screen: ModalScreen) -> void:
	if _open_screen == screen:
		_open_screen = null
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	_hud.set_prompt_hidden(false)
	_pause_menu.capture_mouse_on_resume = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
