@tool
class_name TrailVista
extends Node3D
## The big view from a trail's viewpoint (step 8B2), outside the map: across a
## deep valley, a far hillside with the hill-country railway on a ledge, where
## it crosses a ravine on an original stone bridge, and far beyond, the
## landmark peak above the blue mountain rings (DistantScenery, moved and
## scaled for this map). Unshaded with the haze painted in, like the village's
## distant hills; no collision, no shadows.
##
## The bridge: two unequal stone arches (the western one wider) meeting on a
## natural rock pier in the bottom of the ravine, with plain abutments, a
## parapet and the track on top.

## How far the hillside's colours fade toward the mist (0 to 1).
const HAZE: float = 0.5
## Height of the railway ledge (map metres).
const RAIL_Y: float = 24.0
## Hillside grid (metres along and across the view), and its cell size.
const NEAR: float = -90.0
const FAR: float = 210.0
const HALF_WIDTH: float = 320.0
const CELL: float = 20.0
## The ravine under the bridge: depth below the ledge, flat half width, edge.
const RAVINE_DEPTH: float = 32.0
const RAVINE_INNER: float = 6.0
const RAVINE_OUTER: float = 36.0
## The bridge: arches as (centre across the view, radius), the rock pier's
## half width and centre, the bridge's depth (along the view).
const ARCHES: Array[Vector2] = [Vector2(-22.8, 18.0), Vector2(20.4, 13.2)]
const PIER_HALF: float = 4.8
const BRIDGE_DEPTH: float = 7.0
const BRIDGE_ENDS: Vector2 = Vector2(-45.6, 38.4)
const DECK_THICKNESS: float = 3.0
const PARAPET: float = 1.3

@export var trail: TrailData = null

var _generated: Array[Node] = []
var _origin: Vector2 = Vector2.ZERO
var _forward: Vector2 = Vector2.UP
var _right: Vector2 = Vector2.RIGHT
var _along_bridge: float = 0.0
var _noise := FastNoiseLite.new()


func _ready() -> void:
	build()


func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()
	if trail == null:
		return
	var shape: TrailShape = TrailShape.for_trail(trail)
	if not shape.viewpoint_centre().is_finite():
		return
	_origin = shape.viewpoint_centre()
	_forward = shape.vista_direction()
	_right = Vector2(-_forward.y, _forward.x)
	_along_bridge = (trail.vista_bridge - _origin).dot(_forward)
	_noise.seed = 63
	_noise.frequency = 0.012

	var distant := DistantScenery.new()
	distant.name = "DistantScenery"
	distant.radius_scale = 2.1
	distant.height_scale = 1.4
	distant.peak_position = trail.vista_peak
	distant.peak_height = trail.vista_peak_height
	distant.peak_half_width = 330.0
	distant.mist_min_radius = 140.0
	_add(distant)

	var kit := MeshKit.new()
	_hillside(kit)
	_railway(kit)
	_bridge(kit)
	var mesh := MeshInstance3D.new()
	mesh.name = "VistaMesh"
	mesh.mesh = kit.commit(VillagePalette.distant_material())
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(mesh)


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)


## Map position of a point `along` metres past the bridge line (toward the
## view) and `across` metres to the right, at height y.
func _at(along: float, across: float, y: float) -> Vector3:
	var p: Vector2 = _origin + _forward * (_along_bridge + along) + _right * across
	return Vector3(p.x, y, p.y)


## World position of the bridge's middle (on the deck).
func bridge_point() -> Vector3:
	return _at(0.0, 0.0, RAIL_Y)


## World position on the railway, `across` metres along it from the bridge's
## middle (negative to the left of the view).
func railway_point(across: float) -> Vector3:
	return _at(0.0, across, RAIL_Y)


func _hazed(colour: Color, extra: float = 0.0) -> Color:
	return colour.lerp(VillagePalette.MIST, clampf(HAZE + extra, 0.0, 1.0))


## Hillside height `along` past the bridge line and `across` to the right.
func hill_height(along: float, across: float) -> float:
	var h: float
	if along < -8.0:
		h = lerpf(TrailShape.VALLEY_FLOOR, RAIL_Y - 0.5, smoothstep(-80.0, -8.0, along))
	elif along <= 8.0:
		h = RAIL_Y - 0.5
	else:
		h = RAIL_Y - 0.5 + (along - 8.0) * 0.2 + (_noise.get_noise_2d(along, across) * 0.5 + 0.5) \
				* (along - 8.0) * 0.14
	var ravine: float = (1.0 - smoothstep(RAVINE_INNER, RAVINE_OUTER, absf(across))) \
			* (1.0 - smoothstep(60.0, 140.0, along))
	return h - RAVINE_DEPTH * ravine


