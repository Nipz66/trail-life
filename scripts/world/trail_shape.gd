class_name TrailShape
extends RefCounted
## The ground of a trail map as data (no nodes): heights on the 2.5 m mesh
## grid inside the playable square, built from a TrailData, plus the hills
## outside it. Shared by the terrain mesh, the features and the tests, and
## built once per trail (see for_trail()).
##
## How the height is made, everywhere inside the square:
## - Path field: a smooth average of the path's profile heights nearby, with a
##   kernel that is narrow at the path (so the path sits on a level bench at
##   its profile height) and widens with the distance from it (so the ground
##   between two legs of the path is a smooth hillside). Far from every leg it
##   eases to the average height of the trail.
## - Relief: noise hills that grow from nothing at the bench to full height
##   35 m from the path.
## - Pads: level places for the start, the water point, the rest area, the
##   discovery, the viewpoint platform and the campsite.
## - Water (8B2): a shallow stream channel (not under the path bench, which the
##   footbridge spans) and a pool at the foot of the waterfall.
## - The viewpoint (8B2): beyond its platform the ground falls away toward the
##   view, and outside the map a deep valley opens toward the stone bridge.
## Near the path the field is computed at every vertex; further out on a
## 10 m grid and interpolated (blended between 14 and 20 m, so there is no
## seam). Every slope inside the square stays at 40 degrees or less (tested).
##
## Axes: x east, z south, heights in metres.

const HALF: float = 200.0
const CELL: float = 2.5
const CELLS: int = 160
const COARSE: float = 10.0
const COARSE_CELLS: int = 40
## Outer hills: coarse cells out to OUTER_HALF (never reachable).
const OUTER_CELL: float = 20.0
const OUTER_HALF: float = 440.0

const KERNEL_MIN: float = 6.0
const KERNEL_GROWTH: float = 3.0
const KERNEL_MAX: float = 150.0
## Far from the path the ground eases to the trail's average height.
const REGIONAL_WEIGHT: float = 1.0
const REGIONAL_FROM: float = 20.0
const REGIONAL_TO: float = 80.0
const RELIEF_HEIGHT: float = 8.0
const RELIEF_FROM: float = 5.0
const RELIEF_TO: float = 45.0
## Vertices nearer than this (by the coarse estimate) are computed exactly.
const EXACT_BELOW: float = 16.0
const FINE_TO_COARSE_FROM: float = 8.0
const FINE_TO_COARSE_TO: float = 12.0
## Smoothing of the 10 m grid, away from the path.
const COARSE_SMOOTHING_PASSES: int = 8
const COARSE_KEEP_NEAR: float = 12.0

## Level pads: flat radius and blend radius (metres) by spot kind.
const PAD_START: Vector2 = Vector2(7.0, 16.0)
const PAD_SIZES: Dictionary = {
	TrailSpot.Kind.WATER: Vector2(3.0, 9.0),
	TrailSpot.Kind.REST: Vector2(5.0, 12.0),
	TrailSpot.Kind.DISCOVERY: Vector2(3.5, 10.0),
	TrailSpot.Kind.CAMPSITE: Vector2(10.0, 20.0),
	TrailSpot.Kind.VIEWPOINT: Vector2(4.5, 10.0),
}
## Stream channel: depth, full-depth half width, edge half width (metres).
const STREAM_DEPTH: float = 0.45
const STREAM_INNER: float = 1.0
const STREAM_OUTER: float = 2.6
## The channel fades out between these distances from the path centre, so the
## bench under the footbridge stays level.
const STREAM_PATH_FROM: float = 1.7
const STREAM_PATH_TO: float = 3.4
## The waterfall pool: its centre this far down the stream from the fall,
## depth, flat radius, edge radius.
const POOL_AFTER_FALL: float = 3.0
const POOL_DEPTH: float = 0.55
const POOL_INNER: float = 1.4
const POOL_OUTER: float = 3.0
## Beyond the viewpoint platform the ground falls toward the view: by up to
## DROP_DEPTH, from DROP_FROM to DROP_TO metres from the platform's middle,
## never within DROP_PATH_CLEAR metres of the path.
const DROP_DEPTH: float = 20.0
const DROP_FROM: float = 7.0
const DROP_TO: float = 85.0
const DROP_PATH_CLEAR: Vector2 = Vector2(9.0, 16.0)
## Outside the map toward the bridge the hills open into a valley this deep.
const VALLEY_FLOOR: float = -45.0
## The campsite pad's centre lies this far past the end of the path.
const CAMPSITE_BEYOND_END: float = 4.0
## The start pad's centre lies this far behind the start.
const START_BEHIND: float = 2.0

