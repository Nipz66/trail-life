class_name TrailScenery
extends Node3D
## Builds a trail's scenery from its TrailData when it enters the tree (step
## 8B2), placed with a fixed seed (the same every run):
## - the natural barriers along TrailCorridor's lines: thick undergrowth in the
##   forest and campsite woods, boulders by the stream, a rocky bank around the
##   open tea, rock outcrops and wind-bent scrub on the ridge; each line is one
##   continuous solid (a 0.8 m thick wall at least 1.9 m tall, so nothing is a
##   ledge and nothing slips through), always inside what is drawn;
## - trees: a shady forest (round trees, eucalyptus, tree ferns), bamboo and
##   ferns by the stream, a few shade trees in the tea, wind-bent trees on the
##   ridge, pines around the campsite; none within TrailCorridor.TREE_CLEARANCE
##   of the path, none in the view from the viewpoint; trees in the walkable
##   area get trunk collision;
## - tea rows parallel to the path on the open tea hillside, ferns and grass
##   beside the path (low, no collision);
## - the stream, the waterfall over a rock face into its pool, the flat
##   footbridge where the stream passes the path, and the viewpoint's rail.
## Meshes: the trees (with shadows) are one mesh; everything else is two
## meshes (north and south halves, so one can be culled). Not a @tool: it
## takes about half a second to build.

const SEED: int = 8802
## Barrier wall: half thickness, height above the ground in its middle, and
## the least height above the highest ground under it.
const WALL_HALF: float = 0.4
const WALL_HEIGHT: float = 2.0
const WALL_LEAST: float = 1.9
## WALL_LEAST holds over the ground up to this far either side of the wall.
const WALL_JUMP_REACH: float = 2.0
const WALL_SINK: float = 0.6
## Barrier points per collision shape.
const WALL_CHUNK: int = 120
## Tree spacing (metres) by zone kind.
const TREE_SPACING: Dictionary = {
	TrailZone.Kind.FOREST: 6.5, TrailZone.Kind.STREAM: 7.5, TrailZone.Kind.TEA: 20.0,
	TrailZone.Kind.RIDGE: 24.0, TrailZone.Kind.CAMP: 8.0,
}
## Trees grow only this close to the path (further out nobody sees them).
const TREE_REACH: float = 28.0
## Half angle (degrees) of the view from the viewpoint kept free of trees.
const VIEW_KEEP_CLEAR: float = 42.0
## Tea rows: distances from the path centre and the length of a hedge piece.
const TEA_ROWS: Array[float] = [3.0, 5.4, 7.8, 10.2, 12.6, 14.8]
const TEA_PIECE: float = 3.0
## The footbridge: length along the path, width, and how high its top sits.
const BRIDGE_LENGTH: float = 4.6
const BRIDGE_WIDTH: float = 2.7
const BRIDGE_TOP: float = 0.09
const WATERFALL_HEIGHT: float = 2.4

enum Style { THICKET, BOULDER, BANK, SCRUB, ROCKFACE }

@export var trail: TrailData = null

## What was placed, for the tests: each {kind: String, position: Vector3,
## radius: float, height: float}. Kinds: "tree", "fern", "tea", "barrier".
var placements: Array[Dictionary] = []

var _shape: TrailShape = null
var _corridor: TrailCorridor = null
var _north: MeshKit = null
var _south: MeshKit = null
var _trees: MeshKit = null
var _solids: StaticBody3D = null
var _rng := RandomNumberGenerator.new()
## Where the spots stand (map x, z), except checkpoints (on the path).
var _spot_points: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	build()


func build() -> void:
	for child: Node in get_children():
		child.free()
	placements.clear()
	if trail == null:
		push_warning("TrailScenery: no trail set.")
		return
	_shape = TrailShape.for_trail(trail)
	_corridor = TrailCorridor.for_trail(trail)
	_rng.seed = SEED
	_spot_points.clear()
	for spot: TrailSpot in trail.spots:
		if spot.kind != TrailSpot.Kind.CHECKPOINT:
			_spot_points.append(_shape.spot_position(spot))
	_north = MeshKit.new()
	_south = MeshKit.new()
	_trees = MeshKit.new()
	_solids = StaticBody3D.new()
	_solids.name = "Solids"
	add_child(_solids)

	_build_barriers()
	_build_water()
	_build_trees()
	_build_tea()
	_build_ground_plants()
	_build_viewpoint_rail()

	_add_mesh("SceneryNorth", _north, false)
	_add_mesh("ScenerySouth", _south, false)
	_add_mesh("Trees", _trees, true)


