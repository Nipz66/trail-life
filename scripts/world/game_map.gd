class_name GameMap
extends Node3D
## Root of a playable map. The map owns its size and its spawn point (a child
## Marker3D in the group "spawn_point"); the player reads both from here, so
## each map brings its own. Put the root in the group "game_map".
## Entry points for map changes are Marker3D children of a node named
## "Entries", found by name (get_spawn).

## How hard survival is on this map: the village drains hunger and hydration
## more slowly than the trail (see SurvivalSettings).
enum SurvivalZone { TOWN, TRAIL }

@export var survival_zone: SurvivalZone = SurvivalZone.TOWN
## Half the width of the playable square. Beyond it the player respawns.
@export var half_extent: float = 52.0
## Below this height the player respawns.
@export var fall_limit: float = -20.0

const DEFAULT_ENTRY: StringName = &"default"


## True when the map has an entry marker with this name (or it is "default").
func has_entry(entry: StringName) -> bool:
	return entry == DEFAULT_ENTRY or _find_entry(entry) != null


## Where the player arrives through `entry`: the Marker3D of that name under
## "Entries", or the spawn point for "default" and for an unknown name (with a
## warning). Null only when the map has no spawn point at all.
func get_spawn(entry: StringName = DEFAULT_ENTRY) -> Node3D:
	if entry != DEFAULT_ENTRY and not entry.is_empty():
		var marker: Node3D = _find_entry(entry)
		if marker != null:
			return marker
		push_warning("GameMap %s: no entry '%s'; using the spawn point." % [name, entry])
	for node: Node in get_tree().get_nodes_in_group("spawn_point"):
		if is_ancestor_of(node):
			return node as Node3D
	return null


func _find_entry(entry: StringName) -> Node3D:
	var entries: Node = find_child("Entries", true, false)
	if entries == null or entry.is_empty():
		return null
	return entries.get_node_or_null(NodePath(String(entry))) as Node3D
