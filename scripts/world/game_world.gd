extends Node3D
## Connects the player's interaction prompt to the HUD, and hands the world
## over to the job screen: while it is open the player (and with it the camera
## and interaction) is switched off and the mouse is free. Nothing else.

@onready var _player: PlayerMovement = $Player
@onready var _hud: Hud = $Hud
@onready var _pause_menu: PauseMenu = $PauseMenu
@onready var _job_screen: JobScreen = $JobScreen


func _ready() -> void:
	_player.interaction.prompt_changed.connect(_hud.set_prompt)
	JobManager.shift_started.connect(_on_shift_started)
	_job_screen.closed.connect(_on_job_screen_closed)


## Leaving the world (Main Menu) ends any shift without pay.
func _exit_tree() -> void:
	JobManager.cancel_shift()


func _on_shift_started(_shift_id: int) -> void:
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_hud.set_prompt_hidden(true)
	_pause_menu.capture_mouse_on_resume = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_job_screen_closed() -> void:
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	_hud.set_prompt_hidden(false)
	_pause_menu.capture_mouse_on_resume = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
