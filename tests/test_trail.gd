extends "res://tests/base_test_case.gd"
## Trail map tests (step 8B1): the path's length, walk time, climb and
## winding; the ground (slopes, no cliff beside the path, collision matching
## the mesh); map edges and fall limit; entries on clear ground; solids tall
## enough; a physics walker that walks the whole path both ways; a stuck scan
## along the trail; the budget; signs; and checkpoints, the discovery and the
## campsite registering through TrailManager. Step 8B2 adds: no shortcut
## between the legs (shortest route at least 85% of the path), barriers too
## tall to jump, plants clear of the path and the camera, the viewpoint's
## peak, railway and bridge in view, the spring and the Sinhala checkpoint
## banners. Each test that needs collision
## builds its own map and waits a physics frame. PlayerState, TrailManager
## and SurvivalManager are restored after every test.

const TrailScene: PackedScene = preload("res://scenes/world/trail.tscn")
const PlayerScene: PackedScene = preload("res://scenes/player/player.tscn")
const MovementScript: GDScript = preload("res://scripts/player/player_movement.gd")
const WalkScan: GDScript = preload("res://tests/walk_scan.gd")
const TRAIL: TrailData = preload("res://resources/trails/easy_trail.tres")

const TRIANGLE_BUDGET: int = 250000
const DRAW_CALL_BUDGET: int = 200
## Draw calls the HUD adds on top of the map (measured in step 8A).
const HUD_DRAW_CALLS: int = 125
const UPHILL_GRADE: float = 0.10
const PLANNED_UPHILL: float = 570.0
## Seconds the trail may take to build (terrain, collision and features)
## before it has to be baked (docs/plans/STEP_8.md).
const BUILD_LIMIT_SECONDS: float = 2.0

var _nodes: Array[Node] = []
var _saved: Dictionary = {}


func _init() -> void:
	_saved = {"player": PlayerState.to_dict(), "trail": TrailManager.to_dict(),
			"survival": SurvivalManager.to_dict()}


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_nodes.clear()
	PlayerState.from_dict(_saved["player"])
	TrailManager.from_dict(_saved["trail"])
	SurvivalManager.from_dict(_saved["survival"])


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _shape() -> TrailShape:
	return TrailShape.for_trail(TRAIL)


func _add_trail() -> GameMap:
	var map: GameMap = TrailScene.instantiate() as GameMap
	_tree().root.add_child(map)
	_nodes.append(map)
	await _tree().physics_frame
	return map


func _add_player() -> PlayerMovement:
	var player: PlayerMovement = PlayerScene.instantiate() as PlayerMovement
	_tree().root.add_child(player)
	_nodes.append(player)
	return player


func _space(map: Node3D) -> PhysicsDirectSpaceState3D:
	return map.get_world_3d().direct_space_state


func _walk_speed() -> float:
	var player: PlayerMovement = PlayerScene.instantiate() as PlayerMovement
	var speed: float = player.walk_speed
	player.free()
	return speed


## Length of path where the ground climbs at UPHILL_GRADE or more (measured
## over 5 m), on the drawn ground.
func _uphill_on_ground(shape: TrailShape) -> float:
	var path: TrailPath = shape.path
	var total: float = 0.0
	var s: float = 0.0
	while s < path.length:
		var a: Vector2 = path.position_at(s - 2.5)
		var b: Vector2 = path.position_at(s + 2.5)
		var grade: float = (shape.height(b.x, b.y) - shape.height(a.x, a.y)) / maxf(a.distance_to(b), 0.01)
		if grade >= UPHILL_GRADE:
			total += minf(1.0, path.length - s)
		s += 1.0
	return total


# ---- The path ------------------------------------------------------------------

func test_path_length_and_walk_time() -> void:
	var path: TrailPath = _shape().path
	assert_true(path.length >= 1350.0 and path.length <= 1450.0, "path %.0f m" % path.length)
	var speed: float = _walk_speed()
	assert_true(is_equal_approx(speed, 2.6), "walk speed from player.tscn: %.2f" % speed)
	var minutes: float = path.length / speed / 60.0
	print("    trail %.0f m, walk %.0f s (%.1f min) at %.1f m/s" % [path.length,
			path.length / speed, minutes, speed])
	assert_true(minutes >= 8.0 and minutes <= 12.0, "walk %.1f min" % minutes)


func test_about_570_m_is_uphill() -> void:
	var shape: TrailShape = _shape()
	var uphill: float = _uphill_on_ground(shape)
	print("    uphill on the ground: %.0f m (plan %d m)" % [uphill, int(PLANNED_UPHILL)])
	assert_true(absf(uphill - PLANNED_UPHILL) <= PLANNED_UPHILL * 0.05, "uphill %.0f m" % uphill)


