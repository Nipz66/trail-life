extends Node3D
## Connects the player's interaction prompt to the HUD. Nothing else.

@onready var _player: PlayerMovement = $Player
@onready var _hud: Hud = $Hud


func _ready() -> void:
	_player.interaction.prompt_changed.connect(_hud.set_prompt)
