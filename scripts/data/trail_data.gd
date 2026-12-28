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

@export_group("Scenery")
## The parts of the trail, sorted by from_distance (the first starts at 0).
@export var zones: Array[TrailZone] = []
## The stream's centre line (x, z), from its source down to where it leaves the
## map. It crosses the path once, under a footbridge.
@export var stream_points: PackedVector2Array = PackedVector2Array()
## Metres along the stream where it drops over the waterfall into its pool.
@export var waterfall_at: float = 0.0
## Where the stone railway bridge stands (x, z, outside the map), seen from
## the viewpoint across a deep valley.
@export var vista_bridge: Vector2 = Vector2.ZERO
## The landmark peak (x, z) and its summit height, far beyond the bridge.
@export var vista_peak: Vector2 = Vector2.ZERO
@export var vista_peak_height: float = 200.0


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


## The zone at `distance` along the path (null if there are none).
func zone_at(distance: float) -> TrailZone:
	var found: TrailZone = null
	for zone: TrailZone in zones:
		if zone != null and distance >= zone.from_distance:
			found = zone
	if found == null and not zones.is_empty():
		found = zones[0]
	return found


## Where `kind` begins and ends along a path of `length` metres:
## Vector2(from, to), or Vector2(-1, -1) if the trail has no such zone.
func zone_range(kind: TrailZone.Kind, length: float) -> Vector2:
	for i: int in zones.size():
		if zones[i].kind == kind:
			var to: float = zones[i + 1].from_distance if i + 1 < zones.size() else length
			return Vector2(zones[i].from_distance, to)
	return Vector2(-1.0, -1.0)