static var _cache: Dictionary = {}

var path: TrailPath = null
var trail: TrailData = null
## (CELLS + 1)^2 heights, row by row (z), on the mesh grid.
var heights: PackedFloat32Array = PackedFloat32Array()
## Seconds the last build took (printed by the tests).
var build_seconds: float = 0.0

var _coarse_heights: PackedFloat32Array = PackedFloat32Array()
var _coarse_distance: PackedFloat32Array = PackedFloat32Array()
## Distance along the path of the sample nearest to each coarse node.
var _coarse_along: PackedFloat32Array = PackedFloat32Array()
## Stream centre line (dense) and its bounding box grown by the channel width.
var _stream: PackedVector2Array = PackedVector2Array()
var _stream_box: Rect2 = Rect2()
var _pool: Vector2 = Vector2.INF
var _viewpoint: Vector2 = Vector2.INF
var _vista_dir: Vector2 = Vector2.ZERO
var _regional: float = 0.0
var _pads: Array[Dictionary] = []
var _relief: FastNoiseLite = null
var _outer_noise: FastNoiseLite = null


## The shape for a trail, built on first use and kept for the session.
static func for_trail(trail_data: TrailData) -> TrailShape:
	var key: String = trail_data.resource_path if not trail_data.resource_path.is_empty() \
			else str(trail_data.get_instance_id())
	if not _cache.has(key):
		_cache[key] = TrailShape.new(trail_data)
	return _cache[key]


## Forgets built shapes (tests use it to time a cold build).
static func clear_cache() -> void:
	_cache.clear()


func _init(trail_data: TrailData) -> void:
	var started: int = Time.get_ticks_usec()
	trail = trail_data
	path = TrailPath.new(trail_data)
	_relief = FastNoiseLite.new()
	_relief.seed = 11
	_relief.frequency = 0.012
	_relief.fractal_octaves = 2
	_outer_noise = FastNoiseLite.new()
	_outer_noise.seed = 5
	_outer_noise.frequency = 0.01
	_outer_noise.fractal_octaves = 3
	var total: float = 0.0
	for h: float in path.heights:
		total += h
	_regional = total / maxf(float(path.heights.size()), 1.0)
	_make_water()
	_make_vista()
	_make_pads()
	_build_coarse()
	_build_fine()
	build_seconds = float(Time.get_ticks_usec() - started) / 1000000.0


# ---- Reading -------------------------------------------------------------------

## Height of the drawn ground (and its collision) at (x, z): inside the square
## the grid heights over the same two triangles per cell as the mesh (split
## along the x0z0-x1z1 diagonal); outside it the outer hills.
func height(x: float, z: float) -> float:
	if absf(x) > HALF or absf(z) > HALF:
		return outer_height(x, z)
	var gx: float = (x + HALF) / CELL
	var gz: float = (z + HALF) / CELL
	var i: int = clampi(int(floor(gx)), 0, CELLS - 1)
	var j: int = clampi(int(floor(gz)), 0, CELLS - 1)
	var u: float = gx - float(i)
	var w: float = gz - float(j)
	var h00: float = grid_height(i, j)
	var h10: float = grid_height(i + 1, j)
	var h01: float = grid_height(i, j + 1)
	var h11: float = grid_height(i + 1, j + 1)
	if u >= w:
		return h00 + u * (h10 - h00) + w * (h11 - h10)
	return h00 + w * (h01 - h00) + u * (h11 - h01)


func grid_height(i: int, j: int) -> float:
	return heights[j * (CELLS + 1) + i]


## Map position of grid vertex (i, j).
func grid_point(i: int, j: int) -> Vector3:
	return Vector3(-HALF + float(i) * CELL, grid_height(i, j), -HALF + float(j) * CELL)


## Rough distance from the path (from the 10 m grid), for cheap filters.
func approx_distance(x: float, z: float) -> float:
	return _sample_coarse(_coarse_distance, x, z)


