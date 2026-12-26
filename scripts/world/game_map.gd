class_name GameMap
extends Node3D
## Root of a playable map. The map owns its size and its spawn point (a child
## Marker3D in the group "spawn_point"); the player reads both from here, so a
## later map (the step 8 trail) brings its own. Put the root in the group
## "game_map".

## How hard survival is on this map: the village drains hunger and hydration
## more slowly than the trail (see SurvivalSettings).
enum SurvivalZone { TOWN, TRAIL }

@export var survival_zone: SurvivalZone = SurvivalZone.TOWN
## Half the width of the playable square. Beyond it the player respawns.
@export var half_extent: float = 52.0
## Below this height the player respawns.
@export var fall_limit: float = -20.0
