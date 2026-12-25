class_name Flashlight
extends SpotLight3D
## The player's flashlight. F (the "flashlight" action) asks InventoryManager
## to toggle it; the manager refuses unless a flashlight is equipped. The light
## only follows the manager's state. The player node is switched off while a
## screen is open, so F does nothing then.


func _ready() -> void:
	visible = InventoryManager.is_flashlight_on()
	InventoryManager.flashlight_changed.connect(_on_flashlight_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("flashlight"):
		InventoryManager.toggle_flashlight()
		get_viewport().set_input_as_handled()


func _on_flashlight_changed(is_on: bool) -> void:
	visible = is_on
