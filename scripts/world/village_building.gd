@tool
class_name VillageBuilding
extends StaticBody3D
## A hill-country building made of simple shapes: painted walls on a dark
## plinth, a hip roof (clay tile or tin) or a tin shed roof, an optional front
## veranda with a red cement floor and white posts, and an optional open shop
## front (shelves of goods behind an opening; a counter is placed in front of
## it by the scene). Builds one mesh (one draw call) and simple collision when
## it enters the tree. The front is local +Z. Not enterable: the core is one
## solid box, so the shop opening is closed off by it as well.

enum Roof { TILE_HIP, TIN_HIP, TIN_SHED }

## Veranda floors stay this low so the player walks onto them (no step).
const VERANDA_FLOOR: float = 0.08
const WALL_THICKNESS: float = 0.2
const EAVE_OVERHANG: float = 0.45
const SHOP_SILL: float = 1.0
const SHOP_LINTEL: float = 2.3

@export var width: float = 6.5:
	set(value):
		width = value
		_queue_build()
@export var depth: float = 5.5:
	set(value):
		depth = value
		_queue_build()
@export var wall_height: float = 2.8:
	set(value):
		wall_height = value
		_queue_build()
@export var wall: VillagePalette.Swatch = VillagePalette.Swatch.WALL_CREAM:
	set(value):
		wall = value
		_queue_build()
@export var roof: Roof = Roof.TILE_HIP:
	set(value):
		roof = value
		_queue_build()
## 0 means no veranda.
@export var veranda_depth: float = 2.0:
	set(value):
		veranda_depth = value
		_queue_build()
## Over 0: an open shop front of this width in the front wall.
@export var shop_front_width: float = 0.0:
	set(value):
		shop_front_width = value
		_queue_build()
## A black water tank on a stand behind the building.
@export var water_tank: bool = false:
	set(value):
		water_tank = value
		_queue_build()

var _generated: Array[Node] = []
var _build_queued: bool = false


func _ready() -> void:
	build()


func _queue_build() -> void:
	if not is_node_ready() or _build_queued:
		return
	_build_queued = true
	build.call_deferred()


func build() -> void:
	_build_queued = false
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()

	var kit := MeshKit.new()
	var wall_colour: Color = VillagePalette.colour(wall)
	var half_w: float = width * 0.5
	var half_d: float = depth * 0.5

	# Core: plinth, walls, a white band under the eaves.
	kit.block(Vector3(0, 0.2, 0), Vector3(width + 0.06, 0.4, depth + 0.06),
			VillagePalette.shade(wall, -0.45))
	_walls(kit, wall_colour)
	kit.block(Vector3(0, wall_height - 0.09, 0), Vector3(width + 0.04, 0.18, depth + 0.04),
			VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE))
	_add_box_collision(Vector3(0, wall_height * 0.5, 0), Vector3(width, wall_height, depth))

	if shop_front_width > 0.0:
		_shop_front(kit)
	else:
		_door_and_windows(kit, half_w, half_d)
	_side_windows(kit, half_w)

	if veranda_depth > 0.0:
		_veranda(kit, half_w, half_d)
	match roof:
		Roof.TILE_HIP:
			_hip_roof(kit, VillagePalette.colour(VillagePalette.Swatch.TILE_ROOF), 0.55)
		Roof.TIN_HIP:
			_hip_roof(kit, VillagePalette.colour(VillagePalette.Swatch.TIN_ROOF), 0.3)
		Roof.TIN_SHED:
			_shed_roof(kit, half_w, half_d)
	if water_tank:
		_water_tank(kit, half_w, half_d)

	var mesh := MeshInstance3D.new()
	mesh.name = "BuildingMesh"
	mesh.mesh = kit.commit(VillagePalette.solid_material())
	_add(mesh)


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)


