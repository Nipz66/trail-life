extends "res://tests/base_test_case.gd"
## Village map tests (step 7): map limits, spawn, counters and gate, the
## saved-position check, collision matching the drawn ground, the triangle
## and draw-call budget, a walkability scan for spots that trap the player,
## the bending road, lanes reaching their buildings, a clear road, and the
## landmark peak sitting inside the default view. Each test builds its own village and waits one physics frame,
## because large collision shapes are only queryable after the physics
## server has synced. PlayerState is restored after every test.

const VillageScene: PackedScene = preload("res://scenes/world/village.tscn")
const PlayerScene: PackedScene = preload("res://scenes/player/player.tscn")
const MovementScript: GDScript = preload("res://scripts/player/player_movement.gd")

## Budget for the whole village (stricter than per view, which is measured
## with tools/capture_views).
const TRIANGLE_BUDGET: int = 250000
const DRAW_CALL_BUDGET: int = 200
## Walkability scan: the jump is treated as reaching 1.6 m when getting
## somewhere, but only 0.9 m when getting back out (a safe margin).
const REACH_CLIMB: float = 1.6
const ESCAPE_CLIMB: float = 0.9
const MAX_FLOOR_ANGLE_COS: float = 0.7071

var _nodes: Array[Node] = []
var _saved_pose: Dictionary = {}


func _init() -> void:
	_saved_pose = PlayerState.to_dict()


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_nodes.clear()
	PlayerState.from_dict(_saved_pose)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _add_village() -> GameMap:
	var village: GameMap = VillageScene.instantiate() as GameMap
	_tree().root.add_child(village)
	_nodes.append(village)
	await _tree().physics_frame
	return village


func _add_player() -> PlayerMovement:
	var player: PlayerMovement = PlayerScene.instantiate() as PlayerMovement
	_tree().root.add_child(player)
	_nodes.append(player)
	return player


func _space(village: Node3D) -> PhysicsDirectSpaceState3D:
	return village.get_world_3d().direct_space_state


func _spawn(village: Node3D) -> Marker3D:
	var spawns: Array[Node] = village.find_children("*", "Marker3D", true, false).filter(
			func(node: Node) -> bool: return node.is_in_group("spawn_point"))
	return spawns[0] if spawns.size() == 1 else null


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, TerrainShape.mesh_height(x, z), z)


# --- Map and spawn ---------------------------------------------------------

## The Compatibility renderer converts vertex colours from sRGB itself, so
## MeshKit must store the palette colour unchanged (see tools/colour_check).
func test_mesh_kit_stores_colours_unchanged() -> void:
	var kit := MeshKit.new()
	var colour: Color = VillagePalette.colour(VillagePalette.Swatch.RED_EARTH)
	kit.block(Vector3.ZERO, Vector3.ONE, colour)
	assert_true(not kit.colors.is_empty())
	for stored: Color in kit.colors:
		assert_true(stored.is_equal_approx(colour), "vertex colour equals the palette colour")


func test_village_is_a_game_map_with_walls() -> void:
	var village: GameMap = await _add_village()
	assert_true(village.is_in_group("game_map"))
	assert_eq(village.half_extent, TerrainShape.PLAY_HALF + 1.0)
	var space: PhysicsDirectSpaceState3D = _space(village)
	for direction: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var from: Vector3 = Vector3(0, 0, 0) + direction * 50.0 + Vector3.UP * 12.0
		var query := PhysicsRayQueryParameters3D.create(from, from + direction * 20.0)
		var hit: Dictionary = space.intersect_ray(query)
		assert_false(hit.is_empty(), "a wall 12 m up toward %s" % direction)
		if not hit.is_empty():
			assert_true(absf((hit["position"] as Vector3).dot(direction) - 60.0) < 0.01,
					"wall at the map edge toward %s" % direction)


func test_one_spawn_point_on_clear_ground() -> void:
	var village: GameMap = await _add_village()
	var spawn: Marker3D = _spawn(village)
	assert_true(spawn != null, "exactly one spawn point")
	if spawn == null:
		return
	assert_true(MovementScript.is_start_clear(_space(village), spawn.global_position))
	assert_true(absf(spawn.global_position.y - TerrainShape.mesh_height(
			spawn.global_position.x, spawn.global_position.z)) < 0.1, "spawn sits on the ground")


