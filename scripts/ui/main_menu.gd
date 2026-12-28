extends Control
## Main menu. Shows state and forwards clicks; all save rules live in
## SaveManager.
## - Continue is enabled only when a valid save (or backup) exists.
## - If save files exist but none can be read, a short text says so.
## - New Game asks first when any save file exists, and never deletes it.

const GAME_WORLD_SCENE: String = "res://scenes/main/game_world.tscn"
const UNREADABLE_TEXT: String = "Your saved game could not be read."

@onready var _new_game_button: Button = %NewGameButton
@onready var _continue_button: Button = %ContinueButton
@onready var _exit_button: Button = %ExitButton
@onready var _unreadable_label: Label = %UnreadableLabel
@onready var _new_game_dialog: ConfirmationDialog = %NewGameDialog
@onready var _backup_dialog: AcceptDialog = %BackupDialog
@onready var _error_dialog: AcceptDialog = %ErrorDialog


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_unreadable_label.text = UNREADABLE_TEXT
	_refresh_continue()
	_new_game_button.pressed.connect(_on_new_game_pressed)
	_continue_button.pressed.connect(_on_continue_pressed)
	_exit_button.pressed.connect(_on_exit_pressed)
	_new_game_dialog.confirmed.connect(_start_new_game)
	_backup_dialog.confirmed.connect(_enter_world)
	_backup_dialog.canceled.connect(_enter_world)
	if _continue_button.disabled:
		_new_game_button.grab_focus()
	else:
		_continue_button.grab_focus()


func _refresh_continue() -> void:
	var valid: bool = SaveManager.has_valid_save()
	_continue_button.disabled = not valid
	_unreadable_label.visible = SaveManager.has_any_save_file() and not valid


func _on_new_game_pressed() -> void:
	if SaveManager.has_any_save_file():
		_new_game_dialog.popup_centered()
	else:
		_start_new_game()


func _start_new_game() -> void:
	SaveManager.reset_all()
	_enter_world()


func _on_continue_pressed() -> void:
	var result: Dictionary = SaveManager.load_game()
	if not result["ok"]:
		_error_dialog.dialog_text = result["message"]
		_error_dialog.popup_centered()
		_refresh_continue()
		return
	if result["used_backup"]:
		_backup_dialog.dialog_text = result["message"]
		_backup_dialog.popup_centered()
		return
	_enter_world()


func _enter_world() -> void:
	var error: Error = get_tree().change_scene_to_file(GAME_WORLD_SCENE)
	if error != OK:
		push_error("Could not load the game world (%s)." % error_string(error))


func _on_exit_pressed() -> void:
	get_tree().quit()
