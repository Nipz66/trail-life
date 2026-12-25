extends CanvasLayer
## Pause menu toggled with the "pause" action (Esc).
## Runs while the tree is paused so it can resume the game.

const MAIN_MENU_SCENE: String = "res://scenes/main/main_menu.tscn"

@onready var _resume_button: Button = %ResumeButton
@onready var _save_button: Button = %SaveButton
@onready var _main_menu_button: Button = %MainMenuButton
@onready var _status_label: Label = %StatusLabel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	_resume_button.pressed.connect(_on_resume_pressed)
	_save_button.pressed.connect(_on_save_pressed)
	_main_menu_button.pressed.connect(_on_main_menu_pressed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()


## Losing window focus opens the menu so the game never runs unseen. The pause
## menu only exists in the game world, so this never fires in the main menu.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_inside_tree() \
			and not get_tree().paused:
		_set_paused(true)


func _set_paused(paused: bool) -> void:
	get_tree().paused = paused
	visible = paused
	# Menus need the mouse; play captures it.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	if paused:
		_status_label.text = ""
		_resume_button.grab_focus()


func _on_resume_pressed() -> void:
	_set_paused(false)


func _on_save_pressed() -> void:
	var result: Dictionary = SaveManager.save_game()
	_status_label.text = result["message"]


func _on_main_menu_pressed() -> void:
	# Unpause first, otherwise the next scene starts frozen.
	get_tree().paused = false
	var error: Error = get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	if error != OK:
		push_error("Could not load the main menu (%s)." % error_string(error))
