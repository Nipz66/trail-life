class_name TrailZone
extends Resource
## One part of a trail with its own scenery (step 8B2): shady forest, stream,
## open tea, windy ridge, quiet campsite woods. A zone starts at a distance
## along the path and lasts until the next zone starts. It also says how far
## from the path centre the natural barriers stand, so a hiker cannot cut
## across to a later part of the path (see TrailCorridor).

enum Kind { FOREST, STREAM, TEA, RIDGE, CAMP }

@export var kind: Kind = Kind.FOREST
## Metres along the path where this zone begins.
@export var from_distance: float = 0.0
## Metres from the path centre to the middle of the barrier line on both sides.
## Wide zones (the open tea) leave whole hillsides walkable.
@export var barrier_distance: float = 6.0
