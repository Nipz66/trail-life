@tool
class_name VillageTerrain
extends StaticBody3D
## Builds the village ground from TerrainShape when it enters the tree:
## - a fine mesh (1.5 m cells) inside the playable square and a coarse one
##   (6 m cells) outside it, stitched without cracks, as one draw call;
## - one collision shape made from exactly the same triangles, so feet and
##   ground always match;
## - the tarmac road and the laterite trail along TerrainShape's bending
##   axis, and laterite lanes to every house, the cafe and the kade, as thin
##   strips just above the ground (no collision, so they add no ledges).
## Lanes are smooth curves with slightly uneven edges and patchy colour. Each
## starts at the middle of the road, under the tarmac (so it joins without a
## square end or a gap), and ends under its building's veranda floor.
## Generated nodes have no owner, so they are never saved into the scene.

## Strips float this high above the ground (enough to avoid flicker). The
## road is on top, so lanes and the trail can run under its edges.
const LANE_LIFT: float = 0.02
const ROAD_LIFT: float = 0.035
const OUTSIDE_LIFT: float = 0.3
## Faces steeper than this (normal.y below it) are bare terrace banks.
const BANK_NORMAL_Y: float = 0.93

const TRAIL_WIDTH: float = 2.5
## Laterite lanes: the building they lead to (a node path in the village; its
## VillageBuilding is the node itself or its "Building" child), the width,
## and the curve's points after the start on the road axis. The last point
## lies under the building's veranda.
const LANES: Array[Dictionary] = [
	{"to": "House1", "width": 2.0,
		"points": [Vector2(-3.8, 33.6), Vector2(-6.4, 32.5), Vector2(-8.9, 33.0)]},
	{"to": "House2", "width": 2.0,
		"points": [Vector2(3.8, 30.4), Vector2(6.3, 31.6), Vector2(9.3, 31.0)]},
	{"to": "House3", "width": 2.0,
		"points": [Vector2(-3.6, -5.2), Vector2(-6.5, -6.6), Vector2(-9.8, -6.0)]},
	{"to": "House4", "width": 2.0,
		"points": [Vector2(4.6, -3.4), Vector2(7.0, -4.5), Vector2(9.8, -4.0)]},
	{"to": "House5", "width": 2.0,
		"points": [Vector2(-6.0, 23.3), Vector2(-12.0, 22.5), Vector2(-18.0, 23.3),
			Vector2(-21.6, 22.6), Vector2(-23.0, 20.8), Vector2(-23.0, 19.0)]},
	{"to": "House6", "width": 2.0,
		"points": [Vector2(6.0, 22.7), Vector2(12.0, 23.5), Vector2(17.0, 22.7),
			Vector2(20.6, 22.8), Vector2(22.0, 21.0), Vector2(22.0, 19.2)]},
	{"to": "Cafe", "width": 2.6,
		"points": [Vector2(-1.8, 14.4), Vector2(-3.7, 14.0)]},
	{"to": "Kade", "width": 2.4,
		"points": [Vector2(1.8, 14.2), Vector2(3.9, 14.5)]},
]
## How much lane edges wander (fraction of the half width) and how much the
## laterite colour varies between patches.
const LANE_WOBBLE: float = 0.16
const LANE_COLOUR_SPREAD: float = 0.09
const LANE_STEP: float = 0.6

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
	var noise := FastNoiseLite.new()
	noise.seed = 31
	noise.frequency = 0.35
	var road: Array[Vector2] = TerrainShape.road_line()
	# Run the road a little past the crossing so it meets the planks.
	road.append(Vector2(0.0, TerrainShape.ROAD_NORTH_Z - 1.5))
	add_ribbon(paths, road, TerrainShape.ROAD_HALF * 2.0, VillagePalette.Swatch.ROAD,
			noise, 0.0, 0.035, 0.0, _strip_point.bind(ROAD_LIFT))
	add_ribbon(paths, TerrainShape.trail_line(), TRAIL_WIDTH, VillagePalette.Swatch.RED_EARTH,
			noise, LANE_WOBBLE * 0.6, LANE_COLOUR_SPREAD, 50.0, _strip_point.bind(LANE_LIFT))
	for index: int in LANES.size():
		add_ribbon(paths, smooth_line(lane_points(LANES[index]), LANE_STEP),
				float(LANES[index]["width"]), VillagePalette.Swatch.RED_EARTH,
				noise, LANE_WOBBLE, LANE_COLOUR_SPREAD, 100.0 * float(index + 2),
				_strip_point.bind(LANE_LIFT))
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


