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
##   discovery and the campsite.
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
}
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
	return base + outside * 0.22 + bumps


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
	var pts: PackedVector2Array = path.points
	var stride: int = 10
	for j: int in n:
		for i: int in n:
			var x: float = -HALF + float(i) * COARSE
			var z: float = -HALF + float(j) * COARSE
			var best: float = INF
			var k: int = 0
			while k < pts.size():
				var p: Vector2 = pts[k]
				var dd: float = (p.x - x) * (p.x - x) + (p.y - z) * (p.y - z)
				if dd < best:
					best = dd
				k += stride
			var d: float = sqrt(best)
			_coarse_distance[j * n + i] = d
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
			heights[j * n + i] = _apply_pads(x, z, h)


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