func test_ids_are_unique_and_there_are_three_checkpoints() -> void:
	var ids: Array[StringName] = []
	for spot: TrailSpot in TRAIL.spots:
		if spot.kind == TrailSpot.Kind.VIEWPOINT:
			continue
		assert_false(ids.has(spot.id), "id %s is unique" % spot.id)
		ids.append(spot.id)
	assert_eq(TRAIL.get_spots(TrailSpot.Kind.CHECKPOINT).size(), 3, "three checkpoints")
	assert_eq(TRAIL.get_spots(TrailSpot.Kind.DISCOVERY).size(), 1, "one discovery")
	assert_true(TRAIL.get_first_spot(TrailSpot.Kind.CAMPSITE) != null, "a campsite")
	var order: Array[float] = []
	for kind: TrailSpot.Kind in [TrailSpot.Kind.CHECKPOINT]:
		for spot: TrailSpot in TRAIL.get_spots(kind):
			order.append(spot.distance)
	assert_eq(order, [220.0, 640.0, 1050.0], "checkpoints at 220, 640 and 1,050 m")


## No straight stretch: over any 80 m of path the ends are at most 99% of
## 80 m apart (the path keeps turning, so the view keeps changing).
func test_the_path_winds() -> void:
	var path: TrailPath = _shape().path
	var worst: float = 0.0
	var worst_at: float = 0.0
	var s: float = 0.0
	while s + 80.0 <= path.length:
		var ratio: float = path.position_at(s).distance_to(path.position_at(s + 80.0)) / 80.0
		if ratio > worst:
			worst = ratio
			worst_at = s
		s += 2.0
	assert_true(worst <= 0.99, "straightest 80 m at %.0f m: ends %.1f%% of the length apart" % [
			worst_at, worst * 100.0])


## Every sharp bend has a pole on its outside, or a sign or a feature right
## there, so the way on is clear.
func test_every_sharp_bend_is_marked() -> void:
	var map: GameMap = await _add_trail()
	var features: TrailFeatures = map.get_node("Features") as TrailFeatures
	var poles: PackedFloat32Array = features.get_bend_distances()
	assert_true(poles.size() >= 10, "%d bend poles" % poles.size())
	var marks: PackedFloat32Array = poles.duplicate()
	var path: TrailPath = _shape().path
	var s: float = TRAIL.sign_interval
	while s < path.length:
		marks.append(s)
		s += TRAIL.sign_interval
	for spot: TrailSpot in TRAIL.spots:
		marks.append(minf(spot.distance, path.length))
	marks.append(0.0)
	s = 15.0
	while s < path.length - 15.0:
		var turn: float = rad_to_deg(path.tangent_at(s - 10.0).angle_to(path.tangent_at(s + 10.0)))
		if absf(turn) >= TrailFeatures.BEND_ANGLE_DEGREES:
			var marked: bool = false
			for mark: float in marks:
				if absf(mark - s) <= TrailFeatures.BEND_SPACING:
					marked = true
					break
			assert_true(marked, "the %.0f degree bend at %.0f m is marked" % [turn, s])
		s += 2.0


# ---- The ground ----------------------------------------------------------------

## Slopes where the player can go (inside the barriers; the valley and the
## drop beyond the viewpoint are steeper, but out of reach).
func test_slopes_inside_the_map_are_walkable() -> void:
	var shape: TrailShape = _shape()
	var corridor: TrailCorridor = TrailCorridor.for_trail(TRAIL)
	var worst: float = 0.0
	var n: int = TrailShape.CELLS
	for j: int in n:
		for i: int in n:
			var corner: Vector3 = shape.grid_point(i, j)
			var reachable: bool = false
			for offset: Vector2 in [Vector2.ZERO, Vector2(TrailShape.CELL, 0.0),
					Vector2(0.0, TrailShape.CELL), Vector2(TrailShape.CELL, TrailShape.CELL)]:
				if corridor.is_walkable_area(Vector2(corner.x, corner.z) + offset):
					reachable = true
					break
			if not reachable:
				continue
			var h: float = shape.grid_height(i, j)
			worst = maxf(worst, absf(shape.grid_height(i + 1, j) - h) / TrailShape.CELL)
			worst = maxf(worst, absf(shape.grid_height(i, j + 1) - h) / TrailShape.CELL)
			worst = maxf(worst, absf(shape.grid_height(i + 1, j + 1) - h) / (TrailShape.CELL * sqrt(2.0)))
	var degrees: float = rad_to_deg(atan(worst))
	assert_true(degrees <= 40.0, "steepest slope %.1f degrees" % degrees)