func test_counters_and_gate_are_in_place() -> void:
	var village: GameMap = await _add_village()
	var cafe_counters: Array[Node] = village.find_children("*", "", true, false).filter(
			func(node: Node) -> bool: return node is CafeCounter)
	assert_eq(cafe_counters.size(), 1, "one cafe counter")
	if cafe_counters.size() == 1:
		assert_true((cafe_counters[0] as CafeCounter).job != null, "the cafe counter has its job")
	var shop_counters: Array[Node] = village.find_children("*", "", true, false).filter(
			func(node: Node) -> bool: return node.is_in_group("shop_counters"))
	assert_eq(shop_counters.size(), 1, "one shop counter")
	var gates: Array[Node] = village.find_children("*", "", true, false).filter(
			func(node: Node) -> bool:
				return node is Interactable and (node as Interactable).prompt_text \
						== "The trail is not open yet.")
	assert_eq(gates.size(), 1, "one closed trail gate")
	# The player can stand in front of each counter and of the gate.
	for target: Node in cafe_counters + shop_counters + gates:
		var node: Node3D = target as Node3D
		var front: Vector3 = node.global_position + node.global_basis.z.normalized() * 1.3
		var feet: Vector3 = _ground(front.x, front.z)
		if node is not TrailGate and node.get_parent() is Node3D:
			feet.y = maxf(feet.y, VillageBuilding.VERANDA_FLOOR)
		assert_true(MovementScript.is_start_clear(_space(village), feet),
				"room to stand in front of %s at %s" % [node.name, feet])


# --- Saved positions -------------------------------------------------------

func test_normal_positions_are_clear() -> void:
	var village: GameMap = await _add_village()
	var cafe: Node3D = village.get_node("Cafe")
	var spots: Array[Vector3] = [
		_ground(0, 0),                                   # road
		cafe.to_global(Vector3(2.6, VillageBuilding.VERANDA_FLOOR, 4.6)),  # cafe veranda
		_ground(36, 10),                                 # terrace tread
		_ground(33.75, 10),                              # middle of a terrace bank
		_ground(-36.75, -45),                            # bank on the north-west slope
		Vector3(10, 0.3, TerrainShape.RAIL_Z),           # on the railway bed
		_ground(0, -45),                                 # trail ramp
		_ground(0, -55),                                 # in front of the gate
	]
	for spot: Vector3 in spots:
		assert_true(MovementScript.is_start_clear(_space(village), spot), "clear at %s" % spot)


func test_positions_inside_geometry_are_refused() -> void:
	var village: GameMap = await _add_village()
	var spots: Array[Vector3] = [
		village.get_node("Cafe").global_position,
		village.get_node("Kade").global_position,
		village.get_node("House3").global_position,
		village.get_node("Cafe/CafeCounter").global_position + Vector3.DOWN * 0.5,
		Vector3(0, -3, -45),                             # under the ground
		Vector3(36, -1.5, 10),                           # inside a terrace
	]
	for spot: Vector3 in spots:
		assert_false(MovementScript.is_start_clear(_space(village), spot), "refused at %s" % spot)


func test_saved_pose_inside_a_building_goes_to_spawn() -> void:
	var village: GameMap = await _add_village()
	var inside: Vector3 = village.get_node("House3").global_position + Vector3.UP * 0.05
	PlayerState.update_pose(inside, 1.0)
	var player: PlayerMovement = _add_player()
	assert_true(player.is_start_check_pending(), "the check waits for the first physics tick")
	await _tree().physics_frame
	await _tree().physics_frame
	var spawn: Marker3D = _spawn(village)
	assert_false(player.is_start_check_pending())
	assert_true(player.global_position.distance_to(spawn.global_position) < 0.5,
			"moved to the spawn point, got %s" % player.global_position)


func test_normal_saved_pose_is_kept() -> void:
	var village: GameMap = await _add_village()
	var saved: Vector3 = _ground(36, 10) + Vector3.UP * 0.02
	PlayerState.update_pose(saved, -0.5)
	var player: PlayerMovement = _add_player()
	await _tree().physics_frame
	await _tree().physics_frame
	var moved: Vector3 = player.global_position - saved
	assert_true(Vector2(moved.x, moved.z).length() < 0.2 and absf(moved.y) < 0.2,
			"kept the saved position, got %s" % player.global_position)


func test_player_reads_limits_from_the_map() -> void:
	var village: GameMap = await _add_village()
	PlayerState.reset()
	var player: PlayerMovement = _add_player()
	assert_eq(player.map_half_extent, village.half_extent)
	assert_eq(player.fall_limit, village.fall_limit)


