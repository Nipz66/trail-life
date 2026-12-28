@tool
class_name VillagePlants
extends Node3D
## Tea bushes, trees and boulders, placed from TerrainShape with a fixed seed
## (the same every run). Repeated plants are MultiMeshes:
## - tea bushes (small, round, flat-topped, fresh green on top) in two clear
##   rows along the contour of every terrace tread, in 30 m tiles so tiles
##   out of view are culled; no collision (the player wades through them, like
##   real tea rows) and no shadows;
## - tall, slim eucalyptus scattered over the terraces; coconut palms,
##   banana clumps and round jackfruit-like trees around the houses;
## - outside the map, round trees and eucalyptus on the near hills and pines
##   only on the far hills.
## Trees inside the map get trunk collision; boulders get convex collision.

const SEED: int = 4711
## Tea rows: distance from the start of each 3 m tread to each row, and the
## spacing of bushes along a row (close enough that they merge into a hedge).
const TEA_ROWS: Array[float] = [0.8, 2.2]
const TEA_STEP: float = 0.72
const TEA_TILE: float = 30.0
const TEA_VISIBLE_RANGE: float = 110.0
const EUCALYPTUS_SPACING: float = 18.0
const FOREST_SPACING: float = 9.0
const FOREST_REACH: float = 130.0
## Outside the map, pines grow only this far past the edge or more.
const PINE_START: float = 35.0
## The forest leaves the road and trail open this wide (each side).
const FOREST_AXIS_CLEAR: float = 7.0

## Round jackfruit-like trees near the houses and shops (x, z).
const JACKFRUITS: Array[Vector2] = [
	Vector2(-19, 40), Vector2(18, 38), Vector2(-20, -12), Vector2(20, -10),
	Vector2(-28, 5), Vector2(28, 6), Vector2(-14, 4), Vector2(-28, 27),
]
const COCONUTS: Array[Vector2] = [
	Vector2(-6.5, 41), Vector2(7, 43), Vector2(-17, 26), Vector2(26, 27),
	Vector2(8, -12), Vector2(-26, -16), Vector2(-30, 36), Vector2(29, 40),
	Vector2(-7, -14), Vector2(25, -2),
]
## Banana plants, in small clumps behind and beside the houses.
const BANANAS: Array[Vector2] = [
	Vector2(-17.0, 38.6), Vector2(-16.0, 39.5),
	Vector2(18.3, 29.0), Vector2(19.3, 30.0),
	Vector2(-19.0, -3.0), Vector2(-19.8, -4.2),
	Vector2(17.6, -7.5), Vector2(18.6, -6.6),
	Vector2(-27.5, 12.0), Vector2(-28.4, 13.1),
	Vector2(26.6, 11.4),
	Vector2(10.9, 10.4), Vector2(11.8, 11.3),
]
## Boulders: x, z, size (all 1.2 m tall or lower).
const ROCKS: Array[Vector3] = [
	Vector3(-6, -38, 1.0), Vector3(7, -46, 0.8), Vector3(-30, 44, 1.1),
	Vector3(26, 42, 0.9), Vector3(-8, -18, 0.7), Vector3(30, -2, 0.8),
]

## Areas kept free of trees and tea (besides the road and trail, see
## _is_kept_clear): Rect2(x, z, width along x, depth along z).
const KEEP_CLEAR: Array[Rect2] = [
	Rect2(-4.5, -60, 9, 38),       # trail ramp up to the crossing
	Rect2(-14, 6, 13, 15),         # cafe and its veranda
	Rect2(2, 9, 10, 11),           # kade and the king coconut stand
	Rect2(-19, 27, 14, 12), Rect2(6, 25, 14, 12),     # houses by the spawn
	Rect2(-20, -12, 14, 12), Rect2(6, -10, 14, 12),   # houses by the railway
	Rect2(-29, 9, 12, 16), Rect2(16, 9, 12, 16),      # houses behind the shops
	Rect2(-26, 21, 52, 4),         # cross lanes
	Rect2(-12, -60, 24, 8),        # trail gate
	Rect2(-60, -30, 120, 12),      # railway
	Rect2(-22, 28, 4, 10),         # clothes line
]
## Trees and tea stay this far from the middle of the road inside the map.
const ROAD_CLEAR: float = 4.5

