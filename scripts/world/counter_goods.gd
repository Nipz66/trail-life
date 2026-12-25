@tool
class_name CounterGoods
extends Node3D
## Goods standing on a counter top, built as one mesh with no collision (so
## the counter's own collision and interaction are unchanged). Place it as a
## child of the counter at the height of the counter top; the counter runs
## along local x, about 3 m long and 0.8 m deep.

enum Kind { CAFE, KADE }

@export var kind: Kind = Kind.CAFE:
	set(value):
		kind = value
		if is_node_ready():
			build()

var _generated: Array[Node] = []


func _ready() -> void:
	build()


func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()
	var kit := MeshKit.new()
	if kind == Kind.CAFE:
		_cafe(kit)
	else:
		_kade(kit)
	var mesh := MeshInstance3D.new()
	mesh.name = "GoodsMesh"
	mesh.mesh = kit.commit(VillagePalette.solid_material())
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	_generated.append(mesh)


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


## A tea urn, a teapot with cups, a plate of buns and a tray of short eats.
func _cafe(kit: MeshKit) -> void:
	var metal: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.35)
	var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var bun: Color = VillagePalette.shade(VillagePalette.Swatch.WALL_CREAM, -0.18)
	var fried: Color = VillagePalette.shade(VillagePalette.Swatch.TILE_ROOF, 0.22)
	var dark: Color = VillagePalette.colour(VillagePalette.Swatch.SHADOW)
	# Tea urn with a tap.
	kit.column(_at(-1.1, 0, -0.12), 8, 0.16, 0.16, 0.45, metal, metal.lightened(0.1))
	kit.column(_at(-1.1, 0.45, -0.12), 8, 0.1, 0.04, 0.08, dark)
	kit.block(Vector3(-1.1, 0.1, 0.08), Vector3(0.05, 0.05, 0.1), dark)
	# Teapot: body, lid, spout and handle.
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(0.14, 0.11, 0.14)), Vector3(-0.55, 0.11, 0.05)),
			metal, metal.lightened(0.1))
	kit.column(_at(-0.55, 0.2, 0.05), 6, 0.06, 0.02, 0.05, metal)
	kit.beam(Vector3(-0.43, 0.1, 0.05), Vector3(-0.32, 0.2, 0.05), 0.035, metal)
	kit.beam(Vector3(-0.69, 0.16, 0.05), Vector3(-0.7, 0.05, 0.05), 0.03, dark)
	# Cups on saucers.
	for k: int in 4:
		var x: float = -0.15 + 0.15 * float(k)
		kit.column(_at(x, 0, 0.16), 6, 0.065, 0.065, 0.012, white)
		kit.column(_at(x, 0.012, 0.16), 6, 0.04, 0.048, 0.07, white,
				VillagePalette.shade(VillagePalette.Swatch.WOOD, -0.1))
	# A plate of buns.
	kit.column(_at(0.72, 0, 0.0), 8, 0.22, 0.22, 0.02, white)
	for p: Vector3 in [Vector3(0.64, 0.05, -0.08), Vector3(0.8, 0.05, -0.06), Vector3(0.7, 0.05, 0.1),
			Vector3(0.84, 0.05, 0.08), Vector3(0.74, 0.11, 0.01)]:
		kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(0.07, 0.05, 0.07)), p), bun, bun.lightened(0.1))
	# A tray of short eats.
	kit.block(Vector3(1.18, 0.015, -0.05), Vector3(0.36, 0.03, 0.26), VillagePalette.shade(VillagePalette.Swatch.WOOD, 0.2))
	for k: int in 6:
		var p: Vector3 = Vector3(1.06 + 0.11 * float(k % 3), 0.06, -0.12 + 0.13 * float(k / 3))
		kit.ball(Transform3D(Basis(Vector3.UP, float(k)).scaled(Vector3(0.06, 0.035, 0.045)), p), fried)


## Sweet jars, a bunch of bananas, biscuit packets and a row of tins.
func _kade(kit: MeshKit) -> void:
	var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var sweets: Array[Color] = [
		VillagePalette.colour(VillagePalette.Swatch.WALL_PINK),
		VillagePalette.shade(VillagePalette.Swatch.WALL_TEAL, 0.1),
		VillagePalette.shade(VillagePalette.Swatch.TILE_ROOF, 0.2),
	]
	for k: int in 3:
		var x: float = -1.05 + 0.26 * float(k)
		kit.column(_at(x, 0, -0.12), 8, 0.1, 0.1, 0.24, sweets[k], sweets[k].lightened(0.2))
		kit.column(_at(x, 0.24, -0.12), 8, 0.105, 0.105, 0.05, white)
	# Bananas: a fan of curved fingers on a stalk.
	var banana: Color = VillagePalette.shade(VillagePalette.Swatch.WALL_CREAM, -0.04)
	var stalk: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.2)
	kit.beam(Vector3(-0.2, 0.05, 0.0), Vector3(0.05, 0.05, 0.0), 0.05, stalk)
	for k: int in 6:
		var angle: float = -0.7 + 0.28 * float(k)
		var dir: Vector3 = Vector3(cos(angle), 0, sin(angle))
		var p: Vector3 = Vector3(0.05, 0.05 + 0.04 * float(k % 2), 0) + dir * 0.14
		var basis := Basis(Vector3.UP, -angle).scaled(Vector3(0.15, 0.04, 0.045))
		kit.ball(Transform3D(basis, p), banana, banana.lightened(0.12))
	# Biscuit packets, stacked.
	var packets: Array[Color] = [
		VillagePalette.shade(VillagePalette.Swatch.WALL_TEAL, -0.05),
		VillagePalette.colour(VillagePalette.Swatch.TILE_ROOF),
		VillagePalette.colour(VillagePalette.Swatch.WALL_CREAM),
	]
	for k: int in 3:
		kit.block(Vector3(0.55, 0.03 + 0.06 * float(k), -0.12 + 0.02 * float(k)),
				Vector3(0.24, 0.055, 0.15), packets[k])
	kit.block(Vector3(0.6, 0.03, 0.14), Vector3(0.24, 0.055, 0.15), packets[1])
	# A row of tins.
	for k: int in 4:
		var colour: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.35) if k % 2 == 0 \
				else VillagePalette.shade(VillagePalette.Swatch.TILE_ROOF, -0.05)
		kit.column(_at(0.95 + 0.12 * float(k), 0, 0.0), 7, 0.05, 0.05, 0.12, colour, colour.lightened(0.2))
