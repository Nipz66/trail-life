@tool
class_name TrailTerrain
extends StaticBody3D
## Builds a trail map's ground from its TrailShape when it enters the tree:
## - the 2.5 m mesh inside the playable square and 20 m cells of outer hills
##   around it, stitched without cracks, as one draw call;
## - one collision shape from exactly the same triangles;
## - the laterite path as a strip just above the ground (no collision), from a
##   few metres behind the start into the campsite pad, and the campsite pad.
## Generated nodes have no owner, so they are never saved into the scene.

const PATH_LIFT: float = 0.04
const PAD_LIFT: float = 0.03
## Faces steeper than this (normal.y below it) are drawn as bare earth.
const STEEP_NORMAL_Y: float = 0.82
const CAMPSITE_PAD_RADIUS: float = 7.5
## The strip starts this far behind the start (under the return sign).
const PATH_BEHIND_START: float = 6.0

@export var trail: TrailData = null

var _generated: Array[Node] = []
## Zone kind at each node of the shape's 10 m grid (for the grass colour).
var _zone_kinds: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
	build()


func get_shape() -> TrailShape:
	return TrailShape.for_trail(trail) if trail != null else null


func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()
	var shape: TrailShape = get_shape()
	if shape == null:
		push_warning("TrailTerrain: no trail set.")
		return

	_zone_kinds.clear()
	var n: int = TrailShape.COARSE_CELLS + 1
	for j: int in n:
		for i: int in n:
			var zone: TrailZone = shape.zone_near(-TrailShape.HALF + float(i) * TrailShape.COARSE,
					-TrailShape.HALF + float(j) * TrailShape.COARSE)
			_zone_kinds.append(zone.kind if zone != null else TrailZone.Kind.CAMP)
	var ground := MeshKit.new()
	_build_inner(ground, shape)
	_build_outer(ground, shape)
	var ground_mesh := MeshInstance3D.new()
	ground_mesh.name = "GroundMesh"
	ground_mesh.mesh = ground.commit(VillagePalette.solid_material())
	ground_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(ground_mesh)
	var collision := CollisionShape3D.new()
	collision.name = "GroundCollision"
	collision.shape = ground.to_concave_shape()
	_add(collision)

	var paths := MeshKit.new()
	var noise := FastNoiseLite.new()
	noise.seed = 37
	noise.frequency = 0.35
	var line: Array[Vector2] = []
	var start: Vector2 = shape.path.position_at(0.0)
	var back: Vector2 = -shape.path.tangent_at(0.0)
	var behind: float = PATH_BEHIND_START
	while behind > 0.0:
		line.append(start + back * behind)
		behind -= 1.0
	for p: Vector2 in shape.path.points:
		line.append(p)
	var end: Vector2 = shape.path.position_at(shape.path.length)
	line.append(end + shape.path.tangent_at(shape.path.length) * 2.0)
	var lift_point: Callable = func(p: Vector2) -> Vector3:
		return Vector3(p.x, shape.height(p.x, p.y) + PATH_LIFT, p.y)
	VillageTerrain.add_ribbon(paths, line, trail.path_width, VillagePalette.Swatch.RED_EARTH,
			noise, 0.14, 0.09, 50.0, lift_point)
	_add_pad(paths, shape, shape.campsite_centre(), CAMPSITE_PAD_RADIUS)
	var paths_mesh := MeshInstance3D.new()
	paths_mesh.name = "PathMesh"
	paths_mesh.mesh = paths.commit(VillagePalette.solid_material())
	paths_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(paths_mesh)


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)


func _build_inner(kit: MeshKit, shape: TrailShape) -> void:
	var n: int = TrailShape.CELLS
	for j: int in n:
		for i: int in n:
			var p00: Vector3 = shape.grid_point(i, j)
			var p10: Vector3 = shape.grid_point(i + 1, j)
			var p01: Vector3 = shape.grid_point(i, j + 1)
			var p11: Vector3 = shape.grid_point(i + 1, j + 1)
			# Same split as TrailShape.height().
			_ground_tri(kit, p00, p10, p11, true)
			_ground_tri(kit, p00, p11, p01, true)


func _build_outer(kit: MeshKit, shape: TrailShape) -> void:
	var half: float = TrailShape.OUTER_HALF
	var cell: float = TrailShape.OUTER_CELL
	var play: float = TrailShape.HALF
	var n: int = int(round(2.0 * half / cell))
	for j: int in n:
		for i: int in n:
			var x0: float = -half + float(i) * cell
			var z0: float = -half + float(j) * cell
			var x1: float = x0 + cell
			var z1: float = z0 + cell
			if x0 >= -play and x1 <= play and z0 >= -play and z1 <= play:
				continue
			var a: Vector3 = _outer_point(shape, x0, z0)
			var b: Vector3 = _outer_point(shape, x1, z0)
			var c: Vector3 = _outer_point(shape, x1, z1)
			var d: Vector3 = _outer_point(shape, x0, z1)
			var along_z: bool = z0 >= -play and z1 <= play
			var along_x: bool = x0 >= -play and x1 <= play
			if along_z and is_equal_approx(x0, play):
				_stitch(kit, _edge(shape, x0, z0, x0, z1), b, c)
			elif along_z and is_equal_approx(x1, -play):
				_stitch(kit, _edge(shape, x1, z0, x1, z1), a, d)
			elif along_x and is_equal_approx(z0, play):
				_stitch(kit, _edge(shape, x0, z0, x1, z0), d, c)
			elif along_x and is_equal_approx(z1, -play):
				_stitch(kit, _edge(shape, x0, z1, x1, z1), a, b)
			else:
				_ground_tri(kit, a, b, c, false)
				_ground_tri(kit, a, c, d, false)


