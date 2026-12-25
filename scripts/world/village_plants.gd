@tool
class_name VillagePlants
extends Node3D
## Tea bushes, trees and boulders, placed from TerrainShape with a fixed seed
## (the same every run). Repeated plants are MultiMeshes:
## - tea bushes (flat-topped, like plucked tea) on every flat terrace tread,
##   in 30 m tiles so tiles out of view are culled; no collision (the player
##   wades through them, like real tea rows) and no shadows;
## - silver oaks (the tall shade trees of tea estates) on the terraces, round
##   trees and palms near the houses, and a forest belt outside the map.
## Trees inside the map get trunk collision; boulders get convex collision.

const SEED: int = 4711
## Close enough that neighbouring bushes merge into a hedge along each tread.
const TEA_SPACING: float = 0.9
const TEA_TILE: float = 30.0
const TEA_VISIBLE_RANGE: float = 110.0
const OAK_SPACING: float = 11.0
const FOREST_SPACING: float = 9.0
const FOREST_REACH: float = 130.0

## Round trees and palms near the houses and shops (x, z).
const ROUND_TREES: Array[Vector2] = [
	Vector2(-19, 40), Vector2(18, 38), Vector2(-20, -12), Vector2(20, -10),
	Vector2(-28, 5), Vector2(28, 6), Vector2(-14, 4), Vector2(-28, 27),
]
const PALMS: Array[Vector2] = [
	Vector2(-6, 40), Vector2(6, 42), Vector2(-17, 26), Vector2(26, 27),
	Vector2(8, -12), Vector2(-26, -16),
]
## Boulders: x, z, size (all 1.2 m tall or lower).
const ROCKS: Array[Vector3] = [
	Vector3(-6, -38, 1.0), Vector3(7, -46, 0.8), Vector3(-30, 44, 1.1),
	Vector3(26, 42, 0.9), Vector3(-8, -16, 0.7), Vector3(30, -2, 0.8),
]

## Areas kept free of trees and tea: Rect2(x, z, width along x, depth along z).
const KEEP_CLEAR: Array[Rect2] = [
	Rect2(-4.5, -60, 9, 120),      # road and trail
	Rect2(-14, 6, 13, 15),         # cafe and its veranda
	Rect2(2, 9, 10, 11),           # kade
	Rect2(-19, 27, 14, 12), Rect2(6, 25, 14, 12),     # houses by the spawn
	Rect2(-20, -12, 14, 12), Rect2(6, -10, 14, 12),   # houses by the railway
	Rect2(-29, 9, 12, 16), Rect2(16, 9, 12, 16),      # houses behind the shops
	Rect2(-26, 21, 52, 4),         # cross lane
	Rect2(-12, -60, 24, 8),        # trail gate
	Rect2(-60, -30, 120, 12),      # railway
]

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

func _build_tea(rng: RandomNumberGenerator) -> void:
	var tiles: Dictionary = {}
	var limit: float = TerrainShape.PLAY_HALF - 1.0
	var z: float = -limit
	while z <= limit:
		var x: float = -limit
		while x <= limit:
			var px: float = x + rng.randf_range(-0.08, 0.08)
			if _is_tea_spot(px, z):
				var key: Vector2i = Vector2i(int(floor(px / TEA_TILE)), int(floor(z / TEA_TILE)))
				if not tiles.has(key):
					tiles[key] = []
				var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) \
						.scaled(Vector3.ONE * rng.randf_range(0.85, 1.1))
				(tiles[key] as Array).append(
						Transform3D(basis, Vector3(px, TerrainShape.mesh_height(px, z), z)))
			x += TEA_SPACING
		z += TEA_SPACING
	var bush: Mesh = _tea_mesh()
	for key: Vector2i in tiles:
		var instance: MultiMeshInstance3D = _multimesh(bush, tiles[key], false)
		instance.name = "Tea_%d_%d" % [key.x, key.y]
		instance.visibility_range_end = TEA_VISIBLE_RANGE
		_add(instance)


## Flat terrace tread, off the plateau, away from the trail and the gate.
func _is_tea_spot(x: float, z: float) -> bool:
	var h: float = TerrainShape.mesh_height(x, z)
	if h < 0.4:
		return false
	if absf(x) < 5.0 and z < TerrainShape.PLATEAU_NORTH_Z + 2.0:
		return false
	for offset: Vector2 in [Vector2(0.65, 0), Vector2(-0.65, 0), Vector2(0, 0.65), Vector2(0, -0.65)]:
		if absf(TerrainShape.mesh_height(x + offset.x, z + offset.y) - h) > 0.03:
			return false
	return not _is_kept_clear(x, z)


# --- Trees -----------------------------------------------------------------

func _build_inner_trees(rng: RandomNumberGenerator) -> void:
	var oaks: Array = []
	var limit: float = TerrainShape.PLAY_HALF - 3.0
	var z: float = -limit
	while z <= limit:
		var x: float = -limit
		while x <= limit:
			var p: Vector2 = Vector2(x, z) + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
			if absf(p.x) <= limit and absf(p.y) <= limit \
					and TerrainShape.mesh_height(p.x, p.y) > 0.4 and not _is_kept_clear(p.x, p.y):
				oaks.append(_tree_transform(rng, p))
				_add_trunk(oaks.back(), 0.22, 7.0)
			x += OAK_SPACING
		z += OAK_SPACING
	_add(_named(_multimesh(_silver_oak_mesh(), oaks, true), "SilverOaks"))

	var rounds: Array = []
	for p: Vector2 in ROUND_TREES:
		rounds.append(_tree_transform(rng, p))
		_add_trunk(rounds.back(), 0.32, 3.0)
	_add(_named(_multimesh(_round_tree_mesh(), rounds, true), "RoundTrees"))

	var palms: Array = []
	for p: Vector2 in PALMS:
		palms.append(_tree_transform(rng, p))
		_add_trunk(palms.back(), 0.2, 7.5)
	_add(_named(_multimesh(_palm_mesh(), palms, true), "Palms"))