func _add_mesh(mesh_name: String, kit: MeshKit, shadows: bool) -> void:
	if kit.is_empty():
		return
	var mesh := MeshInstance3D.new()
	mesh.name = mesh_name
	mesh.mesh = kit.commit(VillagePalette.solid_material())
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


## The kit for things at (x, z): the north or the south half.
func _kit_at(x: float, z: float) -> MeshKit:
	return _north if z < 0.0 else _south


func _ground(p: Vector2) -> float:
	return _shape.height(p.x, p.y)


# ---- Barriers ------------------------------------------------------------------

func _build_barriers() -> void:
	var body := StaticBody3D.new()
	body.name = "Barriers"
	add_child(body)
	var index: int = 0
	for line: Dictionary in _corridor.barriers:
		var points: PackedVector2Array = line["points"]
		var outward: PackedVector2Array = line["outward"]
		# Collision: one wall per chunk of points (chunks share their end point).
		var start: int = 0
		while start < points.size() - 1:
			var end: int = mini(start + WALL_CHUNK, points.size() - 1)
			var kit := MeshKit.new()
			_wall(kit, points, outward, start, end, not line["closed"])
			var collision := CollisionShape3D.new()
			collision.name = "Wall%d" % index
			collision.shape = kit.to_concave_shape()
			body.add_child(collision)
			index += 1
			start = end
		_dress_line(points, outward)


## Wall top and bottom at point k: {top, bottom, inner, outer} (map metres).
func _wall_section(p: Vector2, out: Vector2) -> Dictionary:
	var inner: Vector2 = p - out * WALL_HALF
	var outer: Vector2 = p + out * WALL_HALF
	var mid: float = _ground(p)
	var low: float = minf(mid, minf(_ground(inner), _ground(outer)))
	var high: float = maxf(mid, maxf(_ground(inner), _ground(outer)))
	# Also the ground a jump could start from on either side (up to 2 m out),
	# so the wall stays out of reach on a slope.
	for reach: float in [-WALL_JUMP_REACH, WALL_JUMP_REACH]:
		high = maxf(high, _ground(p + out * reach))
	return {"top": maxf(mid + WALL_HEIGHT, high + WALL_LEAST), "bottom": low - WALL_SINK,
			"inner": inner, "outer": outer}


## A closed prism along points[from..to] (both walls, the top, and end caps
## where a line ends), for collision only.
func _wall(kit: MeshKit, points: PackedVector2Array, outward: PackedVector2Array,
		from: int, to: int, open_ends: bool) -> void:
	var sections: Array[Dictionary] = []
	for k: int in range(from, to + 1):
		sections.append(_wall_section(points[k], outward[k]))
	for k: int in sections.size() - 1:
		var a: Dictionary = sections[k]
		var b: Dictionary = sections[k + 1]
		var out: Vector2 = outward[from + k]
		var out3: Vector3 = Vector3(out.x, 0, out.y)
		for side: String in ["inner", "outer"]:
			var pa: Vector2 = a[side]
			var pb: Vector2 = b[side]
			kit.quad(Vector3(pa.x, a["bottom"], pa.y), Vector3(pb.x, b["bottom"], pb.y),
					Vector3(pb.x, b["top"], pb.y), Vector3(pa.x, a["top"], pa.y), Color.WHITE,
					out3 if side == "outer" else -out3)
		var ai: Vector2 = a["inner"]
		var ao: Vector2 = a["outer"]
		var bi: Vector2 = b["inner"]
		var bo: Vector2 = b["outer"]
		kit.quad(Vector3(ai.x, a["top"], ai.y), Vector3(bi.x, b["top"], bi.y),
				Vector3(bo.x, b["top"], bo.y), Vector3(ao.x, a["top"], ao.y), Color.WHITE, Vector3.UP)
	if open_ends:
		if from == 0:
			_wall_cap(kit, sections[0], points[0] - points[1])
		if to == points.size() - 1:
			_wall_cap(kit, sections[sections.size() - 1], points[to] - points[to - 1])


func _wall_cap(kit: MeshKit, section: Dictionary, away: Vector2) -> void:
	var si: Vector2 = section["inner"]
	var so: Vector2 = section["outer"]
	kit.quad(Vector3(si.x, section["bottom"], si.y), Vector3(so.x, section["bottom"], so.y),
			Vector3(so.x, section["top"], so.y), Vector3(si.x, section["top"], si.y), Color.WHITE,
			Vector3(away.x, 0, away.y))