## Beside the path (2.5 to 6 m out) the ground never rises or falls steeply:
## no cliff touches the path.
func test_no_cliff_beside_the_path() -> void:
	var shape: TrailShape = _shape()
	var path: TrailPath = shape.path
	var worst: float = 0.0
	var worst_at: float = 0.0
	var s: float = 0.0
	while s <= path.length:
		var centre: Vector2 = path.position_at(s)
		var centre_h: float = shape.height(centre.x, centre.y)
		for offset: float in [-6.0, -4.0, -2.5, 2.5, 4.0, 6.0]:
			var p: Vector2 = path.offset_point(s, offset)
			var slope: float = absf(shape.height(p.x, p.y) - centre_h) / absf(offset)
			if slope > worst:
				worst = slope
				worst_at = s
		s += 2.0
	assert_true(rad_to_deg(atan(worst)) <= 25.0, "steepest beside the path %.1f degrees at %.0f m" % [
			rad_to_deg(atan(worst)), worst_at])


func test_ground_collision_matches_the_drawn_mesh() -> void:
	var map: GameMap = await _add_trail()
	var shape: TrailShape = _shape()
	var terrain: Node = map.get_node("Terrain")
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var compared: int = 0
	for _i: int in 300:
		var x: float = rng.randf_range(-199.0, 199.0)
		var z: float = rng.randf_range(-199.0, 199.0)
		var hit: Dictionary = _space(map).intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(x, 150, z), Vector3(x, -50, z)))
		if hit.is_empty() or hit["collider"] != terrain:
			continue
		compared += 1
		var expected: float = shape.height(x, z)
		assert_true(absf((hit["position"] as Vector3).y - expected) < 0.01,
				"ground at (%.1f, %.1f): collision %.3f, mesh %.3f" % [x, z,
				(hit["position"] as Vector3).y, expected])
	assert_true(compared > 250, "enough ground samples (%d)" % compared)


func test_edges_hold_and_the_fall_limit_is_below_the_ground() -> void:
	var map: GameMap = await _add_trail()
	var shape: TrailShape = _shape()
	assert_true(map.is_in_group("game_map"))
	assert_eq(map.survival_zone, GameMap.SurvivalZone.TRAIL, "the trail drains at the trail rate")
	assert_eq(map.half_extent, TrailShape.HALF)
	# The barriers along the path stand inside the map; look past them.
	var scenery: Array[RID] = []
	for node: Node in map.get_node("Scenery").find_children("*", "CollisionObject3D", true, false):
		scenery.append((node as CollisionObject3D).get_rid())
	for direction: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var inside: Vector3 = direction * (TrailShape.HALF - 10.0)
		var top: float = maxf(shape.height(inside.x, inside.z),
				shape.height(inside.x + direction.x * 10.0, inside.z + direction.z * 10.0))
		for lift: float in [1.0, 60.0]:
			var from: Vector3 = inside + Vector3.UP * (top + lift)
			var query := PhysicsRayQueryParameters3D.create(from, from + direction * 20.0)
			query.exclude = scenery
			var hit: Dictionary = _space(map).intersect_ray(query)
			assert_false(hit.is_empty(), "a wall %.0f m up toward %s" % [lift, direction])
			if not hit.is_empty():
				assert_true(absf((hit["position"] as Vector3).dot(direction) - TrailShape.HALF) < 0.01,
						"wall at the map edge toward %s" % direction)
	var lowest: float = INF
	for h: float in shape.heights:
		lowest = minf(lowest, h)
	assert_true(map.fall_limit < lowest - 5.0, "fall limit %.1f under the lowest ground %.1f" % [
			map.fall_limit, lowest])


func test_entries_are_on_clear_ground() -> void:
	var map: GameMap = await _add_trail()
	var shape: TrailShape = _shape()
	var names: Array[StringName] = [&"start", &"campsite"]
	for spot: TrailSpot in TRAIL.get_spots(TrailSpot.Kind.CHECKPOINT):
		names.append(spot.id)
	for entry: StringName in names:
		assert_true(map.has_entry(entry), "entry %s exists" % entry)
		var marker: Node3D = map.get_spawn(entry)
		var p: Vector3 = marker.global_position
		assert_true(absf(p.y - shape.height(p.x, p.z)) < 0.1, "%s sits on the ground" % entry)
		assert_true(MovementScript.is_start_clear(_space(map), p), "%s is clear at %s" % [entry, p])
	var spawn: Node3D = map.get_spawn()
	assert_true(spawn != null and spawn == map.get_spawn(&"start"), "the spawn point is the start")


