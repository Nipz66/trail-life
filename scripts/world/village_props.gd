@tool
class_name VillageProps
extends StaticBody3D
## Small things that make the village feel lived in (no NPCs): wooden power
## poles with sagging wires and drops to three buildings, a parked
## three-wheeler, a bicycle leaning on a house, a clothes line, flower pots on
## the verandas and a king coconut stand by the kade. All of it is one mesh
## (one draw call). Only the poles, the three-wheeler, the stand and the
## clothes-line posts have collision, each a simple solid at least 1.9 m tall
## so nothing becomes a ledge; small things (pots, bicycle, washing) have none.
## Generated nodes have no owner, so they are never saved into the scene.

## Power poles stand this far west of the road's middle, at these z.
const POLE_OFFSET: float = -3.9
const POLE_Z: Array[float] = [74.0, 56.0, 40.0, 26.0, 8.0, -12.0]
const POLE_HEIGHT: float = 7.5
const ARM_HEIGHT: float = 6.9
const ARM_HALF: float = 0.6
const WIRE_SAG: float = 0.4
## Service drops: pole index, then the point on the building they reach.
const DROPS: Array[Dictionary] = [
	{"pole": 2, "to": Vector3(-12.0, 2.7, 36.3)},   # House1, south wall
	{"pole": 3, "to": Vector3(-8.0, 2.7, 18.55)},   # cafe, south wall
	{"pole": 5, "to": Vector3(-13.0, 2.7, -9.3)},   # House3, north wall
]
const THREE_WHEELER: Vector3 = Vector3(4.9, 0.0, 26.8)
const BICYCLE: Vector3 = Vector3(13.0, 0.0, 34.62)
const CLOTHES_LINE: Array[Vector2] = [Vector2(-20.0, 29.8), Vector2(-20.0, 35.8)]
const COCONUT_STAND: Vector3 = Vector3(4.4, 0.0, 10.2)
## Flower pots (x, floor height, z): veranda corners of the houses and cafe.
const POTS: Array[Vector3] = [
	Vector3(-8.85, 0.08, 30.25), Vector3(-8.85, 0.08, 35.75),
	Vector3(9.15, 0.08, 28.25), Vector3(9.15, 0.08, 33.75),
	Vector3(-9.85, 0.08, -8.75), Vector3(-9.85, 0.08, -3.25),
	Vector3(9.85, 0.08, -6.75), Vector3(9.85, 0.08, -1.25),
	Vector3(-26.0, 0.08, 19.0), Vector3(-20.0, 0.08, 19.0),
	Vector3(19.1, 0.08, 19.3), Vector3(24.9, 0.08, 19.3),
	Vector3(-3.7, 0.08, 10.3), Vector3(-3.7, 0.08, 17.7),
]
## Every collision solid is at least this tall.
const SOLID_HEIGHT: float = 2.0

var _generated: Array[Node] = []


func _ready() -> void:
	build()


func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()
	var kit := MeshKit.new()
	_power_lines(kit)
	_three_wheeler(kit, THREE_WHEELER, PI)
	_bicycle(kit, BICYCLE)
	_clothes_line(kit)
	for pot: Vector3 in POTS:
		_flower_pot(kit, pot, POTS.find(pot))
	_coconut_stand(kit, COCONUT_STAND)
	var mesh := MeshInstance3D.new()
	mesh.name = "PropsMesh"
	mesh.mesh = kit.commit(VillagePalette.solid_material())
	_add(mesh)


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)