## What a barrier looks like at p.
func _style_at(p: Vector2) -> Style:
	if _shape.pool_centre().is_finite() and p.distance_to(_shape.pool_centre()) < 6.5:
		return Style.ROCKFACE
	for q: Vector2 in _corridor.passage:
		if p.distance_to(q) < 9.0:
			return Style.BOULDER if _rng.randf() < 0.55 else Style.THICKET
	if _shape.viewpoint_centre().is_finite() \
			and p.distance_to(_shape.viewpoint_centre()) < TrailCorridor.VIEW_SLOPE_RADIUS + 3.0:
		return Style.BOULDER if _rng.randf() < 0.6 else Style.SCRUB
	var zone: TrailZone = _shape.zone_near(p.x, p.y)
	var roll: float = _rng.randf()
	match zone.kind if zone != null else TrailZone.Kind.FOREST:
		TrailZone.Kind.STREAM:
			return Style.BOULDER if roll < 0.45 else Style.THICKET
		TrailZone.Kind.TEA:
			return Style.BANK if roll < 0.6 else Style.SCRUB
		TrailZone.Kind.RIDGE:
			return Style.BOULDER if roll < 0.62 else Style.SCRUB
		TrailZone.Kind.CAMP:
			return Style.BOULDER if roll < 0.22 else Style.THICKET
	return Style.BOULDER if roll < 0.18 else Style.THICKET


## Draws a barrier line: a low skirt along it (so no gap shows under the
## plants on a slope) and a plant or boulder at every point, together covering
## the wall. Styles run in stretches of a few points.
func _dress_line(points: PackedVector2Array, outward: PackedVector2Array) -> void:
	var style: Style = Style.THICKET
	var left: int = 0
	for k: int in points.size():
		var p: Vector2 = points[k]
		if left <= 0:
			style = _style_at(p)
			left = _rng.randi_range(2, 5)
		left -= 1
		var out: Vector2 = outward[k]
		var kit: MeshKit = _kit_at(p.x, p.y)
		var mid: float = _ground(p)
		var base: Color = _skirt_colour(style)
		if k + 1 < points.size():
			_skirt(kit, p, points[k + 1], out, outward[k + 1], base)
		_barrier_piece(kit, p, out, mid, style)
		placements.append({"kind": "barrier", "position": Vector3(p.x, mid, p.y), "radius": 1.0,
				"height": 2.4})
	# Accents behind the line: tree ferns in the forest, bamboo by the stream.
	var k2: int = 3
	while k2 < points.size():
		var p: Vector2 = points[k2] + outward[k2] * 1.6
		var zone: TrailZone = _shape.zone_near(p.x, p.y)
		if zone != null and not _in_view(p) and not _corridor.is_walkable_area(p):
			var xform := Transform3D(Basis(Vector3.UP, _rng.randf_range(0.0, TAU)) \
					.scaled(Vector3.ONE * _rng.randf_range(0.85, 1.15)), Vector3(p.x, _ground(p) - 0.1, p.y))
			if zone.kind == TrailZone.Kind.FOREST or zone.kind == TrailZone.Kind.CAMP:
				TrailPlants.stamp(_trees, TrailPlants.tree_fern(), xform)
			elif zone.kind == TrailZone.Kind.STREAM:
				TrailPlants.stamp(_trees, TrailPlants.bamboo(), xform)
		k2 += _rng.randi_range(6, 9)


func _skirt_colour(style: Style) -> Color:
	match style:
		Style.BOULDER, Style.ROCKFACE:
			return VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.2)
		Style.BANK:
			return VillagePalette.shade(VillagePalette.Swatch.RED_EARTH, -0.22)
		Style.SCRUB:
			return VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.3)
	return VillagePalette.shade(VillagePalette.Swatch.TEA, -0.3)