func _add_box_collision(center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.transform = Transform3D(basis, center)
	_add(collision)


func _walls(kit: MeshKit, colour: Color) -> void:
	var t: float = WALL_THICKNESS
	var h: float = wall_height
	var half_w: float = width * 0.5
	var half_d: float = depth * 0.5
	kit.block(Vector3(0, h * 0.5, -half_d + t * 0.5), Vector3(width, h, t), colour)
	kit.block(Vector3(-half_w + t * 0.5, h * 0.5, 0), Vector3(t, h, depth), colour)
	kit.block(Vector3(half_w - t * 0.5, h * 0.5, 0), Vector3(t, h, depth), colour)
	var front_z: float = half_d - t * 0.5
	if shop_front_width <= 0.0:
		kit.block(Vector3(0, h * 0.5, front_z), Vector3(width, h, t), colour)
		return
	# Front wall around the shop opening.
	var side_w: float = (width - shop_front_width) * 0.5
	var side_x: float = (shop_front_width + side_w) * 0.5
	kit.block(Vector3(-side_x, h * 0.5, front_z), Vector3(side_w, h, t), colour)
	kit.block(Vector3(side_x, h * 0.5, front_z), Vector3(side_w, h, t), colour)
	kit.block(Vector3(0, (SHOP_LINTEL + h) * 0.5, front_z),
			Vector3(shop_front_width, h - SHOP_LINTEL, t), colour)
	kit.block(Vector3(0, SHOP_SILL * 0.5, front_z), Vector3(shop_front_width, SHOP_SILL, t), colour)


func _door_and_windows(kit: MeshKit, half_w: float, half_d: float) -> void:
	var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var wood: Color = VillagePalette.colour(VillagePalette.Swatch.WOOD)
	var glass: Color = VillagePalette.colour(VillagePalette.Swatch.SHADOW)
	var z: float = half_d
	var door_x: float = -width * 0.18
	kit.block(Vector3(door_x, 1.1, z + 0.02), Vector3(1.2, 2.2, 0.04), white)
	kit.block(Vector3(door_x, 1.05, z + 0.05), Vector3(0.95, 2.05, 0.04), wood)
	for window_x: float in [width * 0.24, -half_w + 0.75]:
		if absf(window_x - door_x) < 1.3:
			continue
		_window(kit, Vector3(window_x, 1.55, z), Vector3.BACK, white, glass)


func _side_windows(kit: MeshKit, half_w: float) -> void:
	var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var glass: Color = VillagePalette.colour(VillagePalette.Swatch.SHADOW)
	if depth < 3.5:
		return
	_window(kit, Vector3(-half_w, 1.55, 0), Vector3.LEFT, white, glass)
	_window(kit, Vector3(half_w, 1.55, 0), Vector3.RIGHT, white, glass)


## A white frame with dark glass and teal shutters, on a wall facing `out`.
func _window(kit: MeshKit, center: Vector3, out: Vector3, frame: Color, glass: Color) -> void:
	var across: Vector3 = Vector3.UP.cross(out).normalized()
	var basis := Basis(across, Vector3.UP, out)
	kit.box(Transform3D(basis, center + out * 0.02), Vector3(1.15, 1.3, 0.04), frame)
	kit.box(Transform3D(basis, center + out * 0.05), Vector3(0.85, 1.0, 0.04), glass)
	var shutter: Color = VillagePalette.colour(VillagePalette.Swatch.WALL_TEAL) \
			if wall != VillagePalette.Swatch.WALL_TEAL \
			else VillagePalette.colour(VillagePalette.Swatch.WOOD)
	for side: float in [-1.0, 1.0]:
		kit.box(Transform3D(basis, center + out * 0.04 + across * side * 0.85),
				Vector3(0.45, 1.15, 0.05), shutter)


func _shop_front(kit: MeshKit) -> void:
	var half_d: float = depth * 0.5
	var inner_back: float = -half_d + WALL_THICKNESS
	var wood: Color = VillagePalette.colour(VillagePalette.Swatch.WOOD)
	var dark: Color = VillagePalette.colour(VillagePalette.Swatch.SHADOW)
	var goods: Array[Color] = [
		VillagePalette.colour(VillagePalette.Swatch.TILE_ROOF),
		VillagePalette.colour(VillagePalette.Swatch.WALL_TEAL),
		VillagePalette.colour(VillagePalette.Swatch.WALL_CREAM),
		VillagePalette.colour(VillagePalette.Swatch.WALL_PINK),
		VillagePalette.colour(VillagePalette.Swatch.TEA),
	]
	var inner_w: float = width - 2.0 * WALL_THICKNESS
	# Dark interior, so the opening reads as a room.
	kit.quad(Vector3(-inner_w * 0.5, 0.02, inner_back), Vector3(inner_w * 0.5, 0.02, inner_back),
			Vector3(inner_w * 0.5, 0.02, half_d), Vector3(-inner_w * 0.5, 0.02, half_d),
			VillagePalette.shade(VillagePalette.Swatch.WOOD, -0.3), Vector3.UP)
	kit.quad(Vector3(-inner_w * 0.5, wall_height - 0.2, inner_back),
			Vector3(inner_w * 0.5, wall_height - 0.2, inner_back),
			Vector3(inner_w * 0.5, wall_height - 0.2, half_d),
			Vector3(-inner_w * 0.5, wall_height - 0.2, half_d), dark, Vector3.DOWN)
	# Shelves of goods on the back wall.
	var shelf_w: float = minf(inner_w - 0.2, shop_front_width + 0.6)
	var index: int = 0
	for shelf_y: float in [0.85, 1.4, 1.95]:
		kit.block(Vector3(0, shelf_y, inner_back + 0.2), Vector3(shelf_w, 0.05, 0.4), wood)
		var x: float = -shelf_w * 0.5 + 0.2
		while x < shelf_w * 0.5 - 0.2:
			var size: Vector3 = Vector3(0.28, 0.22 + 0.08 * float(index % 3), 0.28)
			kit.block(Vector3(x, shelf_y + 0.025 + size.y * 0.5, inner_back + 0.2), size,
					goods[index % goods.size()])
			x += 0.36
			index += 1


func _veranda(kit: MeshKit, half_w: float, half_d: float) -> void:
	var floor_colour: Color = VillagePalette.shade(VillagePalette.Swatch.TILE_ROOF, -0.2)
	var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var v: float = veranda_depth
	var floor_center: Vector3 = Vector3(0, VERANDA_FLOOR * 0.5, half_d + v * 0.5)
	var floor_size: Vector3 = Vector3(width, VERANDA_FLOOR, v)
	kit.block(floor_center, floor_size, floor_colour)
	_add_box_collision(floor_center, floor_size)
	if roof == Roof.TIN_SHED:
		return  # the shed roof itself covers the veranda (no posts)
	# Posts along the front edge, under a lean-to roof.
	var front_height: float = wall_height - 0.35
	var post_z: float = half_d + v - 0.15
	var post_count: int = maxi(2, int(round(width / 2.6)) + 1)
	for k: int in post_count:
		var x: float = lerpf(-half_w + 0.15, half_w - 0.15, float(k) / float(post_count - 1))
		var post_height: float = front_height - VERANDA_FLOOR
		var center: Vector3 = Vector3(x, VERANDA_FLOOR + post_height * 0.5, post_z)
		kit.block(center, Vector3(0.18, post_height, 0.18), white)
		_add_box_collision(center, Vector3(0.18, post_height, 0.18))
	var run: float = v + 0.35
	var drop: float = wall_height - front_height
	var length: float = sqrt(run * run + drop * drop)
	var tilt := Basis(Vector3.RIGHT, atan2(drop, run))
	var roof_center: Vector3 = Vector3(0, wall_height - drop * 0.5 + 0.04, half_d + run * 0.5)
	var roof_colour: Color = VillagePalette.colour(VillagePalette.Swatch.TIN_ROOF) \
			if roof == Roof.TIN_HIP else VillagePalette.colour(VillagePalette.Swatch.TILE_ROOF)
	kit.box(Transform3D(tilt, roof_center), Vector3(width + 0.3, 0.07, length), roof_colour, true)
	_add_box_collision(roof_center, Vector3(width + 0.3, 0.07, length), tilt)


## A hip roof over the core: two sloped trapezoids and two sloped triangles,
## with a dark underside. `pitch` is rise per metre of half-width.
func _hip_roof(kit: MeshKit, colour: Color, pitch: float) -> void:
	var y: float = wall_height
	var ax: float = width * 0.5 + EAVE_OVERHANG
	var az: float = depth * 0.5 + EAVE_OVERHANG
	var rise: float = minf(ax, az) * pitch
	var top: float = y + rise
	var c00: Vector3 = Vector3(-ax, y, -az)
	var c10: Vector3 = Vector3(ax, y, -az)
	var c11: Vector3 = Vector3(ax, y, az)
	var c01: Vector3 = Vector3(-ax, y, az)
	var dark: Color = colour.darkened(0.35)
	var lit: Color = colour
	var shaded: Color = colour.darkened(0.08)
	var r0: Vector3
	var r1: Vector3
	if ax >= az:
		r0 = Vector3(-(ax - az), top, 0)
		r1 = Vector3(ax - az, top, 0)
		kit.quad(c01, c11, r1, r0, lit, Vector3(0, 1, 1))
		kit.quad(c00, c10, r1, r0, shaded, Vector3(0, 1, -1))
		kit.tri(c00, c01, r0, shaded, Vector3(-1, 1, 0))
		kit.tri(c10, c11, r1, lit, Vector3(1, 1, 0))
	else:
		r0 = Vector3(0, top, -(az - ax))
		r1 = Vector3(0, top, az - ax)
		kit.quad(c10, c11, r1, r0, lit, Vector3(1, 1, 0))
		kit.quad(c00, c01, r1, r0, shaded, Vector3(-1, 1, 0))
		kit.tri(c00, c10, r0, shaded, Vector3(0, 1, -1))
		kit.tri(c01, c11, r1, lit, Vector3(0, 1, 1))
	kit.quad(c00, c10, c11, c01, dark, Vector3.DOWN)
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([c00, c10, c11, c01, r0, r1])
	var collision := CollisionShape3D.new()
	collision.shape = hull
	_add(collision)


## A tin roof sloping from the back down to the front, covering the veranda.
func _shed_roof(kit: MeshKit, half_w: float, half_d: float) -> void:
	var colour: Color = VillagePalette.colour(VillagePalette.Swatch.TIN_ROOF)
	var back_z: float = -half_d - 0.3
	var front_z: float = half_d + veranda_depth + 0.2
	var back_y: float = wall_height + 0.6
	var front_y: float = wall_height
	var run: float = front_z - back_z
	var drop: float = back_y - front_y
	var tilt := Basis(Vector3.RIGHT, atan2(drop, run))
	var center: Vector3 = Vector3(0, (back_y + front_y) * 0.5 + 0.04, (back_z + front_z) * 0.5)
	var size: Vector3 = Vector3(width + 0.4, 0.07, sqrt(run * run + drop * drop))
	kit.box(Transform3D(tilt, center), size, colour, true)
	_add_box_collision(center, size, tilt)
	# Fill the gap between the walls and the sloped roof.
	var wall_colour: Color = VillagePalette.colour(wall)
	var slope: float = drop / run
	var y_at_front_wall: float = back_y - slope * (half_d - back_z)
	var y_at_back_wall: float = back_y - slope * (-half_d - back_z)
	for side: float in [-1.0, 1.0]:
		var x: float = side * half_w
		kit.quad(Vector3(x, wall_height, -half_d), Vector3(x, y_at_back_wall, -half_d),
				Vector3(x, y_at_front_wall, half_d), Vector3(x, wall_height, half_d),
				wall_colour, Vector3(side, 0, 0))
	kit.quad(Vector3(-half_w, wall_height, -half_d), Vector3(half_w, wall_height, -half_d),
			Vector3(half_w, y_at_back_wall, -half_d), Vector3(-half_w, y_at_back_wall, -half_d),
			wall_colour, Vector3.FORWARD)
	# Thin posts hold the front of the roof over the veranda.
	if veranda_depth > 0.0:
		var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
		var post_z: float = half_d + veranda_depth - 0.12
		var post_height: float = back_y - slope * (post_z - back_z) - VERANDA_FLOOR
		for side: float in [-1.0, 1.0]:
			var center_post: Vector3 = Vector3(side * (half_w - 0.12),
					VERANDA_FLOOR + post_height * 0.5, post_z)
			kit.block(center_post, Vector3(0.12, post_height, 0.12), white)
			_add_box_collision(center_post, Vector3(0.12, post_height, 0.12))


func _water_tank(kit: MeshKit, half_w: float, half_d: float) -> void:
	var base: Vector3 = Vector3(half_w - 0.8, 0, -half_d - 1.0)
	var wood: Color = VillagePalette.colour(VillagePalette.Swatch.WOOD)
	for dx: float in [-0.45, 0.45]:
		for dz: float in [-0.45, 0.45]:
			kit.block(base + Vector3(dx, 0.8, dz), Vector3(0.1, 1.6, 0.1), wood)
	kit.block(base + Vector3(0, 1.62, 0), Vector3(1.1, 0.08, 1.1), wood)
	kit.column(Transform3D(Basis.IDENTITY, base + Vector3(0, 1.66, 0)), 8, 0.55, 0.55, 1.0,
			VillagePalette.colour(VillagePalette.Swatch.SHADOW),
			VillagePalette.shade(VillagePalette.Swatch.SHADOW, 0.15))
	# One solid block, so nothing can get under the stand.
	_add_box_collision(base + Vector3(0, 1.33, 0), Vector3(1.2, 2.66, 1.2))
