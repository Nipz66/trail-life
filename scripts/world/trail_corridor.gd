class_name TrailCorridor
extends RefCounted
## Where a hiker can walk on a trail map, and the natural barriers that keep
## them there (step 8B2), as pure data (no nodes). The path sweeps across the
## map four times; without barriers a hiker could cut from one leg to the
## next and skip most of the walk.
##
## The walkable area is a union of polygons:
## - a band along the path, `barrier_distance` metres either side, per zone
##   (narrow in the forest, by the stream, on the ridge and in the campsite
##   woods; whole hillsides wide in the open tea);
## - pockets: the start, the campsite, the waterfall pool, the slope below the
##   viewpoint (so nothing stands between the view and the platform), and a
##   bent side passage to the hidden stone marker.
## Its outline is where the barriers stand (thick undergrowth, boulders, rocky
## banks), except along the map edge, which has its own walls. Built once per
## trail and cached (see for_trail()).

## Barrier lines are sampled this far apart (metres).
const BARRIER_STEP: float = 1.25
## Outline points this close to the map edge need no barrier (the edge walls).
const EDGE_MARGIN: float = 0.8
const START_POCKET: float = 9.0
const START_BEHIND: float = 8.0
const CAMPSITE_POCKET: float = 13.0
const POOL_POCKET: float = 4.4
const VIEW_PLATFORM_POCKET: float = 6.0
## The slope below the viewpoint: radius and half angle (degrees) of the
## walkable sector toward the view.
const VIEW_SLOPE_RADIUS: float = 28.0
const VIEW_SLOPE_HALF_ANGLE: float = 70.0
## The passage to the hidden discovery: half width, and the clearing's radius.
const PASSAGE_HALF_WIDTH: float = 2.2
const CLEARING_RADIUS: float = 4.2
## Trees and other tall plants stay this far from the path centre (so they never
## hide the path or come between the camera and the player).
const TREE_CLEARANCE: float = 5.5
## Low plants (ferns, grass) stay off the bare path and its edge.
const PLANT_CLEARANCE: float = 2.3

static var _cache: Dictionary = {}

var shape: TrailShape = null
## Walkable area: outer outlines and holes (map metres, x and z).
var outers: Array[PackedVector2Array] = []
var holes: Array[PackedVector2Array] = []
## Barrier lines: each {points: PackedVector2Array, outward: PackedVector2Array
## (unit, away from the walkable side), closed: bool}.
var barriers: Array[Dictionary] = []
## The discovery passage's centre line (mouth on the path edge first).
var passage: PackedVector2Array = PackedVector2Array()
## Seconds the last build took.
var build_seconds: float = 0.0

var _tree_clear: Array[PackedVector2Array] = []
var _plant_clear: Array[PackedVector2Array] = []


static func for_trail(trail_data: TrailData) -> TrailCorridor:
	var key: String = trail_data.resource_path if not trail_data.resource_path.is_empty() \
			else str(trail_data.get_instance_id())
	if not _cache.has(key):
		_cache[key] = TrailCorridor.new(TrailShape.for_trail(trail_data))
	return _cache[key]


static func clear_cache() -> void:
	_cache.clear()


func _init(trail_shape: TrailShape) -> void:
	var started: int = Time.get_ticks_usec()
	shape = trail_shape
	_build_area()
	_build_barriers()
	var line: PackedVector2Array = _path_line(0.0, shape.path.length, START_BEHIND, 4.0, 2)
	_tree_clear = Geometry2D.offset_polyline(line, TREE_CLEARANCE, Geometry2D.JOIN_ROUND,
			Geometry2D.END_ROUND)
	_plant_clear = Geometry2D.offset_polyline(line, PLANT_CLEARANCE, Geometry2D.JOIN_ROUND,
			Geometry2D.END_ROUND)
	build_seconds = float(Time.get_ticks_usec() - started) / 1000000.0


# ---- Queries -------------------------------------------------------------------

## True when (x, z) is inside the walkable area (barrier lines are its edge).
func is_walkable_area(p: Vector2) -> bool:
	var inside: bool = false
	for outline: PackedVector2Array in outers:
		if Geometry2D.is_point_in_polygon(p, outline):
			inside = true
			break
	if not inside:
		return false
	for hole: PackedVector2Array in holes:
		if Geometry2D.is_point_in_polygon(p, hole):
			return false
	return true


## True when (x, z) is closer than TREE_CLEARANCE to the path centre line.
func is_near_path(p: Vector2) -> bool:
	return inside_any(p, _tree_clear)


## True when (x, z) is closer than PLANT_CLEARANCE to the path centre line.
func is_on_path_edge(p: Vector2) -> bool:
	return inside_any(p, _plant_clear)