## A sloped band along the wall from below the ground to 1.1 m up, both sides.
func _skirt(kit: MeshKit, a: Vector2, b: Vector2, out_a: Vector2, out_b: Vector2, colour: Color) -> void:
	var ga: float = _ground(a)
	var gb: float = _ground(b)
	for side: float in [-1.0, 1.0]:
		var foot_a: Vector2 = a + out_a * side * 0.9
		var foot_b: Vector2 = b + out_b * side * 0.9
		var top_a: Vector2 = a + out_a * side * 0.55
		var top_b: Vector2 = b + out_b * side * 0.55
		kit.quad(Vector3(foot_a.x, _ground(foot_a) - 0.25, foot_a.y),
				Vector3(foot_b.x, _ground(foot_b) - 0.25, foot_b.y),
				Vector3(top_b.x, gb + 1.15, top_b.y), Vector3(top_a.x, ga + 1.15, top_a.y),
				colour, Vector3(out_a.x * side, 0.4, out_a.y * side))


## One plant or boulder of a barrier, centred on the line at p. Every piece
## reaches past the wall: at least 1.0 m to each side at 2 m up, and 2.4 m
## high or more.
func _barrier_piece(kit: MeshKit, p: Vector2, out: Vector2, mid: float, style: Style) -> void:
	var yaw: float = atan2(-out.x, -out.y)
	var grow: float = _rng.randf_range(1.0, 1.2)
	var tall: float = _rng.randf_range(1.0, 1.5) if _rng.randf() < 0.7 else _rng.randf_range(1.0, 1.1)
	var basis := Basis(Vector3.UP, yaw)
	match style:
		Style.THICKET, Style.SCRUB:
			var leaf: Color
			var leaf_top: Color
			if style == Style.SCRUB:
				leaf = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.22 + _rng.randf_range(-0.04, 0.04))
				leaf_top = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.02)
			elif _rng.randf() < 0.3:
				leaf = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.32 + _rng.randf_range(-0.04, 0.04))
				leaf_top = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.12)
			else:
				leaf = VillagePalette.shade(VillagePalette.Swatch.TEA, -0.12 + _rng.randf_range(-0.06, 0.06))
				leaf_top = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.12 + _rng.randf_range(-0.04, 0.06))
			var lean: Basis = Basis(Vector3(out.y, 0, -out.x), 0.12) if style == Style.SCRUB else Basis.IDENTITY
			kit.ball(Transform3D(lean * basis.scaled(Vector3(1.05 * grow, 1.5 * tall, 1.55 * grow)),
					Vector3(p.x, mid + 1.25, p.y)), leaf, leaf_top)
			if _rng.randf() < 0.22:
				# A taller shrub poking up behind, so the top line is uneven.
				var extra: Vector2 = p + out * _rng.randf_range(0.4, 1.0)
				kit.ball(Transform3D(basis.scaled(Vector3(0.8, 1.2, 0.9) * grow),
						Vector3(extra.x, mid + 2.2 * tall, extra.y)), leaf, leaf_top)
		Style.BOULDER, Style.ROCKFACE, Style.BANK:
			var stone: Color
			var stone_top: Color
			if style == Style.BANK:
				stone = VillagePalette.shade(VillagePalette.Swatch.RED_EARTH, -0.2 + _rng.randf_range(-0.05, 0.05))
				stone_top = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.05)
			else:
				stone = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.08 + _rng.randf_range(-0.06, 0.06))
				stone_top = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.1)
			var turn := Basis(Vector3.UP, _rng.randf_range(-0.5, 0.5))
			kit.ball(Transform3D(turn * basis.scaled(Vector3(1.1 * grow, 1.45 * tall, 1.5 * grow)),
					Vector3(p.x, mid + 1.0, p.y)), stone, stone_top)
			if style != Style.ROCKFACE and _rng.randf() < 0.25:
				# Moss or a scrubby bush on top.
				var moss: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.05) if style != Style.BANK \
						else VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.15)
				kit.ball(Transform3D(basis.scaled(Vector3(0.8, 0.6, 0.9)),
						Vector3(p.x, mid + 1.0 + 1.3 * tall, p.y)), moss)


# ---- Water ---------------------------------------------------------------------

