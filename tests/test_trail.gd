extends "res://tests/base_test_case.gd"
## Trail map tests (step 8B1): the path's length, walk time, climb and
## winding; the ground (slopes, no cliff beside the path, collision matching
## the mesh); map edges and fall limit; entries on clear ground; solids tall
## enough; a physics walker that walks the whole path both ways; a stuck scan
## along the trail; the budget; signs; and checkpoints, the discovery and the
## campsite registering through TrailManager. Each test that needs collision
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

func test_slopes_inside_the_map_are_walkable() -> void:
	var shape: TrailShape = _shape()
	var worst: float = 0.0
	var n: int = TrailShape.CELLS
	for j: int in n:
		for i: int in n:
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
	for direction: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var inside: Vector3 = direction * (TrailShape.HALF - 10.0)
		var top: float = maxf(shape.height(inside.x, inside.z),
				shape.height(inside.x + direction.x * 10.0, inside.z + direction.z * 10.0))
		for lift: float in [1.0, 60.0]:
			var from: Vector3 = inside + Vector3.UP * (top + lift)
			var hit: Dictionary = _space(map).intersect_ray(
					PhysicsRayQueryParameters3D.create(from, from + direction * 20.0))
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
	var near_path: Callable = func(x: float, z: float) -> bool:
		return shape.approx_distance(x, z) <= 26.0
	var started: int = Time.get_ticks_msec()
	var result: Dictionary = WalkScan.find_traps(_space(map), Vector2(-199, -199),
			Vector2i(399, 399), 1.0, map.get_spawn().global_position, 150.0, -50.0, near_path)
	print("    stuck scan: %d cells reachable, %.1f s" % [result["reach"],
			float(Time.get_ticks_msec() - started) / 1000.0])
	assert_true(result["start_walkable"], "the start is walkable")
	var traps: PackedStringArray = result["traps"]
	assert_true(traps.is_empty(), "%d trap spots, e.g. %s" % [traps.size(), ", ".join(traps.slice(0, 8))])
	assert_true(result["reach"] > 40000, "the whole trail is reachable (%d cells)" % result["reach"])
	# The campsite and the discovery are among the reachable cells.
	for target: Vector2 in [shape.campsite_centre(),
			shape.spot_position(TRAIL.get_first_spot(TrailSpot.Kind.DISCOVERY))]:
		var feet: Vector3 = shape.ground(target)
		assert_true(MovementScript.is_start_clear(_space(map), feet + Vector3(1.2, 0, 1.2)) \
				or MovementScript.is_start_clear(_space(map), feet + Vector3(-1.2, 0, -1.2)),
				"room to stand near %s" % target)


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