var _generated: Array[Node] = []
var _trunks: StaticBody3D = null


func _ready() -> void:
	build()


func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED

	_trunks = StaticBody3D.new()
	_trunks.name = "TreeTrunks"
	_add(_trunks)

	_build_tea(rng)
	_build_inner_trees(rng)
	_build_forest(rng)
	_build_rocks(rng)


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)


# --- Tea -------------------------------------------------------------------

## Two rows along every tread: north-south rows on the east and west
## terraces, east-west rows on the north terraces. Where the terraces meet,
## each spot belongs to whichever terrace is higher there.
func _build_tea(rng: RandomNumberGenerator) -> void:
	var tiles: Dictionary = {}
	var limit: float = TerrainShape.PLAY_HALF - 1.0
	var pitch: float = TerrainShape.TERRACE_BANK + TerrainShape.TERRACE_TREAD
	var steps: int = int(ceil(limit / pitch))
	for k: int in steps:
		for row: float in TEA_ROWS:
			var into: float = float(k) * pitch + TerrainShape.TERRACE_BANK + row
			for side: float in [-1.0, 1.0]:
				var x: float = side * (TerrainShape.PLATEAU_HALF_X + into)
				if absf(x) > limit:
					continue
				var z: float = -limit
				while z <= limit:
					_try_tea(tiles, rng, x + rng.randf_range(-0.05, 0.05),
							z + rng.randf_range(-0.06, 0.06), k, true)
					z += TEA_STEP
			var row_z: float = TerrainShape.PLATEAU_NORTH_Z - into
			if row_z < -limit:
				continue
			var row_x: float = -limit
			while row_x <= limit:
				_try_tea(tiles, rng, row_x + rng.randf_range(-0.06, 0.06),
						row_z + rng.randf_range(-0.05, 0.05), k, false)
				row_x += TEA_STEP
	var bush: Mesh = _tea_mesh()
	for key: Vector2i in tiles:
		var instance: MultiMeshInstance3D = _multimesh(bush, tiles[key], false)
		instance.name = "Tea_%d_%d" % [key.x, key.y]
		instance.visibility_range_end = TEA_VISIBLE_RANGE
		_add(instance)


func _try_tea(tiles: Dictionary, rng: RandomNumberGenerator, x: float, z: float,
		step: int, east_west: bool) -> void:
	# Draw the random numbers first, so every spot uses the same amount.
	var turn: float = rng.randf_range(0.0, TAU)
	var size: float = rng.randf_range(0.88, 1.06)
	var stretch: Vector3 = Vector3(rng.randf_range(0.95, 1.1), rng.randf_range(0.9, 1.05), 1.0)
	if not is_tea_spot(x, z, step, east_west):
		return
	var key: Vector2i = Vector2i(int(floor(x / TEA_TILE)), int(floor(z / TEA_TILE)))
	if not tiles.has(key):
		tiles[key] = []
	var basis := Basis(Vector3.UP, turn).scaled(stretch * size)
	(tiles[key] as Array).append(Transform3D(basis, Vector3(x, TerrainShape.mesh_height(x, z), z)))


