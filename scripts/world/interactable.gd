class_name Interactable
extends StaticBody3D
## Base for anything the player can use with E. Put the node origin at the
## middle of the object: the line-of-sight check aims there. It should sit on
## physics layers 1 (world) and 3 (interactable). Subclasses override
## interact() and, if the text changes, get_prompt().

signal interacted(by: Node3D)

@export var prompt_text: String = "Interact"
@export var enabled: bool = true


func get_prompt() -> String:
	return prompt_text


func interact(by: Node3D) -> void:
	interacted.emit(by)