func _hillside(kit: MeshKit) -> void:
	var rows: int = int((FAR - NEAR) / CELL)
	var cols: int = int(2.0 * HALF_WIDTH / CELL)
	for j: int in rows:
		for i: int in cols:
			var a0: float = NEAR + float(j) * CELL
			var a1: float = a0 + CELL
			var c0: float = -HALF_WIDTH + float(i) * CELL
			var c1: float = c0 + CELL
			var p00: Vector3 = _at(a0, c0, hill_height(a0, c0))
			var p10: Vector3 = _at(a0, c1, hill_height(a0, c1))
			var p01: Vector3 = _at(a1, c0, hill_height(a1, c0))
			var p11: Vector3 = _at(a1, c1, hill_height(a1, c1))
			for tri: Array in [[p00, p10, p11], [p00, p11, p01]]:
				var a: Vector3 = tri[0]
				var b: Vector3 = tri[1]
				var c: Vector3 = tri[2]
				var normal: Vector3 = (c - a).cross(b - a).normalized()
				if normal.y < 0.0:
					normal = -normal
				var centre: Vector3 = (a + b + c) / 3.0
				var patch: float = _noise.get_noise_2d(centre.x * 1.7, centre.z * 1.7)
				var base: Color
				if normal.y < 0.72:
					base = VillagePalette.shade(VillagePalette.Swatch.TEA, -0.12)
				elif patch > 0.1:
					base = VillagePalette.shade(VillagePalette.Swatch.TEA, -0.02)
				else:
					base = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.08)
				# Faces turned toward the light are a little lighter.
				var light: float = clampf(normal.dot(Vector3(0.35, 0.8, 0.45).normalized()), 0.0, 1.0)
				kit.tri(a, b, c, _hazed(base.lightened(0.12 * light)), Vector3.UP)


## The track on its ledge: ballast and a dark rail line, across the view on
## both sides of the bridge.
func _railway(kit: MeshKit) -> void:
	var ballast: Color = _hazed(VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.2))
	var rails: Color = _hazed(VillagePalette.colour(VillagePalette.Swatch.ROAD), -0.1)
	for side: float in [-1.0, 1.0]:
		var from: float = BRIDGE_ENDS.x if side < 0.0 else BRIDGE_ENDS.y
		var to: float = side * HALF_WIDTH
		var a: float = from
		while (to - a) * side > 0.0:
			var b: float = a + side * CELL
			if (b - to) * side > 0.0:
				b = to
			kit.quad(_at(-2.2, a, RAIL_Y + 0.05), _at(-2.2, b, RAIL_Y + 0.05),
					_at(2.2, b, RAIL_Y + 0.05), _at(2.2, a, RAIL_Y + 0.05), ballast, Vector3.UP)
			kit.quad(_at(-0.9, a, RAIL_Y + 0.25), _at(-0.9, b, RAIL_Y + 0.25),
					_at(0.9, b, RAIL_Y + 0.25), _at(0.9, a, RAIL_Y + 0.25), rails, Vector3.UP)
			# A dark edge on both sides, so the line still reads from far away
			# when the flat bed is seen almost edge-on.
			for edge: float in [-2.2, 2.2]:
				kit.quad(_at(edge, a, RAIL_Y + 0.05), _at(edge, b, RAIL_Y + 0.05),
						_at(edge * 1.3, b, RAIL_Y - 1.6), _at(edge * 1.3, a, RAIL_Y - 1.6),
						rails, _at(edge, a, RAIL_Y) - _at(0.0, a, RAIL_Y))
			a = b