func _build_water() -> void:
	var line: PackedVector2Array = _shape.stream_line()
	if line.size() < 2:
		return
	var water: Color = VillagePalette.shade(VillagePalette.Swatch.WALL_TEAL, -0.05)
	var ripple: Color = VillagePalette.shade(VillagePalette.Swatch.WALL_TEAL, 0.25)
	var foam: Color = VillagePalette.shade(VillagePalette.Swatch.TRIM_WHITE, -0.04)
	var fall: Vector2 = _shape.point_on_stream(trail.waterfall_at)
	var pool: Vector2 = _shape.pool_centre()
	var water_level: float = _pool_level(pool)
	# The stream in its channel, above the waterfall and from the pool down to
	# the map edge.
	var along: float = 0.0
	for i: int in range(1, line.size()):
		var a: Vector2 = line[i - 1]
		var b: Vector2 = line[i]
		along += a.distance_to(b)
		if along > trail.waterfall_at - 1.9 and along < trail.waterfall_at + TrailShape.POOL_AFTER_FALL:
			continue
		var dir: Vector2 = (b - a).normalized()
		var side: Vector2 = Vector2(-dir.y, dir.x) * 0.85
		var ya: float = _water_y(a)
		var yb: float = _water_y(b)
		_kit_at(a.x, a.y).quad(Vector3(a.x + side.x, ya, a.y + side.y), Vector3(b.x + side.x, yb, b.y + side.y),
				Vector3(b.x - side.x, yb, b.y - side.y), Vector3(a.x - side.x, ya, a.y - side.y),
				ripple if i % 5 == 0 else water, Vector3.UP)
	# The pool, a little below its rim.
	var kit: MeshKit = _kit_at(pool.x, pool.y)
	var centre := Vector3(pool.x, water_level, pool.y)
	for k: int in 12:
		var a0: float = TAU * float(k) / 12.0
		var a1: float = TAU * float(k + 1) / 12.0
		kit.tri(centre, centre + Vector3(cos(a0), 0, sin(a0)) * 2.7, centre + Vector3(cos(a1), 0, sin(a1)) * 2.7,
				water, Vector3.UP)
	# The waterfall: a rock face (solid) with a sheet of water down its front.
	var down: Vector2 = (pool - fall).normalized()
	var across: Vector2 = Vector2(-down.y, down.x)
	var rock_centre: Vector2 = fall - down * 0.6
	var rock_foot: float = minf(_ground(rock_centre), water_level)
	var top: float = water_level + WATERFALL_HEIGHT
	var yaw: float = atan2(-down.x, -down.y)
	var basis := Basis(Vector3.UP, yaw)
	var stone: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.12)
	var stone_top: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.0)
	var face_height: float = top - rock_foot + WALL_SINK
	kit.box(Transform3D(basis, Vector3(rock_centre.x, rock_foot - WALL_SINK + face_height * 0.5, rock_centre.y)),
			Vector3(4.2, face_height, 2.6), stone, true)
	for spec: Vector3 in [Vector3(-2.2, 0.2, 1.3), Vector3(2.3, -0.1, 1.2), Vector3(0.0, -1.1, 1.0)]:
		var at: Vector2 = rock_centre + across * spec.x + down * spec.y
		kit.ball(Transform3D(basis.scaled(Vector3(1.3, 1.4, 1.2) * spec.z), Vector3(at.x, top - 0.6, at.y)),
				stone, stone_top)
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.2, face_height, 2.6)
	var collision := CollisionShape3D.new()
	collision.name = "WaterfallRock"
	collision.shape = shape
	collision.position = Vector3(rock_centre.x, rock_foot - WALL_SINK + face_height * 0.5, rock_centre.y)
	collision.rotation.y = yaw
	_solids.add_child(collision)
	var lip: Vector2 = rock_centre + down * 1.33
	var foot: Vector2 = lip + down * 0.5
	for w: float in [-0.7, 0.0]:
		var c0: Vector2 = lip + across * w
		var c1: Vector2 = lip + across * (w + 0.7)
		var f0: Vector2 = foot + across * w
		var f1: Vector2 = foot + across * (w + 0.7)
		kit.quad(Vector3(c0.x, top + 0.02, c0.y), Vector3(c1.x, top + 0.02, c1.y),
				Vector3(f1.x, water_level + 0.02, f1.y), Vector3(f0.x, water_level + 0.02, f0.y),
				ripple, Vector3(down.x, 0.2, down.y))
	# Water running over the top of the rock to the lip.
	var back: Vector2 = rock_centre - down * 1.3
	kit.quad(Vector3(back.x + across.x * 0.7, top + 0.03, back.y + across.y * 0.7),
			Vector3(lip.x + across.x * 0.7, top + 0.03, lip.y + across.y * 0.7),
			Vector3(lip.x - across.x * 0.7, top + 0.03, lip.y - across.y * 0.7),
			Vector3(back.x - across.x * 0.7, top + 0.03, back.y - across.y * 0.7), water, Vector3.UP)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.18, 0.8)),
			Vector3(foot.x, water_level + 0.03, foot.y)), foam)
	_build_footbridge()


