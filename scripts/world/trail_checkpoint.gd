class_name TrailCheckpoint
extends Area3D
## A checkpoint across the trail. When the player's body walks into it,
## TrailManager records it (once; the world shows the HUD message). It sees
## only the player (physics layer 2) and is not solid.

const PLAYER_LAYER_MASK: int = 2

@export var checkpoint_id: StringName = &""


func _ready() -> void:
	collision_layer = 0
	collision_mask = PLAYER_LAYER_MASK
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body is PlayerMovement:
		TrailManager.reach_checkpoint(checkpoint_id)