## Nothing is a ledge: every solid of the features stands at least 1.9 m
## above the ground under its middle.
func test_every_solid_is_at_least_1_9_m_tall() -> void:
	var map: GameMap = await _add_trail()
	var shape: TrailShape = _shape()
	var checked: int = 0
	for node: Node in map.get_node("Features").find_children("*", "CollisionShape3D", true, false):
		var collision: CollisionShape3D = node
		if collision.get_parent() is Area3D:
			continue
		var box: BoxShape3D = collision.shape as BoxShape3D
		assert_true(box != null, "%s is a box" % collision.get_path())
		if box == null:
			continue
		var top: float = collision.global_position.y + box.size.y * 0.5
		var p: Vector3 = collision.global_position
		var tall: float = top - shape.height(p.x, p.z)
		assert_true(tall >= 1.9, "%s stands %.2f m tall" % [collision.get_parent().name, tall])
		checked += 1
	assert_true(checked >= 20, "%d solids checked" % checked)


# ---- Walking -------------------------------------------------------------------

## Walks the real player body along the path at walk speed with physics
## (move_and_slide, steps of one physics tick, without waiting for frames).
## Returns {ok, seconds, message}.
func _walk(map: GameMap, from_s: float, to_s: float) -> Dictionary:
	var shape: TrailShape = _shape()
	var path: TrailPath = shape.path
	var player: PlayerMovement = _add_player()
	player.set_physics_process(false)
	var direction: float = signf(to_s - from_s)
	var start: Vector2 = path.position_at(from_s)
	var facing: Vector2 = path.tangent_at(from_s) * direction
	player.teleport_to(shape.ground(start) + Vector3.UP * 0.05, atan2(-facing.x, -facing.y))
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	var s: float = from_s
	var best: float = from_s
	var best_time: float = 0.0
	var seconds: float = 0.0
	var nearest: PackedFloat32Array = PackedFloat32Array([0.0])
	while seconds <= 1800.0:
		var target: Vector2 = path.position_at(clampf(s + direction * 3.0, 0.0, path.length))
		var p: Vector3 = player.global_position
		var flat: Vector2 = (target - Vector2(p.x, p.z)).normalized()
		player.velocity.x = flat.x * player.walk_speed
		player.velocity.z = flat.y * player.walk_speed
		if player.is_on_floor():
			player.velocity.y = maxf(player.velocity.y, 0.0)
		else:
			player.velocity.y = maxf(player.velocity.y - player.gravity * dt, -player.max_fall_speed)
		player.move_and_slide()
		seconds += dt
		p = player.global_position
		if p.y < shape.height(p.x, p.z) - 0.15:
			return {"ok": false, "seconds": seconds, "message": "fell below the ground at %s" % p}
		if path.distance_to(p.x, p.z, 8.0, nearest) == INF:
			return {"ok": false, "seconds": seconds, "message": "left the path at %s" % p}
		s = nearest[0]
		if (s - best) * direction > 0.5:
			best = s
			best_time = seconds
		elif seconds - best_time > 3.0:
			return {"ok": false, "seconds": seconds, "message": "stuck at %.0f m (%s)" % [s, p]}
		if (to_s - s) * direction <= 0.5:
			return {"ok": true, "seconds": seconds, "message": ""}
	return {"ok": false, "seconds": seconds, "message": "too slow"}


func test_a_walker_walks_the_whole_path_to_the_campsite() -> void:
	var map: GameMap = await _add_trail()
	var result: Dictionary = _walk(map, 0.0, _shape().path.length)
	assert_true(result["ok"], "walked to the campsite: %s" % result["message"])
	print("    walked start to campsite in %.0f s (%.1f min)" % [result["seconds"], result["seconds"] / 60.0])
	var minutes: float = float(result["seconds"]) / 60.0
	assert_true(minutes >= 8.0 and minutes <= 12.0, "walk %.1f min" % minutes)


func test_a_walker_walks_back_from_the_campsite_to_the_start() -> void:
	var map: GameMap = await _add_trail()
	var result: Dictionary = _walk(map, _shape().path.length, 0.0)
	assert_true(result["ok"], "walked back to the start: %s" % result["message"])
	print("    walked campsite to start in %.0f s" % result["seconds"])