## The water level of the pool: just under the lowest point of its rim.
func _pool_level(pool: Vector2) -> float:
	var lowest: float = INF
	for k: int in 16:
		var angle: float = TAU * float(k) / 16.0
		var rim: Vector2 = pool + Vector2(cos(angle), sin(angle)) * 3.1
		lowest = minf(lowest, _ground(rim))
	return lowest - 0.12


## The stream's surface at p: just above the channel bed; under the footbridge
## (where there is no channel) only just above the ground, inside the deck.
func _water_y(p: Vector2) -> float:
	var g: float = _ground(p)
	var d: float = _shape.path.distance_to(p.x, p.y, 4.0)
	return g + (0.05 if d < TrailShape.STREAM_PATH_TO else 0.14)


## A flat plank footbridge along the path where the stream passes under it,
## with low hand rails (no collision: the bench under it is level).
func _build_footbridge() -> void:
	var path: TrailPath = _shape.path
	var line: PackedVector2Array = _shape.stream_line()
	var best: float = INF
	var at: float = 0.0
	var nearest := PackedFloat32Array([0.0])
	for p: Vector2 in line:
		var d: float = path.distance_to(p.x, p.y, 6.0, nearest)
		if d < best:
			best = d
			at = nearest[0]
	if best == INF:
		return
	var centre: Vector2 = path.position_at(at)
	var yaw: float = path.yaw_at(at)
	var basis := Basis(Vector3.UP, yaw)
	var kit: MeshKit = _kit_at(centre.x, centre.y)
	var y: float = _ground(centre) + BRIDGE_TOP
	var plank: Color = VillagePalette.shade(VillagePalette.Swatch.WOOD, 0.08)
	var plank_dark: Color = VillagePalette.shade(VillagePalette.Swatch.WOOD, -0.08)
	var count: int = 7
	for k: int in count:
		var z: float = -BRIDGE_LENGTH * 0.5 + (float(k) + 0.5) * BRIDGE_LENGTH / float(count)
		kit.box(Transform3D(basis, Vector3(centre.x, y - 0.025, centre.y) + basis * Vector3(0, 0, z)),
				Vector3(BRIDGE_WIDTH, 0.05, BRIDGE_LENGTH / float(count) - 0.05),
				plank if k % 2 == 0 else plank_dark)
	for side: float in [-1.0, 1.0]:
		var x: float = side * (BRIDGE_WIDTH * 0.5 + 0.05)
		kit.box(Transform3D(basis, Vector3(centre.x, y - 0.02, centre.y) + basis * Vector3(x, 0, 0)),
				Vector3(0.14, 0.12, BRIDGE_LENGTH + 0.3), plank_dark)
		var ends: Array[Vector3] = []
		for z: float in [-BRIDGE_LENGTH * 0.5, 0.0, BRIDGE_LENGTH * 0.5]:
			var post: Vector3 = Vector3(centre.x, y, centre.y) + basis * Vector3(x, 0.45, z)
			kit.box(Transform3D(basis, post), Vector3(0.1, 0.9, 0.1), plank_dark)
			ends.append(post + Vector3.UP * 0.42)
		kit.beam(ends[0], ends[2], 0.08, plank)


# ---- Trees and plants ----------------------------------------------------------

## True inside the view from the viewpoint (kept free of trees).
func _in_view(p: Vector2) -> bool:
	var centre: Vector2 = _shape.viewpoint_centre()
	if not centre.is_finite():
		return false
	var rel: Vector2 = p - centre
	if rel.length() < 3.0:
		return true
	return rel.normalized().dot(_shape.vista_direction()) > cos(deg_to_rad(VIEW_KEEP_CLEAR))