## Rough distance along the path of the nearest stretch of path (from the
## 10 m grid; good for choosing scenery, not for exact placement).
func approx_along(x: float, z: float) -> float:
	var n: int = COARSE_CELLS + 1
	var i: int = clampi(int(round((x + HALF) / COARSE)), 0, COARSE_CELLS)
	var j: int = clampi(int(round((z + HALF) / COARSE)), 0, COARSE_CELLS)
	return _coarse_along[j * n + i]


## The zone of the trail nearest to (x, z) (rough, see approx_along).
func zone_near(x: float, z: float) -> TrailZone:
	return trail.zone_at(approx_along(x, z))


## The stream's centre line, densely sampled (empty if the trail has none).
func stream_line() -> PackedVector2Array:
	return _stream


## Middle of the waterfall pool (INF if there is no stream).
func pool_centre() -> Vector2:
	return _pool


## Middle of the viewpoint platform (INF if there is no viewpoint).
func viewpoint_centre() -> Vector2:
	return _viewpoint


## Unit direction from the viewpoint platform toward the bridge.
func vista_direction() -> Vector2:
	return _vista_dir


## Ground height of the outer hills at (x, z): the height at the nearest edge
## point plus a rise with the distance past the edge.
func outer_height(x: float, z: float) -> float:
	var cx: float = clampf(x, -HALF, HALF)
	var cz: float = clampf(z, -HALF, HALF)
	var outside: float = maxf(absf(x) - HALF, absf(z) - HALF)
	var base: float = height(cx, cz)
	if outside <= 0.0:
		return base
	var bumps: float = (_outer_noise.get_noise_2d(x, z) * 0.5 + 0.5) * minf(outside, 80.0) * 0.45
	var h: float = base + outside * 0.22 + bumps
	if _viewpoint.is_finite():
		# The valley toward the bridge: a widening cut, starting at the edge.
		var rel: Vector2 = Vector2(x, z) - _viewpoint
		var along: float = rel.dot(_vista_dir)
		var across: float = absf(rel.dot(Vector2(-_vista_dir.y, _vista_dir.x)))
		var half_width: float = 60.0 + along * 0.7
		var weight: float = (1.0 - smoothstep(half_width * 0.45, half_width, across)) \
				* smoothstep(60.0, 150.0, along) * smoothstep(0.0, 60.0, outside)
		var floor_y: float = VALLEY_FLOOR + _outer_noise.get_noise_2d(x * 0.7, z * 0.7) * 14.0
		h = lerpf(h, minf(h, floor_y), weight)
	return h


## Map position (x, z) of a spot: on the path at its distance, moved sideways.
func spot_position(spot: TrailSpot) -> Vector2:
	if spot.kind == TrailSpot.Kind.CAMPSITE:
		return campsite_centre()
	return path.offset_point(minf(spot.distance, path.length), spot.side_offset)


## Middle of the campsite pad, a little past the end of the path.
func campsite_centre() -> Vector2:
	return path.position_at(path.length) + path.tangent_at(path.length) * CAMPSITE_BEYOND_END


## Middle of the start pad, a little behind the start.
func start_centre() -> Vector2:
	return path.position_at(0.0) - path.tangent_at(0.0) * START_BEHIND


## The ground point at (x, z) as a Vector3.
func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, height(p.x, p.y), p.y)


# ---- Building ------------------------------------------------------------------

func _make_water() -> void:
	_stream.clear()
	var control: PackedVector2Array = trail.stream_points
	if control.size() < 2:
		return
	_stream = TrailPath.smooth_line(control, 1.0)
	var box := Rect2(_stream[0], Vector2.ZERO)
	for p: Vector2 in _stream:
		box = box.expand(p)
	_stream_box = box.grow(STREAM_OUTER + POOL_OUTER)
	_pool = point_on_stream(trail.waterfall_at + POOL_AFTER_FALL)


## The point `distance` metres down the stream from its source.
func point_on_stream(distance: float) -> Vector2:
	if _stream.is_empty():
		return Vector2.INF
	var left: float = maxf(distance, 0.0)
	for i: int in range(1, _stream.size()):
		var step: float = _stream[i - 1].distance_to(_stream[i])
		if left <= step:
			return _stream[i - 1].lerp(_stream[i], left / maxf(step, 0.0001))
		left -= step
	return _stream[_stream.size() - 1]