func _solid_box(center: Vector3, size: Vector3, turn: float = 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.transform = Transform3D(Basis(Vector3.UP, turn), center)
	_add(collision)


static func _ground(x: float, z: float) -> float:
	return TerrainShape.mesh_height(x, z)


## Where pole `index` stands (on the ground).
static func pole_position(index: int) -> Vector3:
	var z: float = POLE_Z[index]
	var x: float = TerrainShape.axis_x(z) + POLE_OFFSET
	return Vector3(x, _ground(x, z), z)


# --- Power lines -----------------------------------------------------------

func _power_lines(kit: MeshKit) -> void:
	var wood: Color = VillagePalette.shade(VillagePalette.Swatch.WOOD, 0.05)
	var wire: Color = VillagePalette.colour(VillagePalette.Swatch.SHADOW)
	var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var arm_ends: Array = []
	for index: int in POLE_Z.size():
		var base: Vector3 = pole_position(index)
		kit.column(Transform3D(Basis.IDENTITY, base), 6, 0.13, 0.1, POLE_HEIGHT, wood)
		var arm: Vector3 = base + Vector3.UP * ARM_HEIGHT
		kit.block(arm, Vector3(ARM_HALF * 2.0 + 0.2, 0.1, 0.1), wood)
		var ends: Array[Vector3] = []
		for side: float in [-1.0, 1.0]:
			var end: Vector3 = arm + Vector3(side * ARM_HALF, 0.12, 0)
			kit.column(Transform3D(Basis.IDENTITY, end + Vector3.DOWN * 0.07), 5, 0.04, 0.03, 0.12, white)
			ends.append(end + Vector3.UP * 0.05)
		arm_ends.append(ends)
		if TerrainShape.is_inside_play(base.x, base.z):
			var shape := CylinderShape3D.new()
			shape.radius = 0.15
			shape.height = POLE_HEIGHT
			var collision := CollisionShape3D.new()
			collision.shape = shape
			collision.position = base + Vector3.UP * POLE_HEIGHT * 0.5
			_add(collision)
	for index: int in POLE_Z.size() - 1:
		for side: int in 2:
			_wire(kit, arm_ends[index][side], arm_ends[index + 1][side], WIRE_SAG, wire)
	for drop: Dictionary in DROPS:
		var from: Vector3 = arm_ends[int(drop["pole"])][0]
		_wire(kit, from, drop["to"], 0.25, wire)
		kit.block(drop["to"], Vector3(0.08, 0.12, 0.08), white)


## A wire hanging between two points, sagging in the middle.
func _wire(kit: MeshKit, a: Vector3, b: Vector3, sag: float, colour: Color) -> void:
	var segments: int = 5
	var prev: Vector3 = a
	for k: int in range(1, segments + 1):
		var t: float = float(k) / float(segments)
		var p: Vector3 = a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		kit.beam(prev, p, 0.035, colour)
		prev = p


# --- Three-wheeler ---------------------------------------------------------

## An original three-wheeler: teal body with a cream stripe, a dark canvas
## canopy, one front wheel and two at the back. Front is local +Z.
func _three_wheeler(kit: MeshKit, at: Vector3, turn: float) -> void:
	var base := Transform3D(Basis(Vector3.UP, turn), at + Vector3.UP * _ground(at.x, at.z))
	var body: Color = VillagePalette.shade(VillagePalette.Swatch.WALL_TEAL, -0.12)
	var stripe: Color = VillagePalette.colour(VillagePalette.Swatch.WALL_CREAM)
	var canvas: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.12)
	var tyre: Color = VillagePalette.colour(VillagePalette.Swatch.SHADOW)
	var glass: Color = VillagePalette.shade(VillagePalette.Swatch.SHADOW, 0.3)
	var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var seat: Color = VillagePalette.shade(VillagePalette.Swatch.WOOD, -0.25)
	var parts: Array = [
		# centre, size, colour
		[Vector3(0, 0.34, -0.1), Vector3(1.2, 0.12, 2.3), tyre],          # floor
		[Vector3(0, 0.66, -0.62), Vector3(1.3, 0.56, 1.2), body],         # rear body
		[Vector3(0, 0.9, -0.62), Vector3(1.32, 0.07, 1.22), stripe],      # stripe
		[Vector3(0, 0.72, 1.02), Vector3(0.95, 0.85, 0.42), body],        # front cowl
		[Vector3(0, 1.16, 1.0), Vector3(0.95, 0.06, 0.46), stripe],
		[Vector3(0, 1.4, 0.86), Vector3(1.0, 0.5, 0.05), glass],          # windscreen
		[Vector3(0, 1.74, -0.08), Vector3(1.36, 0.08, 2.08), canvas],     # canopy top
		[Vector3(0, 1.28, -1.2), Vector3(1.32, 0.88, 0.06), canvas],      # canopy back
		[Vector3(0, 1.0, -0.72), Vector3(1.1, 0.14, 0.5), seat],          # back seat
		[Vector3(0, 1.3, -0.95), Vector3(1.1, 0.5, 0.1), seat],
		[Vector3(0, 0.98, 0.35), Vector3(0.36, 0.12, 0.4), seat],         # driver seat
		[Vector3(0, 0.42, 1.2), Vector3(0.36, 0.1, 0.4), body],           # mudguard
	]
	for part: Array in parts:
		kit.box(base * Transform3D(Basis.IDENTITY, part[0]), part[1], part[2])
	for corner: Vector2 in [Vector2(-0.64, 0.84), Vector2(0.64, 0.84), Vector2(-0.64, -1.17), Vector2(0.64, -1.17)]:
		kit.beam(base * Vector3(corner.x, 0.94, corner.y), base * Vector3(corner.x, 1.72, corner.y),
				0.05, canvas)
	kit.box(base * Transform3D(Basis.IDENTITY, Vector3(0, 1.28, 1.25)), Vector3(0.14, 0.12, 0.06), white)
	kit.beam(base * Vector3(-0.35, 1.2, 0.8), base * Vector3(0.35, 1.2, 0.8), 0.04, tyre)  # handlebar
	for wheel: Vector3 in [Vector3(0, 0.25, 1.05), Vector3(-0.62, 0.25, -0.78), Vector3(0.62, 0.25, -0.78)]:
		var axle := Basis(Vector3.BACK, PI * 0.5)
		kit.column(base * Transform3D(axle, wheel + Vector3(0.08, 0, 0)), 8, 0.25, 0.25, 0.16, tyre,
				VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.2))
	var centre: Vector3 = base * Vector3(0, SOLID_HEIGHT * 0.5, -0.05)
	_solid_box(centre, Vector3(1.4, SOLID_HEIGHT, 2.7), turn)


