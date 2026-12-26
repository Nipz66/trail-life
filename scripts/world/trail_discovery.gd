class_name TrailDiscovery
extends Area3D
## A hidden place off the trail. When the player comes within reach of it,
## TrailManager records it once (the world shows "Discovered: <name>.").
## It sees only the player (physics layer 2) and is not solid.

const PLAYER_LAYER_MASK: int = 2

@export var discovery_id: StringName = &""
@export var display_name: String = ""


func _ready() -> void:
	collision_layer = 0
	collision_mask = PLAYER_LAYER_MASK
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body is PlayerMovement:
		TrailManager.find_discovery(discovery_id, display_name)