## Distance from (x, z) to the stream's centre line (INF far from it).
func distance_to_stream(x: float, z: float) -> float:
	var p: Vector2 = Vector2(x, z)
	if _stream.is_empty() or not _stream_box.has_point(p):
		return INF
	var best: float = INF
	for i: int in range(1, _stream.size()):
		var a: Vector2 = _stream[i - 1]
		var ab: Vector2 = _stream[i] - a
		var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _make_vista() -> void:
	var spot: TrailSpot = trail.get_first_spot(TrailSpot.Kind.VIEWPOINT)
	if spot == null:
		return
	_viewpoint = spot_position(spot)
	_vista_dir = (trail.vista_bridge - _viewpoint).normalized()


func _make_pads() -> void:
	_pads.clear()
	_pads.append({"centre": start_centre(), "y": path.elevation_at(0.0),
			"flat": PAD_START.x, "blend": PAD_START.y})
	for spot: TrailSpot in trail.spots:
		if spot == null or not PAD_SIZES.has(spot.kind):
			continue
		var size: Vector2 = PAD_SIZES[spot.kind]
		_pads.append({"centre": spot_position(spot), "y": path.elevation_at(spot.distance),
				"flat": size.x, "blend": size.y})


func _kernel_radius(d: float) -> float:
	return clampf(KERNEL_MIN + KERNEL_GROWTH * d, KERNEL_MIN, KERNEL_MAX)


## The path field from the given samples (indices into the path).
func _field(x: float, z: float, d: float, samples: PackedInt32Array, min_radius: float) -> float:
	var r: float = maxf(_kernel_radius(d), min_radius)
	var inv_r_sq: float = 1.0 / (r * r)
	var sum: float = 0.0
	var weight: float = 0.0
	var pts: PackedVector2Array = path.points
	var hs: PackedFloat32Array = path.heights
	for index: int in samples:
		var p: Vector2 = pts[index]
		var dx: float = p.x - x
		var dz: float = p.y - z
		var q: float = (dx * dx + dz * dz) * inv_r_sq
		if q >= 1.0:
			continue
		var w: float = (1.0 - q) * (1.0 - q)
		sum += w * hs[index]
		weight += w
	var regional_w: float = REGIONAL_WEIGHT * smoothstep(REGIONAL_FROM, REGIONAL_TO, d)
	if weight + regional_w <= 0.0:
		return _regional
	return (sum + regional_w * _regional) / (weight + regional_w)


func _build_coarse() -> void:
	var n: int = COARSE_CELLS + 1
	_coarse_heights.resize(n * n)
	_coarse_distance.resize(n * n)
	_coarse_along.resize(n * n)
	var pts: PackedVector2Array = path.points
	var stride: int = 10
	for j: int in n:
		for i: int in n:
			var x: float = -HALF + float(i) * COARSE
			var z: float = -HALF + float(j) * COARSE
			var best: float = INF
			var best_k: int = 0
			var k: int = 0
			while k < pts.size():
				var p: Vector2 = pts[k]
				var dd: float = (p.x - x) * (p.x - x) + (p.y - z) * (p.y - z)
				if dd < best:
					best = dd
					best_k = k
				k += stride
			var d: float = sqrt(best)
			_coarse_distance[j * n + i] = d
			_coarse_along[j * n + i] = path.distance_of(best_k)
			var r: float = maxf(_kernel_radius(d), 15.0)
			_coarse_heights[j * n + i] = _field(x, z, d, path.coarse_samples_near(x, z, r), 15.0)
	_smooth_coarse()


## Evens out the far field: where two legs of the path at different heights
## are close, the field would otherwise change quickly half way between them.
## Nodes near the path keep their value, so the bench stays where it is.
func _smooth_coarse() -> void:
	var n: int = COARSE_CELLS + 1
	for _pass: int in COARSE_SMOOTHING_PASSES:
		var next: PackedFloat32Array = _coarse_heights.duplicate()
		for j: int in range(1, n - 1):
			for i: int in range(1, n - 1):
				var index: int = j * n + i
				var keep: float = 1.0 - smoothstep(COARSE_KEEP_NEAR, COARSE_KEEP_NEAR + 10.0,
						_coarse_distance[index])
				var average: float = (_coarse_heights[index - 1] + _coarse_heights[index + 1]
						+ _coarse_heights[index - n] + _coarse_heights[index + n]) * 0.25
				next[index] = lerpf(average, _coarse_heights[index], keep)
		_coarse_heights = next