## True on the flat tread of terrace `step` (0 is the lowest), owned by the
## east-west terraces or the north ones, away from the trail and clear areas.
static func is_tea_spot(x: float, z: float, step: int, east_west: bool) -> bool:
	var expected: float = TerrainShape.TERRACE_RISE * float(step + 1)
	var h: float = TerrainShape.mesh_height(x, z)
	if absf(h - expected) > 0.02:
		return false
	var side_height: float = TerrainShape.east_west_height(x, z)
	var north_height: float = TerrainShape.north_height(x, z)
	if east_west and north_height > side_height + 0.01:
		return false
	if not east_west and side_height >= north_height - 0.01:
		return false
	if absf(x) < 5.0 and z < TerrainShape.PLATEAU_NORTH_Z + 2.0:
		return false
	for offset: Vector2 in [Vector2(0.45, 0), Vector2(-0.45, 0), Vector2(0, 0.45), Vector2(0, -0.45)]:
		if absf(TerrainShape.mesh_height(x + offset.x, z + offset.y) - h) > 0.03:
			return false
	return not is_kept_clear(x, z)


# --- Trees -----------------------------------------------------------------

func _build_inner_trees(rng: RandomNumberGenerator) -> void:
	var eucalyptus: Array = []
	var limit: float = TerrainShape.PLAY_HALF - 3.0
	var z: float = -limit
	while z <= limit:
		var x: float = -limit
		while x <= limit:
			var p: Vector2 = Vector2(x, z) + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4))
			if absf(p.x) <= limit and absf(p.y) <= limit \
					and TerrainShape.mesh_height(p.x, p.y) > 0.4 and not is_kept_clear(p.x, p.y):
				eucalyptus.append(_tree_transform(rng, p))
				_add_trunk(eucalyptus.back(), 0.18, 9.0)
			x += EUCALYPTUS_SPACING
		z += EUCALYPTUS_SPACING
	_add(_named(_multimesh(eucalyptus_mesh(), eucalyptus, true), "Eucalyptus"))

	var jackfruits: Array = []
	for p: Vector2 in JACKFRUITS:
		jackfruits.append(_tree_transform(rng, p))
		_add_trunk(jackfruits.back(), 0.32, 3.0)
	_add(_named(_multimesh(_jackfruit_mesh(), jackfruits, true), "Jackfruits"))

	var coconuts: Array = []
	for p: Vector2 in COCONUTS:
		coconuts.append(_tree_transform(rng, p))
		_add_trunk(coconuts.back(), 0.22, 4.0)
	_add(_named(_multimesh(_coconut_mesh(), coconuts, true), "Coconuts"))

	var bananas: Array = []
	for p: Vector2 in BANANAS:
		bananas.append(_tree_transform(rng, p))
		_add_trunk(bananas.back(), 0.16, 2.2)
	_add(_named(_multimesh(_banana_mesh(), bananas, true), "Bananas"))


## A forest belt on the hills outside the map, leaving the railway cutting,
## the road and the trail open: round trees and eucalyptus on the near hills,
## pines (with some round trees) only on the far hills.
func _build_forest(rng: RandomNumberGenerator) -> void:
	var pines: Array = []
	var rounds: Array = []
	var eucalyptus: Array = []
	var play: float = TerrainShape.PLAY_HALF
	var z: float = -FOREST_REACH
	while z <= FOREST_REACH:
		var x: float = -FOREST_REACH
		while x <= FOREST_REACH:
			var p: Vector2 = Vector2(x, z) + Vector2(rng.randf_range(-3.5, 3.5), rng.randf_range(-3.5, 3.5))
			var kind: float = rng.randf()
			var outside: float = maxf(absf(p.x), absf(p.y)) - play
			var open: bool = (absf(p.y - TerrainShape.RAIL_Z) < 9.0 and absf(p.x) < TerrainShape.RAIL_TUNNEL_X + 4.0) \
					or (absf(p.y) > play and TerrainShape.distance_to_axis(p.x, p.y) < FOREST_AXIS_CLEAR)
			if outside > 3.0 and not open:
				var t: Transform3D = _tree_transform(rng, p)
				if outside >= PINE_START:
					if kind < 0.7:
						pines.append(t)
					else:
						rounds.append(t)
				elif kind < 0.75:
					rounds.append(t)
				else:
					eucalyptus.append(t)
			x += FOREST_SPACING
		z += FOREST_SPACING
	_add(_named(_multimesh(pine_mesh(), pines, false), "ForestPines"))
	_add(_named(_multimesh(forest_round_mesh(), rounds, false), "ForestRoundTrees"))
	_add(_named(_multimesh(eucalyptus_mesh(), eucalyptus, false), "ForestEucalyptus"))