func _build_trees() -> void:
	var cell: float = 6.0
	var limit: float = TrailShape.HALF - 2.0
	var trunks := StaticBody3D.new()
	trunks.name = "TreeTrunks"
	add_child(trunks)
	var z: float = -limit
	while z <= limit:
		var x: float = -limit
		while x <= limit:
			var p: Vector2 = Vector2(x, z) + Vector2(_rng.randf_range(-2.6, 2.6), _rng.randf_range(-2.6, 2.6))
			var roll: float = _rng.randf()
			var kind_roll: float = _rng.randf()
			var size: float = _rng.randf_range(0.85, 1.2)
			var turn: float = _rng.randf_range(0.0, TAU)
			x += cell
			if absf(p.x) > limit or absf(p.y) > limit or _shape.approx_distance(p.x, p.y) > TREE_REACH:
				continue
			var zone: TrailZone = _shape.zone_near(p.x, p.y)
			if zone == null:
				continue
			var spacing: float = TREE_SPACING.get(zone.kind, 10.0)
			if roll > (cell * cell) / (spacing * spacing):
				continue
			if not _tree_spot_ok(p):
				continue
			var walkable: bool = _corridor.is_walkable_area(p)
			if walkable and zone.kind != TrailZone.Kind.TEA and zone.kind != TrailZone.Kind.RIDGE:
				continue
			var proto: Dictionary
			var basis: Basis = Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
			var trunk: float = 0.3
			match zone.kind:
				TrailZone.Kind.FOREST:
					if kind_roll < 0.6:
						proto = TrailPlants.round_tree()
						basis = basis.scaled(Vector3(1.15, 1.3, 1.15))
					elif kind_roll < 0.85:
						proto = TrailPlants.eucalyptus()
					else:
						proto = TrailPlants.tree_fern()
				TrailZone.Kind.STREAM:
					if kind_roll < 0.45:
						proto = TrailPlants.round_tree()
					elif kind_roll < 0.75:
						proto = TrailPlants.tree_fern()
					else:
						proto = TrailPlants.bamboo()
				TrailZone.Kind.TEA:
					proto = TrailPlants.eucalyptus()
					trunk = 0.2
				TrailZone.Kind.RIDGE:
					proto = TrailPlants.round_tree()
					# Bent by the wind.
					basis = Basis(Vector3(1, 0, 0), Vector3(0.28, 0.85, 0.1), Vector3(0, 0, 1)) * basis
				_:
					if kind_roll < 0.5:
						proto = TrailPlants.pine()
					elif kind_roll < 0.8:
						proto = TrailPlants.round_tree()
					else:
						proto = TrailPlants.eucalyptus()
			var foot: Vector3 = Vector3(p.x, _ground(p) - 0.1, p.y)
			TrailPlants.stamp(_trees, proto, Transform3D(basis, foot))
			placements.append({"kind": "tree", "position": foot, "radius": 2.6 * size, "height": 6.0})
			if walkable:
				var cylinder := CylinderShape3D.new()
				cylinder.radius = trunk
				cylinder.height = 3.2
				var collision := CollisionShape3D.new()
				collision.shape = cylinder
				collision.position = foot + Vector3.UP * 1.6
				trunks.add_child(collision)
		z += cell


## Trees keep off the path, the view, the water, the pads and the features.
func _tree_spot_ok(p: Vector2) -> bool:
	if _corridor.is_near_path(p) or _in_view(p):
		return false
	if _shape.distance_to_stream(p.x, p.y) < 3.2:
		return false
	if p.distance_to(_shape.start_centre()) < TrailCorridor.START_POCKET + 1.0:
		return false
	if p.distance_to(_shape.campsite_centre()) < TrailCorridor.CAMPSITE_POCKET - 2.0:
		return false
	for q: Vector2 in _spot_points:
		if p.distance_to(q) < 7.0:
			return false
	for q: Vector2 in _corridor.passage:
		if p.distance_to(q) < 4.5:
			return false
	return true


