@tool
class_name VillageTerrain
extends StaticBody3D
## Builds the village ground from TerrainShape when it enters the tree:
## - a fine mesh (1.5 m cells) inside the playable square and a coarse one
##   (6 m cells) outside it, stitched without cracks, as one draw call;
## - one collision shape made from exactly the same triangles, so feet and
##   ground always match;
## - the road and the red-earth paths as thin strips just above the ground
##   (no collision, so they add no ledges).
## Generated nodes have no owner, so they are never saved into the scene.

## Strips float this high above the ground (enough to avoid flicker).
const PATH_LIFT: float = 0.02
const LANE_LIFT: float = 0.03
const OUTSIDE_LIFT: float = 0.3
## Faces steeper than this (normal.y below it) are bare terrace banks.
const BANK_NORMAL_Y: float = 0.93

## The tarmac road from the south edge to the railway crossing.
const ROAD: Array[Vector2] = [Vector2(0, 148), Vector2(0, -22)]
## The red-earth trail from the crossing up to the gate and on into the hills.
const TRAIL: Array[Vector2] = [
	Vector2(0, -22), Vector2(0, -60), Vector2(0, -76), Vector2(6, -96),
	Vector2(2, -120), Vector2(-6, -146),
]
const TRAIL_WIDTH: float = 2.5
## Red-earth lanes from the road to the houses (2 m wide).
const LANES: Array = [
	[Vector2(-2.5, 33), Vector2(-8.4, 33)],
	[Vector2(2.5, 31), Vector2(8.4, 31)],
	[Vector2(-2.5, -6), Vector2(-9.4, -6)],
	[Vector2(2.5, -4), Vector2(9.4, -4)],
	[Vector2(-2.5, 23), Vector2(-23, 23), Vector2(-23, 19.6)],
	[Vector2(2.5, 23), Vector2(22, 23), Vector2(22, 19.6)],
]
const LANE_WIDTH: float = 2.0

var _generated: Array[Node] = []


func _ready() -> void:
	build()


## Rebuilds everything (safe to call again).
func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()

	var ground := MeshKit.new()
	_build_inner(ground)
	_build_outer(ground)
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
	_add_strip(paths, ROAD, TerrainShape.ROAD_HALF * 2.0, VillagePalette.Swatch.ROAD, PATH_LIFT)
	_add_strip(paths, TRAIL, TRAIL_WIDTH, VillagePalette.Swatch.RED_EARTH, LANE_LIFT)
	for lane: Array in LANES:
		_add_strip(paths, lane, LANE_WIDTH, VillagePalette.Swatch.RED_EARTH, LANE_LIFT)
	var paths_mesh := MeshInstance3D.new()
	paths_mesh.name = "PathsMesh"
	paths_mesh.mesh = paths.commit(VillagePalette.solid_material())
	paths_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(paths_mesh)


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)


func _build_inner(kit: MeshKit) -> void:
	var half: float = TerrainShape.PLAY_HALF
	var cell: float = TerrainShape.CELL
	var n: int = int(round(2.0 * half / cell))
	var points: Array[Vector3] = []
	points.resize((n + 1) * (n + 1))
	for j: int in n + 1:
		for i: int in n + 1:
			var x: float = -half + float(i) * cell
			var z: float = -half + float(j) * cell
			points[j * (n + 1) + i] = Vector3(x, TerrainShape.height(x, z), z)
	for j: int in n:
		for i: int in n:
			var p00: Vector3 = points[j * (n + 1) + i]
			var p10: Vector3 = points[j * (n + 1) + i + 1]
			var p01: Vector3 = points[(j + 1) * (n + 1) + i]
			var p11: Vector3 = points[(j + 1) * (n + 1) + i + 1]
			# Same split as TerrainShape.mesh_height().
			_ground_tri(kit, p00, p10, p11, true)
			_ground_tri(kit, p00, p11, p01, true)


func _build_outer(kit: MeshKit) -> void:
	var half: float = TerrainShape.OUTER_HALF
	var cell: float = TerrainShape.OUTER_CELL
	var play: float = TerrainShape.PLAY_HALF
	var n: int = int(round(2.0 * half / cell))
	for j: int in n:
		for i: int in n:
			var x0: float = -half + float(i) * cell
			var z0: float = -half + float(j) * cell
			var x1: float = x0 + cell
			var z1: float = z0 + cell
			if x0 >= -play and x1 <= play and z0 >= -play and z1 <= play:
				continue
			var a: Vector3 = _point(x0, z0)
			var b: Vector3 = _point(x1, z0)
			var c: Vector3 = _point(x1, z1)
			var d: Vector3 = _point(x0, z1)
			var along_z: bool = z0 >= -play and z1 <= play
			var along_x: bool = x0 >= -play and x1 <= play
			if along_z and is_equal_approx(x0, play):
				_stitch(kit, _edge(x0, z0, x0, z1), b, c)
			elif along_z and is_equal_approx(x1, -play):
				_stitch(kit, _edge(x1, z0, x1, z1), a, d)
			elif along_x and is_equal_approx(z0, play):
				_stitch(kit, _edge(x0, z0, x1, z0), d, c)
			elif along_x and is_equal_approx(z1, -play):
				_stitch(kit, _edge(x0, z1, x1, z1), a, b)
			else:
				_ground_tri(kit, a, b, c, false)
				_ground_tri(kit, a, c, d, false)


