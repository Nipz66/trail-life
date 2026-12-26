class_name TrailSpot
extends Resource
## One place along a trail: a checkpoint, the hidden discovery, or a feature
## (water point, rest area, viewpoint, campsite). Its position is a distance
## along the path plus a sideways offset, so moving the path moves the spot.

enum Kind { CHECKPOINT, DISCOVERY, WATER, REST, VIEWPOINT, CAMPSITE }

## Saved by TrailManager for checkpoints and discoveries; unique per trail.
@export var id: StringName = &""
## Shown to the player ("Discovered: <name>.").
@export var display_name: String = ""
## Sinhala line shown above the name on the spot's sign, if any ("නැවතුම 1").
@export var sinhala_name: String = ""
@export var kind: Kind = Kind.CHECKPOINT
## Metres along the path from the start.
@export var distance: float = 0.0
## Metres sideways from the path centre: positive to the right of a hiker
## walking from the start, negative to the left.
@export var side_offset: float = 0.0