## Total length of all barrier lines (metres).
func barrier_length() -> float:
	var total: float = 0.0
	for line: Dictionary in barriers:
		var points: PackedVector2Array = line["points"]
		for i: int in range(1, points.size()):
			total += points[i - 1].distance_to(points[i])
	return total


## True when p is inside any of the polygons.
static func inside_any(p: Vector2, polygons: Array[PackedVector2Array]) -> bool:
	for polygon: PackedVector2Array in polygons:
		if Geometry2D.is_point_in_polygon(p, polygon):
			# Offsetting can return holes too (clockwise); none are expected
			# for a path that never comes back within twice the offset.
			return true
	return false


# ---- Building ------------------------------------------------------------------

func _build_area() -> void:
	var trail: TrailData = shape.trail
	var length: float = shape.path.length
	var pieces: Array[PackedVector2Array] = []
	for i: int in trail.zones.size():
		var zone: TrailZone = trail.zones[i]
		var from: float = zone.from_distance
		var to: float = trail.zones[i + 1].from_distance if i + 1 < trail.zones.size() else length
		var behind: float = START_BEHIND if i == 0 else 0.0
		var line: PackedVector2Array = _path_line(maxf(from - 3.0, 0.0), minf(to + 3.0, length),
				behind, 4.0 if to >= length else 0.0, 1 if zone.barrier_distance > 10.0 else 2)
		pieces.append_array(Geometry2D.offset_polyline(line, zone.barrier_distance,
				Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))
	pieces.append(_circle(shape.start_centre(), START_POCKET))
	pieces.append(_circle(shape.campsite_centre(), CAMPSITE_POCKET))
	if shape.pool_centre().is_finite():
		pieces.append(_circle(shape.pool_centre(), POOL_POCKET))
	if shape.viewpoint_centre().is_finite():
		pieces.append(_circle(shape.viewpoint_centre(), VIEW_PLATFORM_POCKET))
		pieces.append(_sector(shape.viewpoint_centre(), shape.vista_direction(),
				VIEW_SLOPE_RADIUS, deg_to_rad(VIEW_SLOPE_HALF_ANGLE)))
	var discovery: TrailSpot = trail.get_first_spot(TrailSpot.Kind.DISCOVERY)
	if discovery != null:
		passage = _passage_line(discovery)
		pieces.append_array(Geometry2D.offset_polyline(passage, PASSAGE_HALF_WIDTH,
				Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))
		pieces.append(_circle(shape.spot_position(discovery), CLEARING_RADIUS))

	for piece: PackedVector2Array in pieces:
		_union_add(piece)
	# Clip to the playable square (the map edge has walls already).
	var square := PackedVector2Array([
		Vector2(-TrailShape.HALF, -TrailShape.HALF), Vector2(TrailShape.HALF, -TrailShape.HALF),
		Vector2(TrailShape.HALF, TrailShape.HALF), Vector2(-TrailShape.HALF, TrailShape.HALF)])
	var clipped: Array[PackedVector2Array] = []
	for outline: PackedVector2Array in outers:
		for part: PackedVector2Array in Geometry2D.intersect_polygons(outline, square):
			clipped.append(part)
	outers = clipped


## The path's centre line from `from` to `to` (every `stride` samples),
## extended `behind` metres before the start and `beyond` past the end.
func _path_line(from: float, to: float, behind: float, beyond: float, stride: int) -> PackedVector2Array:
	var path: TrailPath = shape.path
	var line: PackedVector2Array = PackedVector2Array()
	if behind > 0.0:
		line.append(path.position_at(0.0) - path.tangent_at(0.0) * behind)
	var s: float = from
	while s < to:
		line.append(path.position_at(s))
		s += TrailPath.SAMPLE_STEP * float(stride)
	line.append(path.position_at(to))
	if beyond > 0.0:
		line.append(path.position_at(path.length) + path.tangent_at(path.length) * beyond)
	return line


## A bent passage from the path edge to the discovery, so the stone cannot be
## seen from the path: out to one side, then turning toward the stone.
func _passage_line(spot: TrailSpot) -> PackedVector2Array:
	var path: TrailPath = shape.path
	var side: float = signf(spot.side_offset) if spot.side_offset != 0.0 else 1.0
	var reach: float = absf(spot.side_offset)
	var stone: Vector2 = shape.spot_position(spot)
	var mouth: Vector2 = path.offset_point(spot.distance - 9.0, side * 3.0)
	var bend: Vector2 = path.offset_point(spot.distance - 9.5, side * reach * 0.6)
	var line := PackedVector2Array([mouth, bend])
	line.append(bend.lerp(stone, 0.55) + path.tangent_at(spot.distance) * 2.5)
	line.append(stone)
	return line


static func _circle(centre: Vector2, radius: float) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	var sides: int = maxi(12, int(radius * 3.0))
	for k: int in sides:
		var angle: float = TAU * float(k) / float(sides)
		result.append(centre + Vector2(cos(angle), sin(angle)) * radius)
	return result