## Fine points along an outer cell's edge that touches the playable square.
func _edge(x0: float, z0: float, x1: float, z1: float) -> Array[Vector3]:
	var steps: int = int(round(TerrainShape.OUTER_CELL / TerrainShape.CELL))
	var result: Array[Vector3] = []
	for k: int in steps + 1:
		var t: float = float(k) / float(steps)
		result.append(_point(lerpf(x0, x1, t), lerpf(z0, z1, t)))
	return result


## Fills a coarse cell whose one edge has fine points: a fan from each far
## corner, so the shared edge has exactly the fine mesh's vertices (no cracks).
## edge[0] is next to far_a, the last edge point next to far_b.
func _stitch(kit: MeshKit, edge: Array[Vector3], far_a: Vector3, far_b: Vector3) -> void:
	var last: int = edge.size() - 1
	var middle: int = last / 2
	for k: int in middle:
		_ground_tri(kit, far_a, edge[k], edge[k + 1], false)
	_ground_tri(kit, far_a, edge[middle], far_b, false)
	for k: int in range(middle, last):
		_ground_tri(kit, far_b, edge[k], edge[k + 1], false)


func _point(x: float, z: float) -> Vector3:
	return Vector3(x, TerrainShape.height(x, z), z)


func _ground_tri(kit: MeshKit, a: Vector3, b: Vector3, c: Vector3, inside: bool) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	if normal.y < 0.0:
		normal = -normal
	var center: Vector3 = (a + b + c) / 3.0
	kit.tri(a, b, c, _ground_colour(center, normal, inside), Vector3.UP)


func _ground_colour(center: Vector3, normal: Vector3, inside: bool) -> Color:
	# A small hash per face gives the faceted low-poly look.
	var hash_value: float = fposmod(sin(center.x * 12.9898 + center.z * 78.233) * 43758.5453, 1.0)
	var jitter: float = (hash_value - 0.5) * 0.08
	if inside:
		if normal.y < BANK_NORMAL_Y:
			return VillagePalette.shade(VillagePalette.Swatch.RED_EARTH, -0.15 + jitter)
		if center.y < 0.05:
			return VillagePalette.shade(VillagePalette.Swatch.GRASS, jitter)
		return VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.2 + jitter)
	if normal.y < 0.8:
		return VillagePalette.shade(VillagePalette.Swatch.TEA, jitter)
	if center.y > 14.0:
		return VillagePalette.shade(VillagePalette.Swatch.TEA, 0.08 + jitter)
	return VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.15 + jitter)


## A flat strip along a polyline, following the drawn ground. Each segment is
## extended by half the width at both ends so corners are covered.
func _add_strip(kit: MeshKit, line: Array, width: float,
		swatch: VillagePalette.Swatch, lift: float) -> void:
	var half_width: float = width * 0.5
	for s: int in line.size() - 1:
		var from: Vector2 = line[s]
		var to: Vector2 = line[s + 1]
		var direction: Vector2 = (to - from).normalized()
		from -= direction * half_width
		to += direction * half_width
		var side: Vector2 = Vector2(-direction.y, direction.x) * half_width
		var steps: int = maxi(1, int(ceil(from.distance_to(to) / 0.75)))
		var prev_left: Vector3 = _strip_point(from + side, lift)
		var prev_right: Vector3 = _strip_point(from - side, lift)
		for k: int in range(1, steps + 1):
			var p: Vector2 = from.lerp(to, float(k) / float(steps))
			var left: Vector3 = _strip_point(p + side, lift)
			var right: Vector3 = _strip_point(p - side, lift)
			var hash_value: float = fposmod(float(k * 7 + s * 13) * 0.618, 1.0)
			var color: Color = VillagePalette.shade(swatch, (hash_value - 0.5) * 0.06)
			kit.quad(prev_left, left, right, prev_right, color, Vector3.UP)
			prev_left = left
			prev_right = right


func _strip_point(p: Vector2, lift: float) -> Vector3:
	var extra: float = 0.0 if TerrainShape.is_inside_play(p.x, p.y) else OUTSIDE_LIFT
	return Vector3(p.x, TerrainShape.mesh_height(p.x, p.y) + lift + extra, p.y)