# --- Bicycle ---------------------------------------------------------------

## A black bicycle leaning on a wall to its north (-z), along x.
func _bicycle(kit: MeshKit, at: Vector3) -> void:
	var frame_colour: Color = VillagePalette.shade(VillagePalette.Swatch.SHADOW, 0.1)
	var tyre: Color = VillagePalette.colour(VillagePalette.Swatch.SHADOW)
	var steel: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.3)
	var lean := Transform3D(Basis(Vector3.RIGHT, -0.2), at + Vector3.UP * _ground(at.x, at.z))
	var radius: float = 0.33
	for wheel_x: float in [-0.52, 0.52]:
		var hub: Vector3 = Vector3(wheel_x, radius, 0)
		var spokes: int = 10
		for k: int in spokes:
			var a0: float = TAU * float(k) / float(spokes)
			var a1: float = TAU * float(k + 1) / float(spokes)
			kit.beam(lean * (hub + Vector3(cos(a0), sin(a0), 0) * radius),
					lean * (hub + Vector3(cos(a1), sin(a1), 0) * radius), 0.045, tyre)
		kit.beam(lean * (hub + Vector3(0, -radius, 0)), lean * (hub + Vector3(0, radius, 0)), 0.012, steel)
	var rear: Vector3 = Vector3(-0.52, radius, 0)
	var front: Vector3 = Vector3(0.52, radius, 0)
	var crank: Vector3 = Vector3(-0.05, 0.3, 0)
	var seat: Vector3 = Vector3(-0.22, 0.86, 0)
	var head: Vector3 = Vector3(0.38, 0.84, 0)
	for pair: Array in [[rear, crank], [rear, seat], [crank, seat], [crank, head], [seat, head], [head, front]]:
		kit.beam(lean * (pair[0] as Vector3), lean * (pair[1] as Vector3), 0.04, frame_colour)
	kit.beam(lean * (head + Vector3(0.0, 0.14, -0.25)), lean * (head + Vector3(0.0, 0.14, 0.25)), 0.03, steel)
	kit.beam(lean * head, lean * (head + Vector3(0, 0.14, 0)), 0.035, frame_colour)
	kit.box(lean * Transform3D(Basis.IDENTITY, seat + Vector3(0, 0.04, 0)), Vector3(0.24, 0.05, 0.1),
			VillagePalette.shade(VillagePalette.Swatch.WOOD, -0.3))


# --- Clothes line ----------------------------------------------------------

func _clothes_line(kit: MeshKit) -> void:
	var wood: Color = VillagePalette.colour(VillagePalette.Swatch.WOOD)
	var rope: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var tops: Array[Vector3] = []
	for post: Vector2 in CLOTHES_LINE:
		var base: Vector3 = Vector3(post.x, _ground(post.x, post.y), post.y)
		kit.block(base + Vector3(0, 1.05, 0), Vector3(0.1, 2.1, 0.1), wood)
		kit.block(base + Vector3(0, 1.98, 0), Vector3(0.1, 0.08, 0.5), wood)
		_solid_box(base + Vector3(0, SOLID_HEIGHT * 0.5 + 0.05, 0), Vector3(0.12, SOLID_HEIGHT + 0.1, 0.12))
		tops.append(base + Vector3(0, 1.97, 0))
	_wire(kit, tops[0], tops[1], 0.12, rope)
	# Washing: width, drop, colour, at a fraction along the line.
	var washing: Array = [
		[0.14, 0.9, 1.0, VillagePalette.colour(VillagePalette.Swatch.WALL_PINK)],
		[0.3, 0.6, 0.7, VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)],
		[0.48, 1.0, 1.05, VillagePalette.shade(VillagePalette.Swatch.WALL_TEAL, 0.1)],
		[0.66, 0.55, 0.6, VillagePalette.colour(VillagePalette.Swatch.WALL_CREAM)],
		[0.84, 0.7, 0.85, VillagePalette.shade(VillagePalette.Swatch.TILE_ROOF, 0.15)],
	]
	for item: Array in washing:
		var t: float = item[0]
		var hang: Vector3 = tops[0].lerp(tops[1], t) + Vector3.DOWN * 0.12 * 4.0 * t * (1.0 - t)
		var size: Vector3 = Vector3(0.02, item[2], item[1])
		kit.box(Transform3D(Basis.IDENTITY, hang + Vector3.DOWN * size.y * 0.5), size, item[3], true)