# --- Ground ----------------------------------------------------------------

func test_ground_collision_matches_the_drawn_mesh() -> void:
	var village: GameMap = await _add_village()
	var terrain: Node = village.get_node("Terrain")
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var compared: int = 0
	for _i: int in 200:
		var x: float = rng.randf_range(-59.0, 59.0)
		var z: float = rng.randf_range(-59.0, 59.0)
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, 40, z), Vector3(x, -20, z))
		var hit: Dictionary = _space(village).intersect_ray(query)
		if hit.is_empty() or hit["collider"] != terrain:
			continue
		compared += 1
		var expected: float = TerrainShape.mesh_height(x, z)
		assert_true(absf((hit["position"] as Vector3).y - expected) < 0.01,
				"ground at (%.2f, %.2f): collision %.3f, mesh %.3f" % [
					x, z, (hit["position"] as Vector3).y, expected])
	assert_true(compared > 100, "enough ground samples (%d)" % compared)


func test_terrain_slopes_inside_the_map_are_walkable() -> void:
	# Every slope inside the map is under 40 degrees (no slides, no ledges).
	var worst: float = 0.0
	var step: float = TerrainShape.CELL
	var limit: float = TerrainShape.PLAY_HALF - step
	var z: float = -limit
	while z <= limit:
		var x: float = -limit
		while x <= limit:
			var h: float = TerrainShape.height(x, z)
			worst = maxf(worst, absf(TerrainShape.height(x + step, z) - h) / step)
			worst = maxf(worst, absf(TerrainShape.height(x, z + step) - h) / step)
			x += step
		z += step
	assert_true(rad_to_deg(atan(worst)) < 40.0, "steepest slope %.1f degrees" % rad_to_deg(atan(worst)))


## Samples the ground on a 1 m grid and checks that every spot the player can
## get to (climbing up to REACH_CLIMB) can also be left again (climbing at
## most ESCAPE_CLIMB). Obstacles between cells are found with rays at knee and
## chest height.
func test_no_spot_traps_the_player() -> void:
	var village: GameMap = await _add_village()
	var space: PhysicsDirectSpaceState3D = _space(village)
	var size: int = 119
	var origin: float = -59.0
	var heights: PackedFloat32Array = PackedFloat32Array()
	var walkable: PackedByteArray = PackedByteArray()
	heights.resize(size * size)
	walkable.resize(size * size)
	for j: int in size:
		for i: int in size:
			var x: float = origin + float(i)
			var z: float = origin + float(j)
			var hit: Dictionary = space.intersect_ray(
					PhysicsRayQueryParameters3D.create(Vector3(x, 40, z), Vector3(x, -20, z)))
			var index: int = j * size + i
			if hit.is_empty():
				continue
			var feet: Vector3 = hit["position"]
			heights[index] = feet.y
			if (hit["normal"] as Vector3).y >= MAX_FLOOR_ANGLE_COS \
					and MovementScript.is_start_clear(space, feet):
				walkable[index] = 1

	var spawn: Vector3 = _spawn(village).global_position
	var start: int = int(round(spawn.z - origin)) * size + int(round(spawn.x - origin))
	assert_eq(walkable[start], 1, "the spawn cell is walkable")
	var open_cache: Dictionary = {}
	var reach: Dictionary = _flood(space, start, size, origin, heights, walkable, REACH_CLIMB, false, open_cache)
	var escape: Dictionary = _flood(space, start, size, origin, heights, walkable, ESCAPE_CLIMB, true, open_cache)
	var traps: PackedStringArray = []
	for index: int in reach:
		if not escape.has(index):
			traps.append("(%d, %.1f, %d)" % [int(origin) + index % size, heights[index],
					int(origin) + index / size])
	assert_true(traps.is_empty(), "%d trap spots, e.g. %s" % [traps.size(),
			", ".join(traps.slice(0, 8))])
	assert_true(reach.size() > 5000, "most of the map is reachable (%d cells)" % reach.size())