func _sample_coarse(values: PackedFloat32Array, x: float, z: float) -> float:
	var n: int = COARSE_CELLS + 1
	var gx: float = clampf((x + HALF) / COARSE, 0.0, float(COARSE_CELLS))
	var gz: float = clampf((z + HALF) / COARSE, 0.0, float(COARSE_CELLS))
	var i: int = mini(int(floor(gx)), COARSE_CELLS - 1)
	var j: int = mini(int(floor(gz)), COARSE_CELLS - 1)
	var u: float = gx - float(i)
	var w: float = gz - float(j)
	var a: float = lerpf(values[j * n + i], values[j * n + i + 1], u)
	var b: float = lerpf(values[(j + 1) * n + i], values[(j + 1) * n + i + 1], u)
	return lerpf(a, b, w)


func _build_fine() -> void:
	var n: int = CELLS + 1
	heights.resize(n * n)
	var pts: PackedVector2Array = path.points
	# Covers both the exact distance search and the widest fine kernel.
	var search: float = maxf(EXACT_BELOW + 9.0,
			KERNEL_MIN + KERNEL_GROWTH * FINE_TO_COARSE_TO + 1.0)
	for j: int in n:
		var z: float = -HALF + float(j) * CELL
		for i: int in n:
			var x: float = -HALF + float(i) * CELL
			var d_approx: float = approx_distance(x, z)
			var coarse: float = _sample_coarse(_coarse_heights, x, z)
			var d: float = d_approx
			var base: float = coarse
			if d_approx < EXACT_BELOW:
				var near: PackedInt32Array = path.samples_near(x, z, search)
				var best: float = INF
				for index: int in near:
					var p: Vector2 = pts[index]
					var dd: float = (p.x - x) * (p.x - x) + (p.y - z) * (p.y - z)
					if dd < best:
						best = dd
				var d_exact: float = sqrt(best) if best < INF else d_approx
				d = lerpf(d_exact, d_approx, smoothstep(10.0, EXACT_BELOW, d_approx))
				if d < FINE_TO_COARSE_TO:
					var fine: float = _field(x, z, d, _every_other(near), 0.0)
					base = lerpf(fine, coarse, smoothstep(FINE_TO_COARSE_FROM, FINE_TO_COARSE_TO, d))
			var h: float = base + _relief.get_noise_2d(x, z) * RELIEF_HEIGHT \
					* smoothstep(RELIEF_FROM, RELIEF_TO, d)
			h = _apply_pads(x, z, h)
			h = _apply_water(x, z, h, d)
			heights[j * n + i] = _apply_drop(x, z, h, d)


## Every second sample (2 m apart) of a list.
func _every_other(samples: PackedInt32Array) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for index: int in samples:
		if index % 2 == 0:
			result.append(index)
	return result


func _apply_pads(x: float, z: float, h: float) -> float:
	for pad: Dictionary in _pads:
		var centre: Vector2 = pad["centre"]
		var dist: float = centre.distance_to(Vector2(x, z))
		var blend: float = pad["blend"]
		if dist >= blend:
			continue
		h = lerpf(h, pad["y"], 1.0 - smoothstep(pad["flat"], blend, dist))
	return h


## The stream channel and the waterfall pool, cut into the ground. `d` is the
## distance from the path centre.
func _apply_water(x: float, z: float, h: float, d: float) -> float:
	var ds: float = distance_to_stream(x, z)
	if ds == INF:
		return h
	var cut: float = STREAM_DEPTH * (1.0 - smoothstep(STREAM_INNER, STREAM_OUTER, ds)) \
			* smoothstep(STREAM_PATH_FROM, STREAM_PATH_TO, d)
	var to_pool: float = _pool.distance_to(Vector2(x, z))
	cut = maxf(cut, POOL_DEPTH * (1.0 - smoothstep(POOL_INNER, POOL_OUTER, to_pool)))
	return h - cut


## The ground beyond the viewpoint platform falls toward the view.
func _apply_drop(x: float, z: float, h: float, d: float) -> float:
	if not _viewpoint.is_finite():
		return h
	var rel: Vector2 = Vector2(x, z) - _viewpoint
	var r: float = rel.length()
	if r <= DROP_FROM:
		return h
	var facing: float = smoothstep(-0.2, 0.55, rel.dot(_vista_dir) / r)
	var weight: float = facing * smoothstep(DROP_FROM, DROP_TO, r) \
			* smoothstep(DROP_PATH_CLEAR.x, DROP_PATH_CLEAR.y, d)
	return h - DROP_DEPTH * weight