## A lane's control points, starting on the road axis.
static func lane_points(lane: Dictionary) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for p: Vector2 in lane["points"]:
		points.append(p)
	var start_z: float = points[0].y
	points.push_front(Vector2(TerrainShape.axis_x(start_z), start_z))
	return points


## A smooth curve through `points` (Catmull-Rom), about `step` metres apart.
static func smooth_line(points: Array[Vector2], step: float) -> Array[Vector2]:
	var result: Array[Vector2] = [points[0]]
	var last: int = points.size() - 1
	for i: int in last:
		var p0: Vector2 = points[maxi(i - 1, 0)]
		var p1: Vector2 = points[i]
		var p2: Vector2 = points[i + 1]
		var p3: Vector2 = points[mini(i + 2, last)]
		var count: int = maxi(1, int(ceil(p1.distance_to(p2) / step)))
		for k: int in range(1, count + 1):
			var t: float = float(k) / float(count)
			result.append(0.5 * (2.0 * p1 + (p2 - p0) * t
					+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
					+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	return result


## A flat ribbon along `line`, following the drawn ground, split down the
## middle so each half can take its own shade. `wobble` makes each edge
## wander in and out (a fraction of the half width); `spread` varies the
## colour from patch to patch. `offset` picks a different stretch of noise.
## `point_at` turns a map point (x, z) into the ribbon vertex above the
## ground. Static, so the trail map draws its path the same way.
static func add_ribbon(kit: MeshKit, line: Array[Vector2], width: float,
		swatch: VillagePalette.Swatch, noise: FastNoiseLite,
		wobble: float, spread: float, offset: float, point_at: Callable) -> void:
	var half_width: float = width * 0.5
	var count: int = line.size()
	var lefts: Array[Vector3] = []
	var rights: Array[Vector3] = []
	var centres: Array[Vector3] = []
	var along: float = 0.0
	for i: int in count:
		if i > 0:
			along += line[i].distance_to(line[i - 1])
		var tangent: Vector2 = (line[mini(i + 1, count - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side: Vector2 = Vector2(-tangent.y, tangent.x)
		var left: float = half_width * (1.0 + wobble * noise.get_noise_1d(offset + along * 1.7))
		var right: float = half_width * (1.0 + wobble * noise.get_noise_1d(offset + 500.0 + along * 1.7))
		lefts.append(point_at.call(line[i] + side * left))
		rights.append(point_at.call(line[i] - side * right))
		centres.append(point_at.call(line[i]))
	along = 0.0
	for i: int in range(1, count):
		along += line[i].distance_to(line[i - 1])
		var hash_value: float = fposmod(sin(float(i) * 12.9898 + offset * 0.31) * 43758.5453, 1.0)
		var base: float = spread * noise.get_noise_1d(offset + 900.0 + along * 0.9)
		var left_colour: Color = VillagePalette.shade(swatch, base + (hash_value - 0.5) * spread * 0.6)
		var right_colour: Color = VillagePalette.shade(swatch,
				base - (hash_value - 0.5) * spread * 0.6 + spread * 0.25 * noise.get_noise_1d(offset + along * 2.3))
		kit.quad(lefts[i - 1], lefts[i], centres[i], centres[i - 1], left_colour, Vector3.UP)
		kit.quad(centres[i - 1], centres[i], rights[i], rights[i - 1], right_colour, Vector3.UP)


## A ribbon vertex: the drawn ground at p, lifted (more outside the map).
func _strip_point(p: Vector2, lift: float) -> Vector3:
	var extra: float = 0.0 if TerrainShape.is_inside_play(p.x, p.y) else OUTSIDE_LIFT
	return Vector3(p.x, TerrainShape.mesh_height(p.x, p.y) + lift + extra, p.y)