static func _sector(centre: Vector2, direction: Vector2, radius: float, half_angle: float) -> PackedVector2Array:
	var result := PackedVector2Array([centre])
	var base: float = direction.angle()
	var steps: int = 16
	for k: int in steps + 1:
		var angle: float = base - half_angle + 2.0 * half_angle * float(k) / float(steps)
		result.append(centre + Vector2(cos(angle), sin(angle)) * radius)
	return result


static func _signed_area(polygon: PackedVector2Array) -> float:
	var area: float = 0.0
	for i: int in polygon.size():
		var a: Vector2 = polygon[i]
		var b: Vector2 = polygon[(i + 1) % polygon.size()]
		area += a.x * b.y - b.x * a.y
	return area * 0.5


## Adds a polygon to the union of `outers` (and `holes`).
func _union_add(piece: PackedVector2Array) -> void:
	if piece.size() < 3:
		return
	var merged: PackedVector2Array = piece
	var i: int = 0
	while i < outers.size():
		var result: Array[PackedVector2Array] = Geometry2D.merge_polygons(outers[i], merged)
		if result.size() == 1 or _count_outlines(result) == 1:
			# They overlapped: one outline (and maybe holes).
			var biggest: int = 0
			for k: int in result.size():
				if absf(_signed_area(result[k])) > absf(_signed_area(result[biggest])):
					biggest = k
			var sign_outer: float = signf(_signed_area(result[biggest]))
			for k: int in result.size():
				if k != biggest and signf(_signed_area(result[k])) != sign_outer:
					holes.append(result[k])
			merged = result[biggest]
			outers.remove_at(i)
			i = 0
		else:
			i += 1
	outers.append(merged)


## How many of a merge result's polygons are outlines (not holes).
static func _count_outlines(result: Array[PackedVector2Array]) -> int:
	if result.is_empty():
		return 0
	var biggest: int = 0
	for k: int in result.size():
		if absf(_signed_area(result[k])) > absf(_signed_area(result[biggest])):
			biggest = k
	var sign_outer: float = signf(_signed_area(result[biggest]))
	var count: int = 0
	for polygon: PackedVector2Array in result:
		if signf(_signed_area(polygon)) == sign_outer:
			count += 1
	return count


func _build_barriers() -> void:
	barriers.clear()
	var loops: Array[PackedVector2Array] = []
	loops.append_array(outers)
	loops.append_array(holes)
	for loop: PackedVector2Array in loops:
		var points: PackedVector2Array = _resample_loop(loop, BARRIER_STEP)
		if points.size() < 3:
			continue
		var count: int = points.size()
		var on_edge: PackedByteArray = PackedByteArray()
		on_edge.resize(count)
		var any_edge: bool = false
		for k: int in count:
			var p: Vector2 = points[k]
			if absf(p.x) >= TrailShape.HALF - EDGE_MARGIN or absf(p.y) >= TrailShape.HALF - EDGE_MARGIN:
				on_edge[k] = 1
				any_edge = true
		if not any_edge:
			_add_barrier(points, true)
			continue
		# Split into runs between edge points, starting just after one.
		var first: int = 0
		while on_edge[first] == 0:
			first += 1
		var run: PackedVector2Array = PackedVector2Array()
		for step: int in range(1, count + 1):
			var k: int = (first + step) % count
			if on_edge[k] == 1:
				if run.size() >= 2:
					_add_barrier(run, false)
				run = PackedVector2Array()
			else:
				run.append(points[k])
		if run.size() >= 2:
			_add_barrier(run, false)


func _add_barrier(points: PackedVector2Array, closed: bool) -> void:
	if closed:
		points.append(points[0])
	var outward: PackedVector2Array = PackedVector2Array()
	outward.resize(points.size())
	var flip: float = 0.0
	for k: int in points.size():
		var a: Vector2 = points[maxi(k - 1, 0)]
		var b: Vector2 = points[mini(k + 1, points.size() - 1)]
		var tangent: Vector2 = (b - a).normalized()
		var normal: Vector2 = Vector2(-tangent.y, tangent.x)
		if flip == 0.0:
			# Which side is walkable: test once, half a metre either way.
			flip = -1.0 if is_walkable_area(points[k] + normal * 0.5) else 1.0
		outward[k] = normal * flip
	barriers.append({"points": points, "outward": outward, "closed": closed})


static func _resample_loop(loop: PackedVector2Array, step: float) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	var count: int = loop.size()
	if count < 3:
		return result
	var carry: float = 0.0
	for i: int in count:
		var a: Vector2 = loop[i]
		var b: Vector2 = loop[(i + 1) % count]
		var length: float = a.distance_to(b)
		var t: float = carry
		while t < length:
			result.append(a.lerp(b, t / length))
			t += step
		carry = t - length
	return result