func _tree_transform(rng: RandomNumberGenerator, p: Vector2) -> Transform3D:
	var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) \
			.scaled(Vector3.ONE * rng.randf_range(0.85, 1.15))
	return Transform3D(basis, Vector3(p.x, TerrainShape.mesh_height(p.x, p.y) - 0.1, p.y))


func _add_trunk(t: Transform3D, radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = t.origin + Vector3.UP * height * 0.5
	_trunks.add_child(collision)


## True where nothing may grow: near the road inside the map, or in a
## KEEP_CLEAR area.
static func is_kept_clear(x: float, z: float) -> bool:
	if absf(z) <= TerrainShape.PLAY_HALF and TerrainShape.distance_to_axis(x, z) < ROAD_CLEAR:
		return true
	for rect: Rect2 in KEEP_CLEAR:
		if rect.has_point(Vector2(x, z)):
			return true
	return false


# --- Rocks -----------------------------------------------------------------

func _build_rocks(rng: RandomNumberGenerator) -> void:
	var kit := MeshKit.new()
	var body := StaticBody3D.new()
	body.name = "Rocks"
	_add(body)
	for rock: Vector3 in ROCKS:
		var size: float = rock.z
		var center: Vector3 = Vector3(rock.x, TerrainShape.mesh_height(rock.x, rock.y) + size * 0.35, rock.y)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(
				Vector3(size * 0.9, size * 0.6, size * 0.75))
		var xform := Transform3D(basis, center)
		var before: int = kit.vertices.size()
		kit.ball(xform, VillagePalette.colour(VillagePalette.Swatch.TIN_ROOF),
				VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.1))
		var hull := ConvexPolygonShape3D.new()
		hull.points = kit.vertices.slice(before)
		var collision := CollisionShape3D.new()
		collision.shape = hull
		body.add_child(collision)
	var mesh := MeshInstance3D.new()
	mesh.name = "RockMesh"
	mesh.mesh = kit.commit(VillagePalette.solid_material())
	_add(mesh)


# --- Meshes ----------------------------------------------------------------

func _multimesh(mesh: Mesh, transforms: Array, shadows: bool) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i: int in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _named(node: Node, node_name: String) -> Node:
	node.name = node_name
	return node


## A small, rounded, flat-topped tea bush (about 0.9 m across, 0.55 m tall),
## 30 triangles: mid-green sides that lighten toward a fresh green top.
func _tea_mesh() -> Mesh:
	var kit := MeshKit.new()
	var sides: int = 6
	var rings: Array[Vector2] = [Vector2(0.34, -0.04), Vector2(0.46, 0.3), Vector2(0.4, 0.52)]
	var band_colours: Array[Color] = [
		VillagePalette.shade(VillagePalette.Swatch.TEA, 0.1),
		VillagePalette.shade(VillagePalette.Swatch.TEA, 0.24),
	]
	var top: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.08)
	var centre: Vector3 = Vector3(0, 0.55, 0)
	for i: int in sides:
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var d0: Vector3 = Vector3(cos(a0), 0, sin(a0))
		var d1: Vector3 = Vector3(cos(a1), 0, sin(a1))
		var out: Vector3 = (d0 + d1) * 0.5
		for r: int in 2:
			var lo: Vector2 = rings[r]
			var hi: Vector2 = rings[r + 1]
			kit.quad(d0 * lo.x + Vector3.UP * lo.y, d1 * lo.x + Vector3.UP * lo.y,
					d1 * hi.x + Vector3.UP * hi.y, d0 * hi.x + Vector3.UP * hi.y,
					band_colours[r], out + Vector3.UP * (0.6 * float(r)))
		var edge: Vector2 = rings[2]
		kit.tri(d0 * edge.x + Vector3.UP * edge.y, d1 * edge.x + Vector3.UP * edge.y,
				centre, top, Vector3.UP)
	return kit.commit(VillagePalette.solid_material())