## The shared stuck scan (tests/walk_scan.gd) on a 1 m grid along the trail,
## up to 26 m either side of the path (the discovery is 20 m off it).
func test_no_spot_along_the_trail_traps_the_player() -> void:
	var map: GameMap = await _add_trail()
	var shape: TrailShape = _shape()
	var corridor: TrailCorridor = TrailCorridor.for_trail(TRAIL)
	var started: int = Time.get_ticks_msec()
	var grid: Dictionary = _scan_trail(map)
	var result: Dictionary = WalkScan.find_traps_in(grid, map.get_spawn().global_position)
	print("    stuck scan: %d cells reachable (walkable area %.0f m2), %.1f s" % [result["reach"],
			_area(corridor), float(Time.get_ticks_msec() - started) / 1000.0])
	assert_true(result["start_walkable"], "the start is walkable")
	var traps: PackedStringArray = result["traps"]
	assert_true(traps.is_empty(), "%d trap spots, e.g. %s" % [traps.size(), ", ".join(traps.slice(0, 8))])
	assert_true(float(result["reach"]) > _area(corridor) * 0.8,
			"the whole trail is reachable (%d cells)" % result["reach"])
	# Nobody gets past the barriers: every reachable cell is in the walkable
	# area or right at its edge.
	var reached: Dictionary = result["reached"]
	var outside: PackedStringArray = PackedStringArray()
	for index: int in reached:
		var p: Vector2 = _grid_point(grid, index)
		var near: bool = false
		for offset: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			if corridor.is_walkable_area(p + offset):
				near = true
				break
		if not near:
			outside.append(str(p))
	assert_true(outside.is_empty(), "%d reachable cells beyond the barriers, e.g. %s" % [
			outside.size(), ", ".join(outside.slice(0, 8))])
	# The campsite, the viewpoint, the water point and the hidden discovery
	# can all be reached.
	var targets: Dictionary = {"campsite": shape.campsite_centre(),
			"viewpoint": shape.viewpoint_centre(),
			"water": shape.spot_position(TRAIL.get_first_spot(TrailSpot.Kind.WATER)),
			"discovery": shape.spot_position(TRAIL.get_first_spot(TrailSpot.Kind.DISCOVERY))}
	for target_name: String in targets:
		assert_true(_reached_near(grid, reached, targets[target_name], 2.5),
				"the %s can be reached" % target_name)


## The shortest walkable route from the start to the campsite is at least 85%
## of the path: the barriers leave no shortcut between the legs.
func test_no_shortcut_between_the_legs() -> void:
	var map: GameMap = await _add_trail()
	var shape: TrailShape = _shape()
	var started: int = Time.get_ticks_msec()
	var grid: Dictionary = _scan_trail(map)
	var route: Dictionary = WalkScan.shortest_route(grid, shape.start_centre(), shape.campsite_centre())
	var path_length: float = shape.path.length
	print("    shortest route %.0f m of %.0f m path (%.1f%%), %.1f s" % [route["length"], path_length,
			100.0 * float(route["length"]) / path_length, float(Time.get_ticks_msec() - started) / 1000.0])
	assert_true(route["found"], "the campsite can be reached from the start")
	assert_true(float(route["length"]) >= path_length * 0.85,
			"shortest route %.0f m, at least %.0f m" % [route["length"], path_length * 0.85])


## Scans the whole trail map (1 m cells; everything within 45 m of the path).
func _scan_trail(map: GameMap) -> Dictionary:
	var shape: TrailShape = _shape()
	var include: Callable = func(x: float, z: float) -> bool:
		return shape.approx_distance(x, z) <= 45.0
	return WalkScan.scan_grid(_space(map), Vector2(-199, -199), Vector2i(399, 399), 1.0,
			150.0, -60.0, include)


static func _grid_point(grid: Dictionary, index: int) -> Vector2:
	var size: Vector2i = grid["size"]
	return (grid["origin"] as Vector2) + Vector2(float(index % size.x), float(index / size.x)) \
			* float(grid["step"])


static func _reached_near(grid: Dictionary, reached: Dictionary, target: Vector2, radius: float) -> bool:
	var step: float = grid["step"]
	var cells: int = int(ceil(radius / step))
	for dj: int in range(-cells, cells + 1):
		for di: int in range(-cells, cells + 1):
			var p: Vector2 = target + Vector2(float(di), float(dj)) * step
			if p.distance_to(target) <= radius and reached.has(WalkScan.cell_of(grid, p)):
				return true
	return false


## Walkable area of the corridor in square metres.
static func _area(corridor: TrailCorridor) -> float:
	var total: float = 0.0
	for outline: PackedVector2Array in corridor.outers:
		total += absf(_polygon_area(outline))
	for hole: PackedVector2Array in corridor.holes:
		total -= absf(_polygon_area(hole))
	return total


static func _polygon_area(polygon: PackedVector2Array) -> float:
	var sum: float = 0.0
	for i: int in polygon.size():
		sum += polygon[i].cross(polygon[(i + 1) % polygon.size()])
	return sum * 0.5


# ---- Scenery (step 8B2) --------------------------------------------------------