# --- Flower pots -----------------------------------------------------------

func _flower_pot(kit: MeshKit, at: Vector3, index: int) -> void:
	var pot := Transform3D(Basis.IDENTITY, at)
	kit.column(pot, 7, 0.14, 0.2, 0.3, VillagePalette.colour(VillagePalette.Swatch.TILE_ROOF),
			VillagePalette.shade(VillagePalette.Swatch.WOOD, -0.35))
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(0.24, 0.2, 0.24)), at + Vector3(0, 0.44, 0)),
			VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.15),
			VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.02))
	var blooms: Array[Color] = [
		VillagePalette.shade(VillagePalette.Swatch.WALL_PINK, -0.1),
		VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE),
		VillagePalette.shade(VillagePalette.Swatch.TILE_ROOF, 0.2),
	]
	var colour: Color = blooms[index % blooms.size()]
	for k: int in 4:
		var angle: float = TAU * float(k) / 4.0 + float(index)
		var p: Vector3 = at + Vector3(cos(angle) * 0.13, 0.58 + 0.03 * float(k % 2), sin(angle) * 0.13)
		kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.065), p), colour)


# --- King coconut stand ----------------------------------------------------

## A small wooden stand: a table with a pile of orange king coconuts and two
## bunches hanging from a bar. The front faces the road (-x).
func _coconut_stand(kit: MeshKit, at: Vector3) -> void:
	var base: Vector3 = at + Vector3.UP * _ground(at.x, at.z)
	var wood: Color = VillagePalette.shade(VillagePalette.Swatch.WOOD, 0.1)
	var nut: Color = VillagePalette.shade(VillagePalette.Swatch.TILE_ROOF, 0.28)
	var nut_top: Color = VillagePalette.shade(VillagePalette.Swatch.TILE_ROOF, 0.4)
	kit.block(base + Vector3(0, 0.8, 0), Vector3(0.7, 0.06, 1.0), wood)
	for dx: float in [-0.3, 0.3]:
		for dz: float in [-0.45, 0.45]:
			kit.block(base + Vector3(dx, 0.4, dz), Vector3(0.06, 0.8, 0.06), wood)
	# Frame at the back for the hanging bunches.
	for dz: float in [-0.48, 0.48]:
		kit.block(base + Vector3(0.32, 0.95, dz), Vector3(0.07, 1.9, 0.07), wood)
	kit.block(base + Vector3(0.32, 1.88, 0), Vector3(0.08, 0.08, 1.06), wood)
	# A pile on the table.
	var pile: Array[Vector3] = [
		Vector3(-0.1, 0.94, -0.3), Vector3(-0.1, 0.94, -0.06), Vector3(-0.1, 0.94, 0.18),
		Vector3(0.12, 0.94, -0.2), Vector3(0.12, 0.94, 0.05), Vector3(0.0, 1.12, -0.12),
		Vector3(0.0, 1.12, 0.1),
	]
	for p: Vector3 in pile:
		kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(0.11, 0.13, 0.11)), base + p), nut, nut_top)
	# One cut open, ready to drink.
	kit.column(Transform3D(Basis.IDENTITY, base + Vector3(-0.15, 0.83, 0.38)), 6, 0.1, 0.08, 0.2,
			nut, VillagePalette.colour(VillagePalette.Swatch.WALL_CREAM))
	# Two hanging bunches.
	for dz: float in [-0.26, 0.26]:
		var top: Vector3 = base + Vector3(0.32, 1.84, dz)
		kit.beam(top, top + Vector3.DOWN * 0.2, 0.03, wood)
		for k: int in 6:
			var angle: float = TAU * float(k) / 6.0
			var p: Vector3 = top + Vector3(cos(angle) * 0.12, -0.32 - 0.1 * float(k % 2), sin(angle) * 0.12)
			kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(0.1, 0.12, 0.1)), p), nut, nut_top)
	_solid_box(base + Vector3(0, SOLID_HEIGHT * 0.5, 0), Vector3(0.8, SOLID_HEIGHT, 1.1))
