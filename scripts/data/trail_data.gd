class_name TrailData
extends Resource
## A hiking trail as data: the path's centre line, its height profile and the
## spots along it. The terrain, the signs and the checkpoints are all built
## from this (see TrailPath, TrailShape, TrailFeatures).

enum Difficulty { EASY, MODERATE, HARD }

@export var id: StringName = &""
@export var display_name: String = ""
@export var difficulty: Difficulty = Difficulty.EASY
## Centre line control points (x, z) in map metres, start first. The path is a
## smooth curve through them.
@export var control_points: PackedVector2Array = PackedVector2Array()
## Height profile: (distance along the path, height) pairs, sorted by
## distance. Heights between them are linear.
@export var elevation_profile: PackedVector2Array = PackedVector2Array()
## Width of the bare earth path in metres.
@export var path_width: float = 2.5
## A distance sign stands every this many metres (not at the start or end).
@export var sign_interval: float = 200.0
@export var spots: Array[TrailSpot] = []


func get_spots(kind: TrailSpot.Kind) -> Array[TrailSpot]:
	var result: Array[TrailSpot] = []
	for spot: TrailSpot in spots:
		if spot != null and spot.kind == kind:
			result.append(spot)
	return result


## The first spot of this kind, or null.
func get_first_spot(kind: TrailSpot.Kind) -> TrailSpot:
	var found: Array[TrailSpot] = get_spots(kind)
	return found[0] if not found.is_empty() else null


## Path height at `distance` from the profile (clamped at both ends).
func elevation_at(distance: float) -> float:
	var profile: PackedVector2Array = elevation_profile
	if profile.is_empty():
		return 0.0
	if distance <= profile[0].x:
		return profile[0].y
	for i: int in range(1, profile.size()):
		if distance <= profile[i].x:
			var a: Vector2 = profile[i - 1]
			var b: Vector2 = profile[i]
			return lerpf(a.y, b.y, (distance - a.x) / maxf(b.x - a.x, 0.0001))
	return profile[profile.size() - 1].y