## The barrier walls stand at least 1.9 m over the ground up to 2 m either side,
## so no jump gets over them.
func test_barriers_are_too_tall_to_jump() -> void:
	var map: GameMap = await _add_trail()
	var shape: TrailShape = _shape()
	var corridor: TrailCorridor = TrailCorridor.for_trail(TRAIL)
	var checked: int = 0
	var worst: float = INF
	var worst_at: Vector2 = Vector2.ZERO
	for line: Dictionary in corridor.barriers:
		var points: PackedVector2Array = line["points"]
		var outward: PackedVector2Array = line["outward"]
		for k: int in range(0, points.size(), 3):
			var p: Vector2 = points[k]
			var hit: Dictionary = _space(map).intersect_ray(PhysicsRayQueryParameters3D.create(
					Vector3(p.x, 300.0, p.y), Vector3(p.x, -60.0, p.y)))
			if hit.is_empty():
				continue
			var ground: float = -INF
			for reach: float in [-2.0, -1.0, 0.0, 1.0, 2.0]:
				var q: Vector2 = p + outward[k] * reach
				ground = maxf(ground, shape.height(q.x, q.y))
			var tall: float = (hit["position"] as Vector3).y - ground
			if tall < worst:
				worst = tall
				worst_at = p
			checked += 1
	print("    barriers: %.0f m, lowest %.2f m over the ground near it" % [corridor.barrier_length(), worst])
	assert_true(checked > 500, "%d barrier points checked" % checked)
	assert_true(worst >= 1.89, "barrier only %.2f m tall at %s" % [worst, worst_at])


## Trees and tall shrubs keep back from the path, and the camera behind a
## walker on the path never hits the scenery.
func test_plants_keep_the_path_and_the_camera_clear() -> void:
	var map: GameMap = await _add_trail()
	var shape: TrailShape = _shape()
	var path: TrailPath = shape.path
	var scenery: TrailScenery = map.get_node("Scenery") as TrailScenery
	var limits: Dictionary = {"tree": TrailCorridor.TREE_CLEARANCE - 0.5, "barrier": 3.0,
			"fern": 1.4, "tea": 1.4}
	var counts: Dictionary = {}
	for placement: Dictionary in scenery.placements:
		var kind: String = placement["kind"]
		var p: Vector3 = placement["position"]
		var d: float = path.distance_to(p.x, p.z, 40.0)
		counts[kind] = int(counts.get(kind, 0)) + 1
		if limits.has(kind) and d < limits[kind]:
			assert_true(false, "%s %.1f m from the path at %s" % [kind, d, p])
			return
	assert_true(int(counts.get("tree", 0)) > 100, "trees placed: %s" % counts)
	# The camera at its default distance and pitch, behind a walker facing
	# along the path, in both directions.
	var colliders: Array[RID] = []
	for node: Node in scenery.find_children("*", "CollisionObject3D", true, false):
		colliders.append((node as CollisionObject3D).get_rid())
	var pitch: float = deg_to_rad(-20.0)
	var blocked: PackedStringArray = PackedStringArray()
	var s: float = 6.0
	while s <= path.length - 6.0:
		for direction: float in [1.0, -1.0]:
			var pivot: Vector3 = shape.ground(path.position_at(s)) + Vector3.UP * 1.5
			var back: Vector2 = -path.tangent_at(s) * direction
			var camera: Vector3 = pivot + Vector3(back.x, 0.0, back.y) * 5.0 * cos(pitch) \
					+ Vector3.UP * 5.0 * -sin(pitch)
			var query := PhysicsRayQueryParameters3D.create(pivot, camera)
			var hit: Dictionary = _space(map).intersect_ray(query)
			if not hit.is_empty() and colliders.has((hit["collider"] as CollisionObject3D).get_rid()):
				blocked.append("%.0f m" % s)
		s += 3.0
	assert_true(blocked.is_empty(), "the camera hits the scenery at %s" % ", ".join(blocked))