func _outer_point(shape: TrailShape, x: float, z: float) -> Vector3:
	return Vector3(x, shape.outer_height(x, z), z)


## Fine points along an outer cell's edge that touches the playable square.
func _edge(shape: TrailShape, x0: float, z0: float, x1: float, z1: float) -> Array[Vector3]:
	var steps: int = int(round(TrailShape.OUTER_CELL / TrailShape.CELL))
	var result: Array[Vector3] = []
	for k: int in steps + 1:
		var t: float = float(k) / float(steps)
		result.append(_outer_point(shape, lerpf(x0, x1, t), lerpf(z0, z1, t)))
	return result


## Fills a coarse cell whose one edge has fine points: a fan from each far
## corner, so the shared edge has exactly the fine mesh's vertices.
## edge[0] is next to far_a, the last edge point next to far_b.
func _stitch(kit: MeshKit, edge: Array[Vector3], far_a: Vector3, far_b: Vector3) -> void:
	var last: int = edge.size() - 1
	var middle: int = last / 2
	for k: int in middle:
		_ground_tri(kit, far_a, edge[k], edge[k + 1], false)
	_ground_tri(kit, far_a, edge[middle], far_b, false)
	for k: int in range(middle, last):
		_ground_tri(kit, far_b, edge[k], edge[k + 1], false)


func _ground_tri(kit: MeshKit, a: Vector3, b: Vector3, c: Vector3, inside: bool) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	if normal.y < 0.0:
		normal = -normal
	var center: Vector3 = (a + b + c) / 3.0
	var hash_value: float = fposmod(sin(center.x * 12.9898 + center.z * 78.233) * 43758.5453, 1.0)
	var jitter: float = (hash_value - 0.5) * 0.08
	var colour: Color
	if inside and normal.y < STEEP_NORMAL_Y:
		colour = VillagePalette.shade(VillagePalette.Swatch.RED_EARTH, -0.15 + jitter)
	elif not inside and normal.y < 0.8:
		colour = VillagePalette.shade(VillagePalette.Swatch.TEA, jitter)
	else:
		colour = _ground_colour(center, jitter)
	kit.tri(a, b, c, colour, Vector3.UP)


## Grass by zone (8B2): a dark leafy floor in the forest, mossy by the
## stream, fresh in the tea, pale and dry on the windy ridge.
func _ground_colour(center: Vector3, jitter: float) -> Color:
	var kind: int = TrailZone.Kind.CAMP
	if not _zone_kinds.is_empty():
		var n: int = TrailShape.COARSE_CELLS + 1
		var i: int = clampi(int(round((center.x + TrailShape.HALF) / TrailShape.COARSE)), 0, TrailShape.COARSE_CELLS)
		var j: int = clampi(int(round((center.z + TrailShape.HALF) / TrailShape.COARSE)), 0, TrailShape.COARSE_CELLS)
		kind = _zone_kinds[j * n + i]
	match kind:
		TrailZone.Kind.FOREST:
			return VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.3 + jitter)
		TrailZone.Kind.STREAM:
			return VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.22 + jitter)
		TrailZone.Kind.TEA:
			return VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.1 + jitter)
		TrailZone.Kind.RIDGE:
			return VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.06 + jitter)
	return VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.16 + jitter)


## A flat octagon of trodden earth (the campsite pad lies on level ground).
func _add_pad(kit: MeshKit, shape: TrailShape, centre: Vector2, radius: float) -> void:
	var colour: Color = VillagePalette.shade(VillagePalette.Swatch.RED_EARTH, 0.06)
	var mid: Vector3 = shape.ground(centre) + Vector3.UP * PAD_LIFT
	var sides: int = 10
	for k: int in sides:
		var a0: float = TAU * float(k) / float(sides)
		var a1: float = TAU * float(k + 1) / float(sides)
		var p0: Vector2 = centre + Vector2(cos(a0), sin(a0)) * radius
		var p1: Vector2 = centre + Vector2(cos(a1), sin(a1)) * radius
		kit.tri(mid, Vector3(p0.x, shape.height(p0.x, p0.y) + PAD_LIFT, p0.y),
				Vector3(p1.x, shape.height(p1.x, p1.y) + PAD_LIFT, p1.y), colour, Vector3.UP)