## Hedges of tea in rows parallel to the path, on the open tea hillside.
func _build_tea() -> void:
	var range_m: Vector2 = trail.zone_range(TrailZone.Kind.TEA, _shape.path.length)
	if range_m.x < 0.0:
		return
	var path: TrailPath = _shape.path
	var proto: Dictionary = TrailPlants.tea_row()
	var line: PackedVector2Array = PackedVector2Array()
	var s: float = range_m.x
	while s <= range_m.y:
		line.append(path.position_at(s))
		s += 2.0
	var rest: TrailSpot = trail.get_first_spot(TrailSpot.Kind.REST)
	for offset: float in TEA_ROWS:
		# A row piece belongs to the row only if no other part of the path is
		# nearer than the row's distance (rows on the inside of bends stop).
		var too_near: Array[PackedVector2Array] = Geometry2D.offset_polyline(line, offset - 0.6,
				Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
		for side: float in [-1.0, 1.0]:
			s = range_m.x + _rng.randf_range(0.0, TEA_PIECE)
			while s + TEA_PIECE <= range_m.y:
				var a: Vector2 = path.offset_point(s, side * offset)
				var b: Vector2 = path.offset_point(s + TEA_PIECE * 0.92, side * offset)
				s += TEA_PIECE
				var mid: Vector2 = (a + b) * 0.5
				var span: float = a.distance_to(b)
				if span < 1.5 or span > 4.5 or TrailCorridor.inside_any(mid, too_near):
					continue
				if not _corridor.is_walkable_area(mid) or _corridor.is_on_path_edge(mid):
					continue
				if _near_sign(s - TEA_PIECE * 0.5, side, offset):
					continue
				if rest != null and mid.distance_to(_shape.spot_position(rest)) < 4.6:
					continue
				var a3 := Vector3(a.x, _ground(a) - 0.06, a.y)
				var b3 := Vector3(b.x, _ground(b) - 0.06, b.y)
				var along: Vector3 = (b3 - a3) / TEA_PIECE
				var up: Vector3 = Vector3.UP
				var across: Vector3 = along.cross(up).normalized()
				var basis := Basis(along, up, across).orthonormalized().scaled(Vector3(span / TEA_PIECE, 1.0, 1.0))
				TrailPlants.stamp(_kit_at(mid.x, mid.y), proto, Transform3D(basis, (a3 + b3) * 0.5))
				placements.append({"kind": "tea", "position": (a3 + b3) * 0.5, "radius": 1.5, "height": 0.7})


## True where a distance sign or the water sign stands (right side, 2 to 6 m
## out).
func _near_sign(s: float, side: float, offset: float) -> bool:
	if side < 0.0 or offset > 6.5:
		return false
	var sign_s: float = trail.sign_interval
	while sign_s < _shape.path.length:
		if absf(sign_s - s) < 3.5:
			return true
		sign_s += trail.sign_interval
	return false


## Ferns along the path in the forest, by the stream and in the campsite
## woods; tufts of dry grass on the ridge. All low and without collision.
func _build_ground_plants() -> void:
	var path: TrailPath = _shape.path
	var s: float = 3.0
	while s < path.length:
		for side: float in [-1.0, 1.0]:
			var offset: float = _rng.randf_range(2.6, 4.6)
			var turn: float = _rng.randf_range(0.0, TAU)
			var size: float = _rng.randf_range(0.7, 1.15)
			var skip: float = _rng.randf()
			var p: Vector2 = path.offset_point(s + _rng.randf_range(-0.8, 0.8), side * offset)
			var zone: TrailZone = trail.zone_at(s)
			if zone == null or zone.kind == TrailZone.Kind.TEA or skip < 0.35:
				continue
			if _corridor.is_on_path_edge(p) or not _corridor.is_walkable_area(p) \
					or _shape.distance_to_stream(p.x, p.y) < 2.4:
				continue
			var proto: Dictionary = TrailPlants.grass_tuft() if zone.kind == TrailZone.Kind.RIDGE \
					else TrailPlants.fern()
			var foot := Vector3(p.x, _ground(p) - 0.03, p.y)
			TrailPlants.stamp(_kit_at(p.x, p.y), proto,
					Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), foot))
			placements.append({"kind": "fern", "position": foot, "radius": 0.7 * size, "height": 0.7 * size})
		s += 2.2


## A low wooden rail around the front of the viewpoint platform (no
## collision: the slope below is walkable, and the rail is lower than a wall).
func _build_viewpoint_rail() -> void:
	var centre: Vector2 = _shape.viewpoint_centre()
	if not centre.is_finite():
		return
	var kit: MeshKit = _kit_at(centre.x, centre.y)
	var wood: Color = VillagePalette.shade(VillagePalette.Swatch.WOOD, 0.05)
	var base: float = _shape.vista_direction().angle()
	var tops: Array[Vector3] = []
	var steps: int = 8
	for k: int in steps + 1:
		var angle: float = base - deg_to_rad(62.0) + deg_to_rad(124.0) * float(k) / float(steps)
		var p: Vector2 = centre + Vector2(cos(angle), sin(angle)) * 4.4
		var foot := Vector3(p.x, _ground(p), p.y)
		kit.box(Transform3D(Basis(Vector3.UP, -angle), foot + Vector3.UP * 0.45), Vector3(0.12, 1.1, 0.12), wood)
		tops.append(foot + Vector3.UP * 0.95)
	for k: int in steps:
		kit.beam(tops[k], tops[k + 1], 0.09, wood)
		kit.beam(tops[k] + Vector3.DOWN * 0.45, tops[k + 1] + Vector3.DOWN * 0.45, 0.07, wood)
