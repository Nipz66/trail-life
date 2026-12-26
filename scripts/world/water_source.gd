class_name WaterSource
extends Interactable
## Free drinking water: a refill for the bottle and, when the bottle is full or
## missing, a drink straight from the tap. Unlimited, so a player with no money
## is never stuck. One press does one thing: refill first, drink when the
## bottle is already full. The village tap (step 8A) and the trail's hill
## spring with its bamboo spout (step 8B2) are built here from simple shapes
## (one mesh); a node in the group "water_sources" is wired to the HUD message
## line by the world.

signal used(message: String)

## The node origin sits at this height (the line-of-sight check aims there).
const ORIGIN_HEIGHT: float = 1.05
const SOLID_HEIGHT: float = 2.1

## Built as a hill spring (a mossy rock, a bamboo spout, a stone trough)
## instead of the village tap. Set before the node enters the tree.
@export var spring: bool = false

var _generated: Array[Node] = []


func _ready() -> void:
	build()


func get_prompt() -> String:
	if InventoryManager.has_bottle() and not InventoryManager.is_bottle_full():
		return "Refill your bottle"
	if not SurvivalManager.is_full(SurvivalManager.HYDRATION):
		return "Drink water"
	if InventoryManager.has_bottle():
		return "Water. Your bottle is full."
	return "Water. You are not thirsty."


func interact(by: Node3D) -> void:
	super.interact(by)
	used.emit(drink_or_refill())


## Does one thing and says what happened. Public so tests can call it.
func drink_or_refill() -> String:
	if InventoryManager.has_bottle() and not InventoryManager.is_bottle_full():
		InventoryManager.set_bottle_full(true)
		return "You refilled your bottle."
	if not SurvivalManager.is_full(SurvivalManager.HYDRATION):
		var amount: int = int(SurvivalManager.settings.drink_from_source)
		SurvivalManager.apply_effects(0, 0, amount)
		return "You drank some water. Hydration +%d." % amount
	if InventoryManager.has_bottle():
		return "Your bottle is full and you are not thirsty."
	return "You are not thirsty."


func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()
	if spring:
		_build_spring()
		return
	var kit := MeshKit.new()
	var concrete: Color = VillagePalette.colour(VillagePalette.Swatch.TIN_ROOF)
	var wood: Color = VillagePalette.colour(VillagePalette.Swatch.WOOD)
	var pipe: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var water: Color = VillagePalette.shade(VillagePalette.Swatch.WALL_TEAL, 0.25)
	var roof: Color = VillagePalette.colour(VillagePalette.Swatch.TILE_ROOF)
	var base: float = -ORIGIN_HEIGHT
	# Basin: a low concrete box with water in it, a post behind, a small roof.
	kit.block(Vector3(0, base + 0.22, 0.05), Vector3(0.7, 0.44, 0.6), concrete)
	kit.block(Vector3(0, base + 0.445, 0.05), Vector3(0.5, 0.02, 0.4), water)
	kit.block(Vector3(0, base + SOLID_HEIGHT * 0.5, -0.22), Vector3(0.14, SOLID_HEIGHT, 0.14), wood)
	kit.block(Vector3(0, base + SOLID_HEIGHT - 0.04, -0.12), Vector3(0.7, 0.08, 0.55), roof)
	# Pipe down the post and a spout over the basin, with a tap handle.
	kit.block(Vector3(0, base + 1.0, -0.11), Vector3(0.06, 1.2, 0.06), pipe)
	kit.block(Vector3(0, base + 0.78, 0.0), Vector3(0.06, 0.06, 0.26), pipe)
	kit.block(Vector3(0, base + 0.84, -0.04), Vector3(0.16, 0.04, 0.04), pipe)
	var mesh := MeshInstance3D.new()
	mesh.name = "TapMesh"
	mesh.mesh = kit.commit(VillagePalette.solid_material())
	add_child(mesh)
	_generated.append(mesh)
	# One solid, as tall as the post, so nothing becomes a ledge.
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.74, SOLID_HEIGHT, 0.7)
	var collision := CollisionShape3D.new()
	collision.name = "TapCollision"
	collision.shape = shape
	collision.position = Vector3(0, 0, 0)
	add_child(collision)
	_generated.append(collision)


## A hill spring: water from a bamboo spout set into a mossy rock, falling
## into a stone trough (the front, local +Z). Only the rock is solid; it is
## taller than the solid, and the trough is low enough to walk through.
func _build_spring() -> void:
	var kit := MeshKit.new()
	var base: float = -ORIGIN_HEIGHT
	var rock: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.1)
	var moss: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.08)
	var stone: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.08)
	var bamboo: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.2)
	var bamboo_ring: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.1)
	var water: Color = VillagePalette.shade(VillagePalette.Swatch.WALL_TEAL, 0.3)
	kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.15, 1.4, 0.85)), Vector3(0, base + 0.95, -0.6)),
			rock, moss)
	kit.ball(Transform3D(Basis(Vector3.UP, 0.7).scaled(Vector3(0.6, 0.5, 0.5)), Vector3(0.85, base + 0.3, -0.25)),
			rock, moss)
	kit.ball(Transform3D(Basis(Vector3.UP, -0.4).scaled(Vector3(0.5, 0.42, 0.45)), Vector3(-0.8, base + 0.25, -0.2)),
			rock, moss)
	# The trough: a low stone box with water in it.
	kit.block(Vector3(0, base + 0.2, 0.32), Vector3(0.9, 0.4, 0.5), stone)
	kit.block(Vector3(0, base + 0.405, 0.32), Vector3(0.72, 0.02, 0.34), water)
	# The bamboo spout, from the rock out over the trough, and its trickle.
	var root: Vector3 = Vector3(0, base + 1.02, -0.12)
	var tip: Vector3 = Vector3(0, base + 0.9, 0.36)
	kit.beam(root, tip, 0.085, bamboo)
	kit.beam(root.lerp(tip, 0.45) + Vector3(0, 0.0, -0.02), root.lerp(tip, 0.52), 0.1, bamboo_ring)
	kit.block(Vector3(0, base + 0.66, 0.38), Vector3(0.035, 0.46, 0.035), water)
	var mesh := MeshInstance3D.new()
	mesh.name = "SpringMesh"
	mesh.mesh = kit.commit(VillagePalette.solid_material())
	add_child(mesh)
	_generated.append(mesh)
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.7, SOLID_HEIGHT, 0.5)
	var collision := CollisionShape3D.new()
	collision.name = "SpringCollision"
	collision.shape = shape
	collision.position = Vector3(0, base + SOLID_HEIGHT * 0.5, -0.6)
	add_child(collision)
	_generated.append(collision)
