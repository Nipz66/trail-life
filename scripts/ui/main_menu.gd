extends Control
## Main menu. New Game loads the world, Exit quits.
## Continue stays disabled until SaveManager exists (step 3).

const GAME_WORLD_SCENE: String = "res://scenes/main/game_world.tscn"

@onready var _new_game_button: Button = %NewGameButton
@onready var _continue_button: Button = %ContinueButton
@onready var _exit_button: Button = %ExitButton


func _ready() -> void:
	_continue_button.disabled = true
	_new_game_button.pressed.connect(_on_new_game_pressed)
	_exit_button.pressed.connect(_on_exit_pressed)
	_new_game_button.grab_focus()


func _on_new_game_pressed() -> void:
	EconomyManager.reset()
	var error: Error = get_tree().change_scene_to_file(GAME_WORLD_SCENE)
	if error != OK:
		push_error("Could not load the game world (%s)." % error_string(error))


func _on_exit_pressed() -> void:
	get_tree().quit()
