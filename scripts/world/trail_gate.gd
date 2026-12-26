@tool
class_name TrailGate
extends StaticBody3D
## The closed trail gate at the north end of the village: two stone pillars,
## a wooden double gate, and stone walls that run to the map edge so the gate
## cannot be walked around. Walls stand 2.4 m above the gate's base and reach
## below the ground, so the 1.5 m jump never clears them. The gate leaves
## themselves are a separate MapExit child: E starts the trail (with a warning
## first if the player carries no water). The gate faces local +Z; its origin
## sits on the trail.

const PILLAR_X: float = 1.6
const WALL_END_X: float = 8.0
const WALL_HEIGHT: float = 2.4
const WALL_DEPTH_BELOW: float = 1.5
## How far the side walls run back (local -Z) to meet the map edge.
@export var return_length: float = 3.5

var _generated: Array[Node] = []


func _ready() -> void:
	build()


func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()

	var kit := MeshKit.new()
	var stone: Color = VillagePalette.colour(VillagePalette.Swatch.TIN_ROOF)
	var stone_top: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.15)
	var wood: Color = VillagePalette.colour(VillagePalette.Swatch.WOOD)
	var bottom: float = -WALL_DEPTH_BELOW

	for side: float in [-1.0, 1.0]:
		# Pillar with a cap.
		_solid(kit, Vector3(side * PILLAR_X, (2.8 + bottom) * 0.5, 0),
				Vector3(0.7, 2.8 - bottom, 0.7), stone)
		kit.block(Vector3(side * PILLAR_X, 2.88, 0), Vector3(0.85, 0.16, 0.85), stone_top)
		# Side wall and its return to the map edge.
		var wall_len: float = WALL_END_X - PILLAR_X - 0.35
		_solid(kit, Vector3(side * (PILLAR_X + 0.35 + wall_len * 0.5), (WALL_HEIGHT + bottom) * 0.5, 0),
				Vector3(wall_len, WALL_HEIGHT - bottom, 0.5), stone)
		_solid(kit, Vector3(side * (WALL_END_X - 0.25), (WALL_HEIGHT + bottom) * 0.5, -return_length * 0.5),
				Vector3(0.5, WALL_HEIGHT - bottom, return_length + 0.5), stone)

	# Wooden gate leaves: rails and slats (collision is on the Interactable).
	var gate_w: float = PILLAR_X * 2.0 - 0.7
	for rail_y: float in [0.35, 1.05, 1.75]:
		kit.block(Vector3(0, rail_y, 0), Vector3(gate_w, 0.12, 0.08), wood)
	var x: float = -gate_w * 0.5 + 0.1
	while x <= gate_w * 0.5 - 0.05:
		kit.block(Vector3(x, 1.0, 0.06), Vector3(0.1, 1.95, 0.05), wood)
		x += 0.28
	kit.block(Vector3(0, 1.05, 0.1), Vector3(0.08, 1.9, 0.04),
			VillagePalette.shade(VillagePalette.Swatch.WOOD, -0.25))

	var mesh := MeshInstance3D.new()
	mesh.name = "GateMesh"
	mesh.mesh = kit.commit(VillagePalette.solid_material())
	_add(mesh)


func _solid(kit: MeshKit, center: Vector3, size: Vector3, colour: Color) -> void:
	kit.block(center, size, colour)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = center
	_add(collision)


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)