## A forest belt on the hills outside the map, leaving the railway cutting,
## the road and the trail open.
func _build_forest(rng: RandomNumberGenerator) -> void:
	var pines: Array = []
	var rounds: Array = []
	var play: float = TerrainShape.PLAY_HALF
	var z: float = -FOREST_REACH
	while z <= FOREST_REACH:
		var x: float = -FOREST_REACH
		while x <= FOREST_REACH:
			var p: Vector2 = Vector2(x, z) + Vector2(rng.randf_range(-3.5, 3.5), rng.randf_range(-3.5, 3.5))
			var outside: float = maxf(absf(p.x), absf(p.y)) - play
			var open: bool = (absf(p.y - TerrainShape.RAIL_Z) < 9.0 and absf(p.x) < TerrainShape.RAIL_TUNNEL_X + 4.0) \
					or (absf(p.x) < 12.0 and absf(p.y) > play)
			if outside > 3.0 and not open:
				var t: Transform3D = _tree_transform(rng, p)
				if rng.randf() < 0.65:
					pines.append(t)
				else:
					rounds.append(t)
			x += FOREST_SPACING
		z += FOREST_SPACING
	var pine_instance: MultiMeshInstance3D = _multimesh(_pine_mesh(), pines, false)
	_add(_named(pine_instance, "ForestPines"))
	var round_instance: MultiMeshInstance3D = _multimesh(_round_tree_mesh(), rounds, false)
	_add(_named(round_instance, "ForestRoundTrees"))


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


func _is_kept_clear(x: float, z: float) -> bool:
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


## Flat-topped tea bush, 18 triangles.
func _tea_mesh() -> Mesh:
	var kit := MeshKit.new()
	kit.column(Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0)), 6, 0.62, 0.5, 0.85,
			VillagePalette.shade(VillagePalette.Swatch.TEA, -0.1),
			VillagePalette.shade(VillagePalette.Swatch.TEA, 0.06))
	return kit.commit(VillagePalette.solid_material())


func _silver_oak_mesh() -> Mesh:
	var kit := MeshKit.new()
	var trunk: Color = VillagePalette.shade(VillagePalette.Swatch.WOOD, 0.1)
	kit.column(Transform3D.IDENTITY, 5, 0.2, 0.1, 7.5, trunk)
	var leaf: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.25)
	var leaf_top: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.05)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.4, 2.4, 1.4)), Vector3(0, 6.4, 0)), leaf, leaf_top)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 1.6, 1.0)), Vector3(0.3, 8.6, 0.2)), leaf, leaf_top)
	return kit.commit(VillagePalette.solid_material())


func _round_tree_mesh() -> Mesh:
	var kit := MeshKit.new()
	kit.column(Transform3D.IDENTITY, 5, 0.3, 0.22, 3.2, VillagePalette.colour(VillagePalette.Swatch.WOOD))
	var leaf: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, -0.1)
	var leaf_top: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.15)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(2.6, 2.0, 2.6)), Vector3(0, 4.6, 0)), leaf, leaf_top)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 1.4, 1.6)), Vector3(0.9, 5.9, -0.5)), leaf, leaf_top)
	return kit.commit(VillagePalette.solid_material())


func _pine_mesh() -> Mesh:
	var kit := MeshKit.new()
	kit.column(Transform3D.IDENTITY, 5, 0.25, 0.18, 2.5, VillagePalette.colour(VillagePalette.Swatch.WOOD))
	var needles: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, -0.2)
	kit.column(Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 0)), 6, 2.2, 0.0, 4.5, needles)
	kit.column(Transform3D(Basis.IDENTITY, Vector3(0, 4.8, 0)), 6, 1.5, 0.0, 3.8,
			VillagePalette.shade(VillagePalette.Swatch.TEA, -0.1))
	return kit.commit(VillagePalette.solid_material())


func _palm_mesh() -> Mesh:
	var kit := MeshKit.new()
	var lean := Basis(Vector3.BACK, 0.08)
	kit.column(Transform3D(lean, Vector3.ZERO), 6, 0.2, 0.14, 7.5,
			VillagePalette.shade(VillagePalette.Swatch.WOOD, 0.2))
	var top: Vector3 = lean * Vector3(0, 7.5, 0)
	var frond: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.1)
	for k: int in 7:
		var angle: float = TAU * float(k) / 7.0
		var dir: Vector3 = Vector3(cos(angle), 0, sin(angle))
		var side: Vector3 = Vector3(-dir.z, 0, dir.x) * 0.35
		var tip: Vector3 = top + dir * 3.0 + Vector3.DOWN * 1.2
		var mid: Vector3 = top + dir * 1.5 + Vector3.UP * 0.25
		for up: Vector3 in [Vector3.UP, Vector3.DOWN]:
			kit.tri(top, mid + side, mid - side, frond, up)
			kit.tri(mid + side, tip, mid - side, frond, up)
	return kit.commit(VillagePalette.solid_material())