func _bridge(kit: MeshKit) -> void:
	# Pale stone, less hazed than the hills behind, so the bridge stands out.
	var stone: Color = _hazed(VillagePalette.shade(VillagePalette.Swatch.WALL_CREAM, -0.12), -0.28)
	var stone_side: Color = _hazed(VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.1), -0.25)
	var shadow: Color = _hazed(VillagePalette.shade(VillagePalette.Swatch.SHADOW, 0.15), -0.3)
	var coping: Color = _hazed(VillagePalette.shade(VillagePalette.Swatch.TRIM_WHITE, -0.1), -0.3)
	var deck: float = RAIL_Y
	var bottom: float = TrailShape.VALLEY_FLOOR
	var half: float = BRIDGE_DEPTH * 0.5
	var toward: Vector3 = Vector3(-_forward.x, 0, -_forward.y)
	# The arches: a stone face above each arch on both sides, and the arch's
	# underside (dark).
	for arch: Vector2 in ARCHES:
		var centre: float = arch.x
		var radius: float = arch.y
		var spring: float = deck - DECK_THICKNESS - radius
		var steps: int = 14
		for k: int in steps:
			var t0: float = PI * float(k) / float(steps)
			var t1: float = PI * float(k + 1) / float(steps)
			var u0: float = centre - radius * cos(t0)
			var u1: float = centre - radius * cos(t1)
			var y0: float = spring + radius * sin(t0)
			var y1: float = spring + radius * sin(t1)
			for face: float in [-1.0, 1.0]:
				kit.quad(_at(face * half, u0, y0), _at(face * half, u1, y1), _at(face * half, u1, deck),
						_at(face * half, u0, deck), stone if face < 0.0 else stone_side, toward * -face)
			kit.quad(_at(-half, u0, y0), _at(-half, u1, y1), _at(half, u1, y1), _at(half, u0, y0),
					shadow, Vector3.DOWN)
	# Solid parts: the abutments at both ends and the pier between the arches,
	# from the deck down to the springing (and into the ground).
	var arch_a: Vector2 = ARCHES[0]
	var arch_b: Vector2 = ARCHES[1]
	var pier_from: float = arch_a.x + arch_a.y
	var pier_to: float = arch_b.x - arch_b.y
	var pier_spring: float = deck - DECK_THICKNESS - arch_b.y
	_block(kit, pier_from, pier_to, pier_spring - 6.0, deck, half, stone, stone_side, toward)
	_block(kit, BRIDGE_ENDS.x, arch_a.x - arch_a.y, bottom, deck, half, stone, stone_side, toward)
	_block(kit, arch_b.x + arch_b.y, BRIDGE_ENDS.y, bottom, deck, half, stone, stone_side, toward)
	# The natural rock pier: big rough rocks from the ravine floor up under the
	# masonry.
	var rock: Color = _hazed(VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.25), -0.2)
	var rock_top: Color = _hazed(VillagePalette.shade(VillagePalette.Swatch.TEA, -0.05), -0.2)
	var middle: float = (pier_from + pier_to) * 0.5
	var floor_y: float = hill_height(0.0, middle)
	var rock_height: float = pier_spring - 5.0 - floor_y
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(PIER_HALF * 2.2, rock_height * 0.62, 6.5)),
			_at(0.0, middle, floor_y + rock_height * 0.42)), rock, rock_top)
	kit.ball(Transform3D(Basis(Vector3.UP, 0.6).scaled(Vector3(PIER_HALF * 1.4, rock_height * 0.32, 4.5)),
			_at(-1.0, middle + 1.5, pier_spring - 7.0)), rock, rock_top)
	# Parapets with a pale coping, and the deck.
	for face: float in [-1.0, 1.0]:
		var a: Vector3 = _at(face * (half - 0.3), BRIDGE_ENDS.x, deck + PARAPET * 0.5)
		var b: Vector3 = _at(face * (half - 0.3), BRIDGE_ENDS.y, deck + PARAPET * 0.5)
		_long_box(kit, a, b, 0.6, PARAPET, stone_side)
		_long_box(kit, a + Vector3.UP * PARAPET * 0.55, b + Vector3.UP * PARAPET * 0.55, 0.8, 0.15, coping)
	kit.quad(_at(-half, BRIDGE_ENDS.x, deck), _at(-half, BRIDGE_ENDS.y, deck), _at(half, BRIDGE_ENDS.y, deck),
			_at(half, BRIDGE_ENDS.x, deck), _hazed(VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.2)),
			Vector3.UP)


## A block of the bridge between two distances across, from y0 to y1.
func _block(kit: MeshKit, u0: float, u1: float, y0: float, y1: float, half: float,
		front: Color, side: Color, toward: Vector3) -> void:
	for face: float in [-1.0, 1.0]:
		kit.quad(_at(face * half, u0, y0), _at(face * half, u1, y0), _at(face * half, u1, y1),
				_at(face * half, u0, y1), front if face < 0.0 else side, toward * -face)
	for u: float in [u0, u1]:
		var out: Vector3 = Vector3(_right.x, 0, _right.y) * (1.0 if u == u1 else -1.0)
		kit.quad(_at(-half, u, y0), _at(half, u, y0), _at(half, u, y1), _at(-half, u, y1), side, out)


## A box from a to b (horizontal), `width` thick and `height` tall.
func _long_box(kit: MeshKit, a: Vector3, b: Vector3, width: float, height: float, colour: Color) -> void:
	var along: Vector3 = b - a
	var length: float = along.length()
	var x: Vector3 = along / length
	var z: Vector3 = x.cross(Vector3.UP).normalized()
	kit.box(Transform3D(Basis(x, Vector3.UP, z), (a + b) * 0.5), Vector3(length, height, width), colour)