## From the viewpoint, the default camera sees the peak, the railway and the
## stone bridge, with nothing nearby in front of them.
func test_viewpoint_shows_the_peak_railway_and_bridge() -> void:
	var map: GameMap = await _add_trail()
	var shape: TrailShape = _shape()
	var vista: TrailVista = map.get_node("Vista") as TrailVista
	var platform: Vector2 = shape.viewpoint_centre()
	var facing: Vector2 = shape.vista_direction()
	var pitch: float = deg_to_rad(-20.0)
	var pivot: Vector3 = shape.ground(platform) + Vector3.UP * 1.5
	var camera: Vector3 = pivot - Vector3(facing.x, 0.0, facing.y) * 5.0 * cos(pitch) \
			+ Vector3.UP * 5.0 * -sin(pitch)
	var forward: Vector3 = Vector3(facing.x * cos(pitch), sin(pitch), facing.y * cos(pitch))
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	var up: Vector3 = right.cross(forward)
	var half_v: float = deg_to_rad(35.0)
	var half_h: float = atan(tan(half_v) * 1280.0 / 720.0)
	var targets: Dictionary = {
			"peak": Vector3(TRAIL.vista_peak.x, TRAIL.vista_peak_height, TRAIL.vista_peak.y),
			"bridge": vista.bridge_point(),
			"railway left": vista.railway_point(-90.0),
			"railway right": vista.railway_point(90.0)}
	for target_name: String in targets:
		var target: Vector3 = targets[target_name]
		var to: Vector3 = target - camera
		var horizontal: float = atan2(to.dot(right), to.dot(forward))
		var vertical: float = atan2(to.dot(up), to.dot(forward))
		assert_true(to.dot(forward) > 0.0 and absf(horizontal) < half_h - 0.05
				and absf(vertical) < half_v - 0.05,
				"the %s is in the frame (%.0f, %.0f degrees)" % [target_name,
				rad_to_deg(horizontal), rad_to_deg(vertical)])
		# Nothing of the trail map's ground rises in front of it.
		var hidden: bool = false
		for k: int in range(1, 200):
			var q: Vector3 = camera.lerp(target, float(k) / 200.0)
			if absf(q.x) > TrailShape.HALF or absf(q.z) > TrailShape.HALF:
				break
			if shape.height(q.x, q.z) > q.y:
				hidden = true
				break
		assert_false(hidden, "the %s is hidden by the ground" % target_name)
	# The bridge has two arches and a deck (the mesh is built).
	assert_true(vista.get_node_or_null("VistaMesh") != null, "the vista mesh is built")


func test_water_point_is_a_hill_spring() -> void:
	var map: GameMap = await _add_trail()
	var tap: WaterSource = map.get_node("Features/WaterPoint") as WaterSource
	assert_true(tap != null and tap.spring, "the water point is a spring")
	if tap != null:
		assert_true(tap.find_child("SpringCollision", true, false) != null, "the spring has a solid rock")


func test_checkpoint_banners_show_their_sinhala_numbers() -> void:
	var map: GameMap = await _add_trail()
	var features: Node = map.get_node("Features")
	var number: int = 0
	for spot: TrailSpot in TRAIL.get_spots(TrailSpot.Kind.CHECKPOINT):
		number += 1
		var banner: SignBoard = features.get_node_or_null("Banner_%s" % spot.id) as SignBoard
		assert_true(banner != null, "a banner for %s" % spot.id)
		if banner != null:
			assert_eq(banner.sinhala_text, "නැවතුම %d" % number)
			assert_eq(banner.english_text, "CHECKPOINT %d" % number)


# ---- Build time and budget -----------------------------------------------------

func test_the_trail_builds_fast_enough() -> void:
	TrailShape.clear_cache()
	var started: int = Time.get_ticks_usec()
	var map: GameMap = TrailScene.instantiate() as GameMap
	_tree().root.add_child(map)
	_nodes.append(map)
	var seconds: float = float(Time.get_ticks_usec() - started) / 1000000.0
	print("    trail build: %.2f s (ground shape %.2f s)" % [seconds, _shape().build_seconds])
	assert_true(seconds <= BUILD_LIMIT_SECONDS, "built in %.2f s" % seconds)


func test_triangle_and_draw_call_budget() -> void:
	var map: GameMap = await _add_trail()
	var triangles: int = 0
	var draws: int = 0
	for node: Node in map.find_children("*", "", true, false):
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for surface: int in mesh.get_surface_count():
				triangles += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
				draws += 1
		elif node is Label3D:
			triangles += 2
			draws += 1
	print("    trail: %d triangles, %d draw calls (+%d HUD)" % [triangles, draws, HUD_DRAW_CALLS])
	assert_true(triangles <= TRIANGLE_BUDGET, "%d triangles" % triangles)
	assert_true(draws + HUD_DRAW_CALLS <= DRAW_CALL_BUDGET, "%d draw calls with the HUD" % (draws + HUD_DRAW_CALLS))


# ---- Signs ---------------------------------------------------------------------

