@tool
class_name Railway
extends StaticBody3D
## The hill-country railway: a low ballast bed with gentle sides (walkable, no
## step), sleepers almost flush with it, broad-gauge rails, a plank level
## crossing at the road, crossing signs and a tunnel mouth at each end in the
## hills outside the map. Runs east-west along z = TerrainShape.RAIL_Z.
## Only the ballast bed (and the sign posts) collide; rails stand 12 cm
## proud and are visual only, so the player never catches on them.

const BED_TOP: float = 0.3
const BED_TOP_HALF: float = 1.4
const BED_BOTTOM_HALF: float = 2.4
const GAUGE: float = 1.676
const SLEEPER_SPACING: float = 0.75
const CROSSING_HALF: float = 2.6

var _generated: Array[Node] = []


func _ready() -> void:
	build()


func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()

	var z: float = TerrainShape.RAIL_Z
	var x_end: float = TerrainShape.RAIL_TUNNEL_X
	var kit := MeshKit.new()
	var ballast: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.15)
	var wood: Color = VillagePalette.shade(VillagePalette.Swatch.WOOD, -0.2)
	var steel: Color = VillagePalette.shade(VillagePalette.Swatch.ROAD, 0.25)

	# Ballast bed: a long trapezoid prism, drawn and collided the same.
	var points: Array[Vector3] = []
	for x: float in [-x_end, x_end]:
		points.append(Vector3(x, -0.1, z - BED_BOTTOM_HALF))
		points.append(Vector3(x, BED_TOP, z - BED_TOP_HALF))
		points.append(Vector3(x, BED_TOP, z + BED_TOP_HALF))
		points.append(Vector3(x, -0.1, z + BED_BOTTOM_HALF))
	kit.quad(points[1], points[2], points[6], points[5], ballast, Vector3.UP)
	kit.quad(points[0], points[1], points[5], points[4], ballast.darkened(0.08), Vector3(0, 1, -1))
	kit.quad(points[2], points[3], points[7], points[6], ballast.darkened(0.08), Vector3(0, 1, 1))
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array(points)
	var collision := CollisionShape3D.new()
	collision.shape = hull
	_add(collision)

	# Sleepers (2 cm above the bed) and rails.
	var x_s: float = -x_end + 0.5
	while x_s < x_end - 0.5:
		if absf(x_s) > CROSSING_HALF:
			kit.block(Vector3(x_s, BED_TOP + 0.01, z), Vector3(0.24, 0.06, 2.5), wood)
		x_s += SLEEPER_SPACING
	for side: float in [-1.0, 1.0]:
		kit.block(Vector3(0, BED_TOP + 0.08, z + side * GAUGE * 0.5),
				Vector3(x_end * 2.0, 0.12, 0.08), steel)

	# Level crossing: planks between and beside the rails.
	kit.block(Vector3(0, BED_TOP + 0.05, z), Vector3(CROSSING_HALF * 2.0, 0.1, GAUGE - 0.16),
			VillagePalette.colour(VillagePalette.Swatch.WOOD))
	for side: float in [-1.0, 1.0]:
		kit.block(Vector3(0, BED_TOP + 0.05, z + side * (GAUGE * 0.5 + 0.45)),
				Vector3(CROSSING_HALF * 2.0, 0.1, 0.75), VillagePalette.colour(VillagePalette.Swatch.WOOD))

	_crossing_sign(kit, Vector3(-3.6, 0, z + 4.5))
	_crossing_sign(kit, Vector3(3.6, 0, z - 4.5))
	for side: float in [-1.0, 1.0]:
		_tunnel_mouth(kit, Vector3(side * x_end, 0, z), side)

	var mesh := MeshInstance3D.new()
	mesh.name = "RailwayMesh"
	mesh.mesh = kit.commit(VillagePalette.solid_material())
	_add(mesh)


## A white post with a crossed board (red and white).
func _crossing_sign(kit: MeshKit, base: Vector3) -> void:
	var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var red: Color = VillagePalette.colour(VillagePalette.Swatch.TILE_ROOF)
	kit.block(base + Vector3(0, 1.3, 0), Vector3(0.12, 2.6, 0.12), white)
	for angle: float in [PI / 4.0, -PI / 4.0]:
		var basis := Basis(Vector3.BACK, angle)
		kit.box(Transform3D(basis, base + Vector3(0, 2.35, 0.08)), Vector3(1.2, 0.18, 0.04), red)
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.12, 2.6, 0.12)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = base + Vector3(0, 1.3, 0)
	_add(collision)


## A stone arch with a dark opening, set into the hillside.
func _tunnel_mouth(kit: MeshKit, base: Vector3, side: float) -> void:
	var stone: Color = VillagePalette.colour(VillagePalette.Swatch.TIN_ROOF)
	var dark: Color = VillagePalette.colour(VillagePalette.Swatch.SHADOW)
	kit.block(base + Vector3(side * 0.5, 2.75, -3.0), Vector3(1.0, 5.5, 1.6), stone)
	kit.block(base + Vector3(side * 0.5, 2.75, 3.0), Vector3(1.0, 5.5, 1.6), stone)
	kit.block(base + Vector3(side * 0.5, 5.0, 0), Vector3(1.0, 1.4, 7.6), stone)
	kit.block(base + Vector3(side * 6.0, 2.2, 0), Vector3(10.0, 4.4, 4.4), dark)
	kit.block(base + Vector3(side * 6.0, 8.0, 0), Vector3(10.0, 7.2, 12.0),
			VillagePalette.shade(VillagePalette.Swatch.TEA, -0.1))


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)