## Tall, slim eucalyptus: a pale trunk and a narrow, airy grey-green crown.
static func eucalyptus_mesh() -> Mesh:
	var kit := MeshKit.new()
	var bark: Color = VillagePalette.shade(VillagePalette.Swatch.TRIM_WHITE, -0.42)
	kit.column(Transform3D.IDENTITY, 6, 0.17, 0.07, 12.5, bark)
	var leaf: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.16)
	var leaf_top: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.32)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.1, 2.0, 1.1)), Vector3(0, 10.6, 0)), leaf, leaf_top)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 1.6, 0.85)), Vector3(0.5, 12.6, 0.2)), leaf, leaf_top)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(0.75, 1.3, 0.75)), Vector3(-0.55, 8.9, -0.3)), leaf, leaf_top)
	return kit.commit(VillagePalette.solid_material())


## A round, dense jackfruit-like tree with a few fruits on the trunk.
func _jackfruit_mesh() -> Mesh:
	var kit := MeshKit.new()
	kit.column(Transform3D.IDENTITY, 6, 0.32, 0.24, 3.0, VillagePalette.colour(VillagePalette.Swatch.WOOD))
	var leaf: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.06)
	var leaf_top: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.24)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(2.5, 1.9, 2.5)), Vector3(0, 4.3, 0)), leaf, leaf_top)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 1.4, 1.6)), Vector3(1.3, 5.2, -0.6)), leaf, leaf_top)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.5, 1.3, 1.5)), Vector3(-1.2, 4.9, 0.9)), leaf, leaf_top)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.3, 1.1, 1.3)), Vector3(0.2, 6.0, 0.4)), leaf, leaf_top)
	var fruit: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.12)
	for k: int in 3:
		var angle: float = TAU * float(k) / 3.0 + 0.4
		var p: Vector3 = Vector3(cos(angle) * 0.36, 2.0 + 0.3 * float(k), sin(angle) * 0.36)
		kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(0.2, 0.3, 0.2)), p), fruit)
	return kit.commit(VillagePalette.solid_material())


## A cheaper round tree for the hills outside the map (no fruit, two balls).
static func forest_round_mesh() -> Mesh:
	var kit := MeshKit.new()
	kit.column(Transform3D.IDENTITY, 5, 0.32, 0.24, 3.0, VillagePalette.colour(VillagePalette.Swatch.WOOD))
	var leaf: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.06)
	var leaf_top: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.24)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(2.6, 2.0, 2.6)), Vector3(0, 4.4, 0)), leaf, leaf_top)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 1.4, 1.6)), Vector3(0.9, 5.7, -0.5)), leaf, leaf_top)
	return kit.commit(VillagePalette.solid_material())