func test_signs_show_sinhala_above_english() -> void:
	var map: GameMap = await _add_trail()
	var features: Node = map.get_node("Features")
	var first: SignBoard = features.get_node("DistanceSign200") as SignBoard
	assert_true(first != null, "a sign at 200 m")
	if first != null:
		assert_eq(first.sinhala_text, "කඳවුරු බිම")
		assert_eq(first.english_text, "Campsite 1,200 m")
		assert_eq(first.back_sinhala_text, "ගම")
		assert_eq(first.back_english_text, "Village 200 m")
	var count: int = 0
	for child: Node in features.get_children():
		if child.name.begins_with("DistanceSign"):
			count += 1
	assert_eq(count, 6, "signs at 200 to 1,200 m")
	var water: SignBoard = features.get_node("WaterSign") as SignBoard
	assert_eq(water.sinhala_text, "වතුර")
	assert_eq((features.get_node("CampsiteSign") as SignBoard).sinhala_text, "කඳවුරු බිම")
	for exit_name: String in ["ReturnSignStart", "ReturnSignCampsite"]:
		var exit: MapExit = features.get_node(exit_name) as MapExit
		assert_eq(exit.get_prompt(), "Return to village")
		assert_eq(exit.target_map, MapCatalog.VILLAGE)
		assert_eq(exit.target_entry, &"trail_gate")
		assert_false(exit.warn_without_water)
		assert_eq((exit.get_node("Board") as SignBoard).sinhala_text, "ගමට ආපසු")
	# Sinhala sits above the English on both faces.
	var labels: Array[Node] = first.find_children("*", "Label3D", true, false)
	for label: Node in labels:
		if (label as Label3D).text == "කඳවුරු බිම":
			for other: Node in labels:
				if (other as Label3D).text == "Campsite 1,200 m":
					assert_true((label as Label3D).position.y > (other as Label3D).position.y)


# ---- Checkpoints, discovery, campsite ------------------------------------------

func _stand_at(player: PlayerMovement, feet: Vector3) -> void:
	player.teleport_to(feet + Vector3.UP * 0.05, 0.0)
	await _tree().physics_frame
	await _tree().physics_frame
	await _tree().physics_frame


func test_checkpoints_register_once_and_become_the_last_checkpoint() -> void:
	var map: GameMap = await _add_trail()
	TrailManager.reset()
	var player: PlayerMovement = _add_player()
	player.set_physics_process(false)
	var heard: Array = []
	var listener: Callable = func(id: StringName, first: bool) -> void: heard.append([id, first])
	TrailManager.checkpoint_reached.connect(listener)
	var path: TrailPath = _shape().path
	await _stand_at(player, _shape().ground(path.position_at(220.0)))
	assert_true(TrailManager.has_reached(&"cp1"), "cp1 reached")
	assert_eq(TrailManager.last_checkpoint, &"cp1")
	await _stand_at(player, _shape().ground(path.position_at(300.0)))
	await _stand_at(player, _shape().ground(path.position_at(220.0)))
	assert_eq(heard.size(), 1, "walking through again sends nothing")
	await _stand_at(player, _shape().ground(path.position_at(640.0)))
	assert_eq(TrailManager.last_checkpoint, &"cp2")
	assert_eq(heard, [[&"cp1", true], [&"cp2", true]])
	TrailManager.checkpoint_reached.disconnect(listener)


func test_the_discovery_registers_once_within_reach() -> void:
	var map: GameMap = await _add_trail()
	TrailManager.reset()
	var player: PlayerMovement = _add_player()
	player.set_physics_process(false)
	var spot: TrailSpot = TRAIL.get_first_spot(TrailSpot.Kind.DISCOVERY)
	var stone: Vector2 = _shape().spot_position(spot)
	var path: TrailPath = _shape().path
	# On the path (20 m away) nothing happens.
	await _stand_at(player, _shape().ground(path.position_at(spot.distance)))
	assert_false(TrailManager.has_found(spot.id), "not found from the path")
	var away: Vector2 = (path.position_at(spot.distance) - stone).normalized()
	await _stand_at(player, _shape().ground(stone + away * 3.2))
	assert_false(TrailManager.has_found(spot.id), "not found 3.2 m away")
	var heard: Array = []
	var listener: Callable = func(id: StringName, display_name: String) -> void:
		heard.append([id, display_name])
	TrailManager.discovery_found.connect(listener)
	await _stand_at(player, _shape().ground(stone + away * 2.3))
	assert_true(TrailManager.has_found(spot.id), "found 2.3 m away")
	await _stand_at(player, _shape().ground(stone + away * 6.0))
	await _stand_at(player, _shape().ground(stone + away * 2.3))
	assert_eq(heard, [[&"old_stone_marker", "Old Stone Marker"]], "once")
	TrailManager.discovery_found.disconnect(listener)


func test_arriving_at_the_campsite_finishes_the_trail() -> void:
	var map: GameMap = await _add_trail()
	TrailManager.reset()
	var player: PlayerMovement = _add_player()
	player.set_physics_process(false)
	assert_false(TrailManager.finished)
	await _stand_at(player, map.get_spawn(&"campsite").global_position)
	assert_true(TrailManager.finished, "arrived at the campsite")
