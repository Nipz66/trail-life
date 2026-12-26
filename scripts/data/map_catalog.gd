class_name MapCatalog
extends RefCounted
## Every playable map of v0.1 by id. Saves hold the id; this turns it back into
## a scene. Explicit paths (not a folder scan) so it also works in an export.

const VILLAGE: StringName = &"village"
const TRAIL: StringName = &"trail"
const SCENE_PATHS: Dictionary = {
	"village": "res://scenes/world/village.tscn",
	"trail": "res://scenes/world/trail.tscn",
}


static func has_map(map_id: StringName) -> bool:
	return SCENE_PATHS.has(String(map_id))


## A new instance of the map, or null for an unknown id.
static func instantiate(map_id: StringName) -> GameMap:
	if not has_map(map_id):
		push_error("MapCatalog: unknown map '%s'." % map_id)
		return null
	var scene: PackedScene = load(SCENE_PATHS[String(map_id)]) as PackedScene
	return scene.instantiate() as GameMap if scene != null else null
