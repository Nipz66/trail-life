extends Node3D
## Connects the player's interaction prompt to the HUD, and hands the world
## over to whichever screen is open (job, shop or inventory): while one is
## open the player (and with it the camera, interaction and flashlight key) is
## switched off and the mouse is free. All screens go through the same two
## functions below, so the rule exists once. Only one screen is open at a time.

@onready var _player: PlayerMovement = $Player
@onready var _hud: Hud = $Hud
@onready var _pause_menu: PauseMenu = $PauseMenu
@onready var _job_screen: JobScreen = $JobScreen
@onready var _shop_screen: ShopScreen = $ShopScreen
@onready var _inventory_screen: InventoryScreen = $InventoryScreen

var _open_screen: ModalScreen = null


func _ready() -> void:
	_player.interaction.prompt_changed.connect(_hud.set_prompt)
	for screen: ModalScreen in [_job_screen, _shop_screen, _inventory_screen]:
		screen.opened.connect(_on_screen_opened.bind(screen))
		screen.closed.connect(_on_screen_closed.bind(screen))
	for counter: Node in get_tree().get_nodes_in_group("shop_counters"):
		(counter as Interactable).interacted.connect(_on_shop_counter_used)


## Leaving the world (Main Menu) ends any shift without pay.
func _exit_tree() -> void:
	JobManager.cancel_shift()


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
