extends Node3D
## Connects the player's interaction prompt to the HUD, and hands the world
## over to whichever screen is open (job, shop or inventory): while one is
## open the player (and with it the camera, interaction and flashlight key) is
## switched off and the mouse is free. All screens go through the same two
## functions below, so the rule exists once. Only one screen is open at a time.

const COLLAPSE_FADE_SECONDS: float = 0.8
const COLLAPSE_MESSAGE: String = "You collapsed and woke up in the village. Your stats are half restored. You kept all your items."

@onready var _player: PlayerMovement = $Player
@onready var _hud: Hud = $Hud
@onready var _pause_menu: PauseMenu = $PauseMenu
@onready var _job_screen: JobScreen = $JobScreen
@onready var _shop_screen: ShopScreen = $ShopScreen
@onready var _inventory_screen: InventoryScreen = $InventoryScreen
@onready var _fade: ScreenFade = $ScreenFade

var _open_screen: ModalScreen = null
var _collapsing: bool = false


func _ready() -> void:
	_player.interaction.prompt_changed.connect(_hud.set_prompt)
	for screen: ModalScreen in [_job_screen, _shop_screen, _inventory_screen]:
		screen.opened.connect(_on_screen_opened.bind(screen))
		screen.closed.connect(_on_screen_closed.bind(screen))
	for counter: Node in get_tree().get_nodes_in_group("shop_counters"):
		(counter as Interactable).interacted.connect(_on_shop_counter_used)
	for source: Node in get_tree().get_nodes_in_group("water_sources"):
		(source as WaterSource).used.connect(_hud.show_message)
	SurvivalManager.collapsed.connect(_on_player_collapsed)


## Leaving the world (Main Menu) ends any shift without pay.
func _exit_tree() -> void:
	if SurvivalManager.collapsed.is_connected(_on_player_collapsed):
		SurvivalManager.collapsed.disconnect(_on_player_collapsed)
	JobManager.cancel_shift()


## Health reached 0: fade out, wake at the village spawn with half stats (all
## items and money kept), fade in. The player only collapses while playing, so
## no screen is open.
func _on_player_collapsed() -> void:
	if _collapsing:
		return
	_collapsing = true
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	await _fade.fade_out(COLLAPSE_FADE_SECONDS)
	_player.go_to_spawn_point()
	SurvivalManager.restore_after_collapse()
	await _fade.fade_in(COLLAPSE_FADE_SECONDS)
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	_collapsing = false
	_hud.show_message(COLLAPSE_MESSAGE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory") and _open_screen == null \
			and not get_tree().paused:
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