## A coconut palm: a gently curved trunk, drooping fronds and a nut cluster.
func _coconut_mesh() -> Mesh:
	var kit := MeshKit.new()
	var bark: Color = VillagePalette.shade(VillagePalette.Swatch.WOOD, 0.25)
	var top: Vector3 = Vector3.ZERO
	var segments: int = 4
	var height: float = 8.5
	for s: int in segments:
		var t0: float = float(s) / float(segments)
		var t1: float = float(s + 1) / float(segments)
		var p0: Vector3 = Vector3(1.4 * t0 * t0, height * t0, 0)
		var p1: Vector3 = Vector3(1.4 * t1 * t1, height * t1, 0)
		var up: Vector3 = (p1 - p0).normalized()
		var basis := Basis(Vector3.UP.cross(up).normalized(), Vector3.UP.angle_to(up)) \
				if up.cross(Vector3.UP).length() > 0.001 else Basis.IDENTITY
		kit.column(Transform3D(basis, p0), 6, lerpf(0.21, 0.13, t0), lerpf(0.21, 0.13, t1),
				p0.distance_to(p1) + 0.05, bark.darkened(0.06 * float(s % 2)))
		top = p1
	var frond: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.06)
	var frond_dark: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.2)
	# Distance out, height change, half width along each frond.
	var profile: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.1), Vector3(1.2, 0.45, 0.5), Vector3(2.5, 0.1, 0.42),
		Vector3(3.6, -1.0, 0.0),
	]
	var count: int = 9
	for k: int in count:
		var angle: float = TAU * float(k) / float(count) + 0.3
		var dir: Vector3 = Vector3(cos(angle), 0, sin(angle))
		var side: Vector3 = Vector3(-dir.z, 0, dir.x)
		var droop: float = 0.8 if k % 2 == 0 else 1.25
		var colour: Color = frond if k % 3 != 0 else frond_dark
		for i: int in profile.size() - 1:
			var a: Vector3 = profile[i]
			var b: Vector3 = profile[i + 1]
			var pa: Vector3 = top + dir * a.x + Vector3.UP * a.y * (droop if a.y < 0.0 else 1.0)
			var pb: Vector3 = top + dir * b.x + Vector3.UP * b.y * (droop if b.y < 0.0 else 1.0)
			for face: Vector3 in [Vector3.UP, Vector3.DOWN]:
				if b.z > 0.0:
					kit.quad(pa + side * a.z, pb + side * b.z, pb - side * b.z, pa - side * a.z,
							colour, face)
				else:
					kit.tri(pa + side * a.z, pb, pa - side * a.z, colour, face)
	var nut: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.3)
	for k: int in 4:
		var angle: float = TAU * float(k) / 4.0
		var p: Vector3 = top + Vector3(cos(angle) * 0.3, -0.35, sin(angle) * 0.3)
		kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.2), p), nut)
	return kit.commit(VillagePalette.solid_material())


## A banana plant: a short green stem and big arching paddle leaves.
func _banana_mesh() -> Mesh:
	var kit := MeshKit.new()
	var stem: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.18)
	kit.column(Transform3D.IDENTITY, 6, 0.17, 0.11, 2.3, stem)
	var leaf: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.12)
	var leaf_dark: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.04)
	var top: Vector3 = Vector3(0, 2.25, 0)
	var count: int = 7
	for k: int in count:
		var angle: float = TAU * float(k) / float(count)
		var dir: Vector3 = Vector3(cos(angle), 0, sin(angle))
		var side: Vector3 = Vector3(-dir.z, 0, dir.x)
		var reach: float = 1.7 if k % 2 == 0 else 2.1
		var lift: float = 1.0 if k == 0 else 0.55
		var mid: Vector3 = top + dir * reach * 0.5 + Vector3.UP * lift
		var tip: Vector3 = top + dir * reach + Vector3.UP * (lift - 0.75)
		var colour: Color = leaf if k % 2 == 0 else leaf_dark
		for face: Vector3 in [Vector3.UP, Vector3.DOWN]:
			kit.quad(top + side * 0.06, mid + side * 0.42, mid - side * 0.42, top - side * 0.06,
					colour, face)
			kit.tri(mid + side * 0.42, tip, mid - side * 0.42, colour, face)
	return kit.commit(VillagePalette.solid_material())


## A cone pine, for the far hills only.
static func pine_mesh() -> Mesh:
	var kit := MeshKit.new()
	kit.column(Transform3D.IDENTITY, 5, 0.25, 0.18, 2.5, VillagePalette.colour(VillagePalette.Swatch.WOOD))
	var needles: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, -0.1)
	kit.column(Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 0)), 6, 2.2, 0.0, 4.5, needles)
	kit.column(Transform3D(Basis.IDENTITY, Vector3(0, 4.8, 0)), 6, 1.5, 0.0, 3.8,
			VillagePalette.shade(VillagePalette.Swatch.TEA, 0.0))
	return kit.commit(VillagePalette.solid_material())