## Breadth-first search over the grid. Forward: cells reachable from start.
## Reverse: cells from which start is reachable. Moving up more than `climb`
## is not allowed; moving down is always allowed.
func _flood(space: PhysicsDirectSpaceState3D, start: int, size: int, origin: float,
		heights: PackedFloat32Array, walkable: PackedByteArray, climb: float,
		reverse: bool, open_cache: Dictionary) -> Dictionary:
	var seen: Dictionary = {start: true}
	var queue: Array[int] = [start]
	var head: int = 0
	while head < queue.size():
		var current: int = queue[head]
		head += 1
		var ci: int = current % size
		var cj: int = current / size
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ni: int = ci + offset.x
			var nj: int = cj + offset.y
			if ni < 0 or nj < 0 or ni >= size or nj >= size:
				continue
			var next: int = nj * size + ni
			if seen.has(next) or walkable[next] == 0:
				continue
			var rise: float = heights[current] - heights[next] if reverse \
					else heights[next] - heights[current]
			if rise > climb:
				continue
			if not _is_open(space, current, next, size, origin, heights, open_cache):
				continue
			seen[next] = true
			queue.append(next)
	return seen


func _is_open(space: PhysicsDirectSpaceState3D, a: int, b: int, size: int, origin: float,
		heights: PackedFloat32Array, cache: Dictionary) -> bool:
	var key: Vector2i = Vector2i(mini(a, b), maxi(a, b))
	if cache.has(key):
		return cache[key]
	var top: float = maxf(heights[a], heights[b])
	var pa: Vector2 = Vector2(origin + float(a % size), origin + float(a / size))
	var pb: Vector2 = Vector2(origin + float(b % size), origin + float(b / size))
	var open: bool = true
	for lift: float in [0.5, 1.2]:
		var query := PhysicsRayQueryParameters3D.create(
				Vector3(pa.x, top + lift, pa.y), Vector3(pb.x, top + lift, pb.y))
		if not space.intersect_ray(query).is_empty():
			open = false
			break
	cache[key] = open
	return open


# --- Road, lanes and landmark ---------------------------------------------

func test_road_bends_but_meets_the_spawn_and_the_crossing() -> void:
	assert_true(absf(TerrainShape.axis_x(32.0)) < 0.05, "the road passes the spawn")
	assert_true(absf(TerrainShape.axis_x(TerrainShape.ROAD_NORTH_Z)) < 0.01, "the road meets the crossing")
	var widest: float = 0.0
	var z: float = TerrainShape.ROAD_NORTH_Z
	while z <= 40.0:
		widest = maxf(widest, absf(TerrainShape.axis_x(z)))
		z += 0.5
	assert_true(widest > 0.8 and widest < 2.0, "a slight bend inside the village (%.2f m)" % widest)
	z = -60.0
	while z <= TerrainShape.ROAD_NORTH_Z:
		assert_true(absf(TerrainShape.axis_x(z)) < 0.15, "the trail stays on its ramp at z %.1f" % z)
		z += 1.0


func test_every_lane_reaches_its_building() -> void:
	var village: GameMap = await _add_village()
	var buildings: Array[VillageBuilding] = []
	for node: Node in village.find_children("*", "", true, false):
		if node is VillageBuilding:
			buildings.append(node)
	for lane: Dictionary in VillageTerrain.LANES:
		var target: Node = village.get_node(String(lane["to"]))
		var building: VillageBuilding = target as VillageBuilding if target is VillageBuilding \
				else target.get_node("Building") as VillageBuilding
		var line: Array[Vector2] = VillageTerrain.smooth_line(
				VillageTerrain.lane_points(lane), VillageTerrain.LANE_STEP)
		assert_true(TerrainShape.distance_to_axis(line[0].x, line[0].y) < 0.01,
				"the lane to %s starts in the middle of the road" % lane["to"])
		var end: Vector3 = building.to_local(Vector3(line.back().x, 0, line.back().y))
		var half_d: float = building.depth * 0.5
		assert_true(absf(end.x) <= building.width * 0.5 - 0.3
				and end.z >= half_d and end.z <= half_d + building.veranda_depth,
				"the lane to %s ends under its veranda (local %s)" % [lane["to"], end])
		# No lane runs under a wall.
		for p: Vector2 in line:
			for other: VillageBuilding in buildings:
				var local: Vector3 = other.to_local(Vector3(p.x, 0, p.y))
				assert_false(absf(local.x) < other.width * 0.5 and absf(local.z) < other.depth * 0.5,
						"the lane to %s passes under %s at %s" % [lane["to"], other.get_parent().name, p])


