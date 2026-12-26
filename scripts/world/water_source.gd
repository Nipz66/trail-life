class_name WaterSource
extends Interactable
## Free drinking water: a refill for the bottle and, when the bottle is full or
## missing, a drink straight from the tap. Unlimited, so a player with no money
## is never stuck. One press does one thing: refill first, drink when the
## bottle is already full. The village tap (step 8A) is built here from simple
## shapes (one mesh); a node in the group "water_sources" is wired to the HUD
## message line by the world.

signal used(message: String)

## The node origin sits at this height (the line-of-sight check aims there).
const ORIGIN_HEIGHT: float = 1.05
const SOLID_HEIGHT: float = 2.1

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
