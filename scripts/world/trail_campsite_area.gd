class_name TrailCampsiteArea
extends Area3D
## The campsite pad at the end of the trail. Walking onto it tells
## TrailManager the player has arrived (Step 9 builds camping on it). It sees
## only the player (physics layer 2) and is not solid.

const PLAYER_LAYER_MASK: int = 2


func _ready() -> void:
	collision_layer = 0
	collision_mask = PLAYER_LAYER_MASK
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body is PlayerMovement:
		TrailManager.arrive_at_campsite()
