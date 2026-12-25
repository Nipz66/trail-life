class_name TerrainShape
extends RefCounted
## The shape of the village ground as pure functions (no nodes), shared by
## the terrain mesh, the plants, the paths and the tests.
##
## Axes: x east, z south (north is -z). Heights in metres; the village
## plateau is y = 0. Inside the playable square (|x|, |z| <= PLAY_HALF) the
## ground is a flat plateau with tea terraces east, west and north, a gentle
## rise in the south, a flat railway corridor and a smooth ramp for the trail.
## Terrace risers and treads fall exactly on the 1.5 m mesh grid, and every
## slope inside is 35 degrees or less, so there are no ledges to get stuck on.
## Outside the square the ground rises into hills (never reachable).

const PLAY_HALF: float = 60.0
## Mesh cell size inside the playable square.
const CELL: float = 1.5
## Mesh cell size outside it, and how far the outer ground reaches.
const OUTER_CELL: float = 6.0
const OUTER_HALF: float = 150.0

const PLATEAU_HALF_X: float = 33.0
const PLATEAU_NORTH_Z: float = -30.0
const PLATEAU_SOUTH_Z: float = 45.0
const SOUTH_RISE: float = 2.5
const SOUTH_RISE_LENGTH: float = 15.0

## A terrace: a 1.5 m bank (one cell) rising 0.75 m, then a 3 m flat tread.
const TERRACE_BANK: float = 1.5
const TERRACE_TREAD: float = 3.0
const TERRACE_RISE: float = 0.75

const RAIL_Z: float = -24.0
const RAIL_FLAT_HALF: float = 4.0
const RAIL_BLEND: float = 10.0
## Where the railway cutting ends in the hills outside the map.
const RAIL_TUNNEL_X: float = 90.0

## The trail climbs north along x = 0 as a smooth ramp this wide (each side).
const TRAIL_HALF: float = 3.0
const TRAIL_BLEND: float = 3.0
const TRAIL_GATE_Z: float = -57.5

const ROAD_HALF: float = 2.5

static var _noise: FastNoiseLite = null


## Ground height of the shape at (x, z).
static func height(x: float, z: float) -> float:
	var cx: float = clampf(x, -PLAY_HALF, PLAY_HALF)
	var cz: float = clampf(z, -PLAY_HALF, PLAY_HALF)
	var h: float = _inner_height(cx, cz)
	var outside: float = maxf(absf(x) - PLAY_HALF, absf(z) - PLAY_HALF)
	if outside > 0.0:
		h += _outer_rise(x, z, outside)
	return h


## Height of the drawn mesh (and its collision) at (x, z) inside the playable
## square: the shape sampled on the 1.5 m grid and interpolated over the same
## two triangles per cell that the mesh uses (split along the x0z0-x1z1
## diagonal). Outside the square it returns height().
static func mesh_height(x: float, z: float) -> float:
	if absf(x) > PLAY_HALF or absf(z) > PLAY_HALF:
		# Outer ground: the coarse grid (the cells next to the playable
		# square are stitched differently, so this is close, not exact).
		return _grid_height(x, z, OUTER_HALF, OUTER_CELL)
	return _grid_height(x, z, PLAY_HALF, CELL)


static func _grid_height(x: float, z: float, half: float, cell: float) -> float:
	var gx: float = (x + half) / cell
	var gz: float = (z + half) / cell
	var cells: int = int(round(2.0 * half / cell))
	var i: int = clampi(int(floor(gx)), 0, cells - 1)
	var j: int = clampi(int(floor(gz)), 0, cells - 1)
	var u: float = gx - float(i)
	var w: float = gz - float(j)
	var x0: float = -half + float(i) * cell
	var z0: float = -half + float(j) * cell
	var h00: float = height(x0, z0)
	var h10: float = height(x0 + cell, z0)
	var h01: float = height(x0, z0 + cell)
	var h11: float = height(x0 + cell, z0 + cell)
	if u >= w:
		return h00 + u * (h10 - h00) + w * (h11 - h10)
	return h00 + w * (h01 - h00) + u * (h11 - h01)


## Height of a stair of terraces `distance` metres into the slope.
static func terrace_steps(distance: float) -> float:
	if distance <= 0.0:
		return 0.0
	var pitch: float = TERRACE_BANK + TERRACE_TREAD
	var step: float = floor(distance / pitch)
	var rest: float = distance - step * pitch
	return TERRACE_RISE * (step + clampf(rest / TERRACE_BANK, 0.0, 1.0))


## True inside the playable square, away from the edge by `margin`.
static func is_inside_play(x: float, z: float, margin: float = 0.0) -> bool:
	return absf(x) <= PLAY_HALF - margin and absf(z) <= PLAY_HALF - margin


static func _inner_height(x: float, z: float) -> float:
	# East and west terraces, flattened around the railway.
	var east_west: float = terrace_steps(absf(x) - PLATEAU_HALF_X)
	east_west *= smoothstep(RAIL_FLAT_HALF, RAIL_FLAT_HALF + RAIL_BLEND, absf(z - RAIL_Z))
	# North terraces, with a smooth ramp along the trail.
	var north: float = 0.0
	var into_north: float = PLATEAU_NORTH_Z - z
	if into_north > 0.0:
		var stair: float = terrace_steps(into_north)
		var ramp: float = into_north * TERRACE_RISE / (TERRACE_BANK + TERRACE_TREAD)
		var away_from_trail: float = smoothstep(TRAIL_HALF, TRAIL_HALF + TRAIL_BLEND, absf(x))
		north = lerpf(ramp, stair, away_from_trail)
	# A gentle grassy rise in the south.
	var south: float = 0.0
	if z > PLATEAU_SOUTH_Z:
		south = SOUTH_RISE * smoothstep(0.0, SOUTH_RISE_LENGTH, z - PLATEAU_SOUTH_Z)
	return maxf(east_west, maxf(north, south))


## Hills outside the map. The railway cutting, the road out of the village
## and the trail beyond the gate stay low so they can be seen continuing.
static func _outer_rise(x: float, z: float, outside: float) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 7
		_noise.frequency = 0.012
		_noise.fractal_octaves = 3
	var bumps: float = (_noise.get_noise_2d(x, z) * 0.5 + 0.5) * minf(outside, 50.0) * 0.4
	var rise: float = outside * 0.16 + bumps
	var keep: float = 1.0
	# Railway cutting up to the tunnels.
	var rail: float = maxf(smoothstep(5.0, 14.0, absf(z - RAIL_Z)),
			smoothstep(RAIL_TUNNEL_X - 2.0, RAIL_TUNNEL_X + 6.0, absf(x)))
	keep = minf(keep, rail)
	# Road south and trail north keep a gentle climb.
	if absf(z) > PLAY_HALF:
		keep = minf(keep, lerpf(0.2, 1.0, smoothstep(3.0, 14.0, absf(x))))
	return rise * keep