func test_props_and_plants_keep_the_road_clear() -> void:
	var village: GameMap = await _add_village()
	var clear: float = TerrainShape.ROAD_HALF + 0.4
	for body_name: String in ["Props", "Plants/TreeTrunks"]:
		for shape: Node in village.get_node(body_name).get_children():
			if shape is CollisionShape3D:
				var p: Vector3 = (shape as CollisionShape3D).global_position
				if TerrainShape.is_inside_play(p.x, p.z):
					assert_true(TerrainShape.distance_to_axis(p.x, p.z) > clear,
							"%s solid at %s is off the road" % [body_name, p])
	# Tea (MultiMesh transforms cannot be read back headless, so test the
	# placement rule along the whole road and trail).
	var z: float = -59.0
	while z <= 59.0:
		for offset: float in [-clear, -1.5, 0.0, 1.5, clear]:
			var x: float = TerrainShape.axis_x(z) + offset
			for step: int in 13:
				for east_west: bool in [true, false]:
					assert_false(VillagePlants.is_tea_spot(x, z, step, east_west),
							"no tea on the road at (%.1f, %.1f)" % [x, z])
		z += 0.5


## The default camera looks 20 degrees down with a 70 degree view, so the top
## of the screen is 15 degrees above the horizon. The landmark must sit
## inside that, above the hills, from the spawn and from the trail gate.
func test_landmark_peak_is_in_the_default_view() -> void:
	var summit: Vector3 = Vector3(DistantScenery.PEAK_POSITION.x, DistantScenery.PEAK_HEIGHT,
			DistantScenery.PEAK_POSITION.y)
	for camera: Vector3 in [Vector3(0, 3.2, 36.7), Vector3(0, 6.0, -42.3)]:
		# Inside the frame and above the nearer rings and hills.
		var flat: float = Vector2(summit.x - camera.x, summit.z - camera.z).length()
		var elevation: float = rad_to_deg(atan2(summit.y - camera.y, flat))
		assert_true(elevation > 11.0 and elevation < 14.5,
				"the summit is %.1f degrees up from %s" % [elevation, camera])


# --- Budget and palette ----------------------------------------------------

func test_triangle_and_draw_call_budget() -> void:
	var village: GameMap = await _add_village()
	var triangles: int = 0
	var draws: int = 0
	for node: Node in village.find_children("*", "", true, false):
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for surface: int in mesh.get_surface_count():
				triangles += _surface_triangles(mesh, surface)
				draws += 1
		elif node is MultiMeshInstance3D:
			var multimesh: MultiMesh = (node as MultiMeshInstance3D).multimesh
			triangles += _surface_triangles(multimesh.mesh, 0) * multimesh.instance_count
			draws += 1
		elif node is Label3D:
			triangles += 2
			draws += 1
	assert_true(triangles <= TRIANGLE_BUDGET, "%d triangles (budget %d)" % [triangles, TRIANGLE_BUDGET])
	assert_true(draws <= DRAW_CALL_BUDGET, "%d draw calls (budget %d)" % [draws, DRAW_CALL_BUDGET])


func _surface_triangles(mesh: Mesh, surface: int) -> int:
	var arrays: Array = mesh.surface_get_arrays(surface)
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	if indices != null and (indices as PackedInt32Array).size() > 0:
		return (indices as PackedInt32Array).size() / 3
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


func test_one_shadow_casting_light() -> void:
	var count: int = 0
	for path: String in ["res://scenes/main/game_world.tscn", "res://scenes/world/village.tscn",
			"res://scenes/player/player.tscn"]:
		var state: SceneState = (load(path) as PackedScene).get_state()
		for node_index: int in state.get_node_count():
			var type: StringName = state.get_node_type(node_index)
			if type not in [&"DirectionalLight3D", &"OmniLight3D", &"SpotLight3D"]:
				continue
			for p: int in state.get_node_property_count(node_index):
				if state.get_node_property_name(node_index, p) == &"shadow_enabled" \
						and state.get_node_property_value(node_index, p) == true:
					count += 1
	assert_eq(count, 1, "only the sun casts shadows")


func test_palette_is_small() -> void:
	assert_true(VillagePalette.COLOURS.size() <= 12, "%d colours" % VillagePalette.COLOURS.size())
	assert_eq(VillagePalette.COLOURS.size(), VillagePalette.Swatch.size())


func test_greybox_is_kept_as_a_test_scene() -> void:
	var world: PackedScene = load("res://scenes/main/greybox_test.tscn") as PackedScene
	assert_true(world != null, "greybox_test.tscn loads")
	var map: Node = (load("res://scenes/world/greybox_map.tscn") as PackedScene).instantiate()
	assert_true(map is GameMap and map.is_in_group("game_map"), "the greybox root is a GameMap")
	map.free()
