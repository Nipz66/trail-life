class_name TrailFeatures
extends Node3D
## Builds everything along a trail that is not ground, from its TrailData and
## TrailShape, when it enters the tree (8B1: simple shapes):
## - the start: two stone pillars and a "Return to village" sign behind the
##   start (a MapExit), and the entry "start" (also the map's spawn point);
## - a distance sign every `sign_interval` metres: "Campsite N m" on the front
##   (toward a hiker coming from the start), "Village N m" on the back;
## - each checkpoint: a banner on two posts across the path ("නැවතුම 1" above
##   "CHECKPOINT 1"), a TrailCheckpoint area and an entry of the same id (a few
##   metres on);
## - the water point (a WaterSource built as a hill spring with a bamboo
##   spout) with its sign, the rest area (a shelter with a bench), the hidden
##   discovery (an old stone marker in a clearing at the end of a bent side
##   passage, hidden by boulders and plants (TrailScenery); no sign, only a
##   small cairn where the passage leaves the path; a TrailDiscovery area);
## - the campsite: its sign, the TrailCampsiteArea, the entry "campsite" and a
##   second "Return to village" sign at the far side of the pad;
## - a red-and-white pole on the outside of every sharp bend, so the way on
##   is always clear.
## Props share one mesh; their solids are one StaticBody3D. Every solid is at
## least 1.9 m tall (nothing to get stuck on). Not a @tool: the interactive
## nodes only work in the game.

const RETURN_PROMPT: String = "Return to village"
const SINHALA_CAMPSITE: String = "කඳවුරු බිම"
const SINHALA_VILLAGE: String = "ගම"
const SINHALA_WATER: String = "වතුර"
const SINHALA_RETURN: String = "ගමට ආපසු"

const SIGN_OFFSET: float = 3.9
const SIGN_SIZE: Vector2 = Vector2(2.8, 1.0)
const SIGN_POST_HEIGHT: float = 1.4
## Signs and posts reach this far into the ground (slopes never show a gap).
const SINK: float = 0.3
const CHECKPOINT_BANNER: Vector2 = Vector2(4.6, 0.95)
const CHECKPOINT_POST_HEIGHT: float = 2.6
const CHECKPOINT_AREA: Vector3 = Vector3(12.0, 5.0, 3.0)
## Checkpoint entries (where a collapse wakes the player) are this far past
## the banner.
const CHECKPOINT_ENTRY_AHEAD: float = 4.0
const START_ENTRY_AHEAD: float = 4.0
const START_SIGN_BEHIND: float = 4.5
const CAMPSITE_SIGN_BEFORE_END: float = 10.0
const CAMPSITE_RETURN_AHEAD: float = 6.5
const CAMPSITE_AREA_RADIUS: float = 7.0
const DISCOVERY_REACH: float = 2.5
const BEND_ANGLE_DEGREES: float = 35.0
const BEND_SPACING: float = 30.0
const BEND_POLE_OFFSET: float = 2.6
const BEND_CLEARANCE: float = 10.0

@export var trail: TrailData = null

var _shape: TrailShape = null
var _kit: MeshKit = null
var _solids: StaticBody3D = null
var _entries: Node3D = null
## Distances along the path that already hold a sign or a feature.
var _taken: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	build()


func build() -> void:
	for child: Node in get_children():
		child.free()
	_taken.clear()
	if trail == null:
		push_warning("TrailFeatures: no trail set.")
		return
	_shape = TrailShape.for_trail(trail)
	_kit = MeshKit.new()
	_solids = StaticBody3D.new()
	_solids.name = "Solids"
	add_child(_solids)
	_entries = Node3D.new()
	_entries.name = "Entries"
	add_child(_entries)

	_build_start()
	_build_distance_signs()
	for spot: TrailSpot in trail.get_spots(TrailSpot.Kind.CHECKPOINT):
		_build_checkpoint(spot)
	for spot: TrailSpot in trail.get_spots(TrailSpot.Kind.WATER):
		_build_water(spot)
	for spot: TrailSpot in trail.get_spots(TrailSpot.Kind.REST):
		_build_rest(spot)
	for spot: TrailSpot in trail.get_spots(TrailSpot.Kind.DISCOVERY):
		_build_discovery(spot)
	_build_campsite()
	_build_bend_poles()

	var mesh := MeshInstance3D.new()
	mesh.name = "PropsMesh"
	mesh.mesh = _kit.commit(VillagePalette.solid_material())
	add_child(mesh)


## Distances (metres along the path) of the bends that get a pole.
func get_bend_distances() -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	for pole: Node in get_tree().get_nodes_in_group("trail_bend_poles"):
		if is_ancestor_of(pole):
			result.append(pole.get_meta("distance", 0.0))
	return result


# ---- Pieces --------------------------------------------------------------------

func _path() -> TrailPath:
	return _shape.path


func _ground(p: Vector2) -> Vector3:
	return _shape.ground(p)


func _build_start() -> void:
	var path: TrailPath = _path()
	var yaw: float = path.yaw_at(0.0)
	# Two stone pillars either side of the path, just past the start.
	var stone: Color = VillagePalette.colour(VillagePalette.Swatch.TIN_ROOF)
	var stone_top: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.15)
	for side: float in [-1.0, 1.0]:
		var foot: Vector3 = _ground(path.offset_point(1.5, side * 2.4))
		_solid_box(foot + Vector3.UP * (2.6 - SINK) * 0.5, Vector3(0.6, 2.6 + SINK, 0.6), yaw, stone)
		_kit.box(Transform3D(Basis(Vector3.UP, yaw), foot + Vector3.UP * 2.68),
				Vector3(0.75, 0.16, 0.75), stone_top)
	_taken.append(0.0)
	var behind: Vector2 = path.position_at(0.0) - path.tangent_at(0.0) * START_SIGN_BEHIND
	_add_return_sign("ReturnSignStart", _ground(behind), yaw + PI)
	var entry: Marker3D = _add_entry(&"start", START_ENTRY_AHEAD)
	entry.add_to_group("spawn_point")


func _build_distance_signs() -> void:
	var path: TrailPath = _path()
	var s: float = trail.sign_interval
	while s < path.length - trail.sign_interval * 0.5:
		var to_campsite: int = int(round((path.length - s) / 10.0)) * 10
		var to_village: int = int(round(s / 10.0)) * 10
		var board: SignBoard = _make_board(SINHALA_CAMPSITE, "Campsite %s m" % _with_commas(to_campsite),
				SIGN_SIZE, VillagePalette.Swatch.WOOD)
		board.back_sinhala_text = SINHALA_VILLAGE
		board.back_english_text = "Village %s m" % _with_commas(to_village)
		board.name = "DistanceSign%d" % int(s)
		_place_board(board, path.offset_point(s, SIGN_OFFSET), path.yaw_at(s))
		_taken.append(s)
		s += trail.sign_interval


func _build_checkpoint(spot: TrailSpot) -> void:
	var path: TrailPath = _path()
	var s: float = spot.distance
	var yaw: float = path.yaw_at(s)
	var centre: Vector3 = _ground(path.position_at(s))
	var banner: SignBoard = _make_board(spot.sinhala_name, spot.display_name.to_upper(), CHECKPOINT_BANNER,
			VillagePalette.Swatch.TEA)
	banner.name = "Banner_%s" % spot.id
	banner.post_height = CHECKPOINT_POST_HEIGHT + SINK
	banner.position = centre + Vector3.DOWN * SINK
	banner.rotation.y = yaw
	add_child(banner)

	var area := TrailCheckpoint.new()
	area.name = "Checkpoint_%s" % spot.id
	area.checkpoint_id = spot.id
	var box := BoxShape3D.new()
	box.size = CHECKPOINT_AREA
	var shape := CollisionShape3D.new()
	shape.shape = box
	area.add_child(shape)
	area.position = centre + Vector3.UP * CHECKPOINT_AREA.y * 0.5
	area.rotation.y = yaw
	add_child(area)
	_add_entry(spot.id, s + CHECKPOINT_ENTRY_AHEAD)
	_taken.append(s)


func _build_water(spot: TrailSpot) -> void:
	var path: TrailPath = _path()
	var spot_point: Vector2 = _shape.spot_position(spot)
	var to_path: Vector2 = path.position_at(spot.distance) - spot_point
	var tap := WaterSource.new()
	tap.name = "WaterPoint"
	tap.spring = true
	tap.prompt_text = "Water"
	tap.collision_layer = 5
	tap.collision_mask = 0
	tap.add_to_group("interactables")
	tap.add_to_group("water_sources")
	tap.position = _ground(spot_point) + Vector3.UP * WaterSource.ORIGIN_HEIGHT
	# The basin (local +Z) faces the path.
	tap.rotation.y = atan2(to_path.x, to_path.y)
	add_child(tap)
	var sign_s: float = spot.distance - 8.0
	var board: SignBoard = _make_board(SINHALA_WATER, "Water", Vector2(1.8, 0.9),
			VillagePalette.Swatch.WALL_TEAL)
	board.name = "WaterSign"
	_place_board(board, path.offset_point(sign_s, SIGN_OFFSET - 0.4), path.yaw_at(sign_s))
	_taken.append(spot.distance)


func _build_rest(spot: TrailSpot) -> void:
	var path: TrailPath = _path()
	var yaw: float = path.yaw_at(spot.distance)
	var centre: Vector3 = _ground(_shape.spot_position(spot))
	var basis := Basis(Vector3.UP, yaw)
	var wood: Color = VillagePalette.colour(VillagePalette.Swatch.WOOD)
	var dark_wood: Color = VillagePalette.shade(VillagePalette.Swatch.WOOD, -0.2)
	var roof: Color = VillagePalette.colour(VillagePalette.Swatch.TILE_ROOF)
	# Four posts (solid), a roof (not solid, well above the head) and a bench
	# along the back (not solid: it is lower than a wall).
	for corner: Vector2 in [Vector2(-1.9, -1.4), Vector2(1.9, -1.4), Vector2(-1.9, 1.4), Vector2(1.9, 1.4)]:
		var foot: Vector3 = centre + basis * Vector3(corner.x, 0, corner.y)
		_solid_box(foot + Vector3.UP * (2.5 - SINK) * 0.5, Vector3(0.18, 2.5 + SINK, 0.18), yaw, wood)
	_kit.box(Transform3D(basis, centre + Vector3.UP * 2.56), Vector3(4.6, 0.12, 3.6), roof, true)
	_kit.box(Transform3D(basis * Basis(Vector3.RIGHT, -0.12), centre + basis * Vector3(0, 2.72, 0.2)),
			Vector3(4.4, 0.08, 2.6), VillagePalette.shade(VillagePalette.Swatch.TILE_ROOF, -0.1), true)
	var seat: Vector3 = centre + basis * Vector3(0, 0.45, -0.9)
	_kit.box(Transform3D(basis, seat), Vector3(2.4, 0.07, 0.45), wood)
	_kit.box(Transform3D(basis, centre + basis * Vector3(0, 0.78, -1.12)), Vector3(2.4, 0.3, 0.05), wood)
	for x: float in [-1.0, 1.0]:
		_kit.box(Transform3D(basis, centre + basis * Vector3(x, 0.22, -0.9)), Vector3(0.08, 0.44, 0.4), dark_wood)
	_taken.append(spot.distance)


func _build_discovery(spot: TrailSpot) -> void:
	var path: TrailPath = _path()
	var yaw: float = path.yaw_at(spot.distance)
	var spot_point: Vector2 = _shape.spot_position(spot)
	var foot: Vector3 = _ground(spot_point)
	var stone: Color = VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.12)
	var moss: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.1)
	# An old standing stone with worn bands and a mossy cap.
	_solid_box(foot + Vector3.UP * (1.95 - SINK) * 0.5, Vector3(0.5, 1.95 + SINK, 0.42), yaw, stone)
	for band_y: float in [0.5, 1.2]:
		_kit.box(Transform3D(Basis(Vector3.UP, yaw), foot + Vector3.UP * band_y),
				Vector3(0.54, 0.08, 0.46), VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, -0.3))
	_kit.box(Transform3D(Basis(Vector3.UP, yaw), foot + Vector3.UP * 1.98), Vector3(0.56, 0.08, 0.48), moss)
	# The one hint from the path: a small cairn of flat stones where the
	# passage to the stone leaves the path (low, no collision).
	var passage: PackedVector2Array = TrailCorridor.for_trail(trail).passage
	if passage.size() >= 2:
		var mouth: Vector2 = passage[0]
		var cairn_at: Vector2 = mouth + (mouth - path.position_at(spot.distance - 9.0)).normalized() * 0.2 \
				+ path.tangent_at(spot.distance) * 2.3
		var base: Vector3 = _ground(cairn_at)
		var heights: Array[float] = [0.0, 0.17, 0.31, 0.43]
		var sizes: Array[Vector3] = [Vector3(0.55, 0.2, 0.45), Vector3(0.42, 0.16, 0.36),
				Vector3(0.32, 0.14, 0.27), Vector3(0.2, 0.12, 0.18)]
		for k: int in heights.size():
			_kit.ball(Transform3D(Basis(Vector3.UP, 0.7 * float(k)).scaled(sizes[k]),
					base + Vector3.UP * (heights[k] + sizes[k].y * 0.6)), stone,
					VillagePalette.shade(VillagePalette.Swatch.TIN_ROOF, 0.05))

	var area := TrailDiscovery.new()
	area.name = "Discovery_%s" % spot.id
	area.discovery_id = spot.id
	area.display_name = spot.display_name
	var sphere := SphereShape3D.new()
	# Registers when the player's body (radius 0.4) is within DISCOVERY_REACH.
	sphere.radius = DISCOVERY_REACH - 0.4
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	area.add_child(shape)
	area.position = foot + Vector3.UP * 0.9
	add_child(area)
	_taken.append(spot.distance)


func _build_campsite() -> void:
	var path: TrailPath = _path()
	var end: float = path.length
	var centre: Vector2 = _shape.campsite_centre()
	var yaw: float = path.yaw_at(end)
	var sign_s: float = end - CAMPSITE_SIGN_BEFORE_END
	var board: SignBoard = _make_board(SINHALA_CAMPSITE, "Campsite", SIGN_SIZE,
			VillagePalette.Swatch.WOOD)
	board.name = "CampsiteSign"
	_place_board(board, path.offset_point(sign_s, -SIGN_OFFSET), path.yaw_at(sign_s))
	var far_side: Vector2 = centre + path.tangent_at(end) * CAMPSITE_RETURN_AHEAD
	_add_return_sign("ReturnSignCampsite", _ground(far_side), yaw)

	var area := TrailCampsiteArea.new()
	area.name = "CampsiteArea"
	var cylinder := CylinderShape3D.new()
	cylinder.radius = CAMPSITE_AREA_RADIUS
	cylinder.height = 5.0
	var shape := CollisionShape3D.new()
	shape.shape = cylinder
	area.add_child(shape)
	area.position = _ground(centre) + Vector3.UP * 2.5
	add_child(area)

	var entry := Marker3D.new()
	entry.name = "campsite"
	entry.position = _ground(centre) + Vector3.UP * 0.05
	entry.rotation.y = yaw
	_entries.add_child(entry)
	_taken.append(end)


## A pole on the outside of each sharp bend, at least BEND_SPACING apart and
## clear of signs and features.
func _build_bend_poles() -> void:
	var path: TrailPath = _path()
	var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	var red: Color = VillagePalette.colour(VillagePalette.Swatch.TILE_ROOF)
	var last: float = -INF
	var s: float = 15.0
	while s < path.length - 15.0:
		var before: Vector2 = path.tangent_at(s - 10.0)
		var after: Vector2 = path.tangent_at(s + 10.0)
		var turn: float = rad_to_deg(before.angle_to(after))
		if absf(turn) >= BEND_ANGLE_DEGREES and s - last >= BEND_SPACING and not _is_taken(s):
			# angle_to > 0 turns toward +z from +x, i.e. to the hiker's right.
			var offset: float = -signf(turn) * BEND_POLE_OFFSET
			var foot: Vector3 = _ground(path.offset_point(s, offset))
			var yaw: float = path.yaw_at(s)
			_solid_box(foot + Vector3.UP * (2.0 - SINK) * 0.5, Vector3(0.13, 2.0 + SINK, 0.13), yaw, white)
			_kit.box(Transform3D(Basis(Vector3.UP, yaw), foot + Vector3.UP * 1.6),
					Vector3(0.15, 0.3, 0.15), red)
			_kit.box(Transform3D(Basis(Vector3.UP, yaw), foot + Vector3.UP * 1.12),
					Vector3(0.15, 0.2, 0.15), red)
			var marker := Node3D.new()
			marker.name = "BendPole%d" % int(s)
			marker.position = foot
			marker.set_meta("distance", s)
			marker.add_to_group("trail_bend_poles")
			add_child(marker)
			last = s
		s += 2.0


# ---- Helpers -------------------------------------------------------------------

func _is_taken(s: float) -> bool:
	for taken: float in _taken:
		if absf(taken - s) < BEND_CLEARANCE:
			return true
	return false


func _add_entry(entry_name: StringName, s: float) -> Marker3D:
	var entry := Marker3D.new()
	entry.name = String(entry_name)
	entry.position = _ground(_path().position_at(s)) + Vector3.UP * 0.05
	entry.rotation.y = _path().yaw_at(s)
	_entries.add_child(entry)
	return entry


func _make_board(sinhala: String, english: String, size: Vector2,
		colour: VillagePalette.Swatch) -> SignBoard:
	var board := SignBoard.new()
	board.sinhala_text = sinhala
	board.english_text = english
	board.board_size = size
	board.board_colour = colour
	board.post_height = SIGN_POST_HEIGHT + SINK
	return board


## Stands a board on the ground at `at`, facing +Z toward `yaw`'s back.
func _place_board(board: SignBoard, at: Vector2, yaw: float) -> void:
	board.position = _ground(at) + Vector3.DOWN * SINK
	board.rotation.y = yaw
	add_child(board)


## A "Return to village" sign: a MapExit (E takes the player to the village
## gate) carrying a SignBoard. Its origin is the middle of the board (the line
## of sight aims there); its front faces `yaw`'s +Z.
func _add_return_sign(node_name: String, foot: Vector3, yaw: float) -> void:
	var board_middle: float = SIGN_POST_HEIGHT + SIGN_SIZE.y * 0.5
	var exit := MapExit.new()
	exit.name = node_name
	exit.prompt_text = RETURN_PROMPT
	exit.target_map = MapCatalog.VILLAGE
	exit.target_entry = &"trail_gate"
	exit.collision_layer = 5
	exit.collision_mask = 0
	exit.add_to_group("interactables")
	exit.add_to_group("map_exits")
	exit.position = foot + Vector3.UP * board_middle
	exit.rotation.y = yaw
	var top: float = SIGN_POST_HEIGHT + SIGN_SIZE.y + 0.06
	var box := BoxShape3D.new()
	box.size = Vector3(SIGN_SIZE.x + 0.12, top + SINK, 0.4)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = Vector3(0, (top - SINK) * 0.5 - board_middle, -0.1)
	exit.add_child(shape)
	var board: SignBoard = _make_board(SINHALA_RETURN, RETURN_PROMPT, SIGN_SIZE,
			VillagePalette.Swatch.TEA)
	board.name = "Board"
	board.position = Vector3(0, -board_middle - SINK, 0)
	exit.add_child(board)
	add_child(exit)


## A box drawn in the props mesh with a matching solid.
func _solid_box(centre: Vector3, size: Vector3, yaw: float, colour: Color) -> void:
	_kit.box(Transform3D(Basis(Vector3.UP, yaw), centre), size, colour)
	_solid_shape(centre, size, yaw)


func _solid_shape(centre: Vector3, size: Vector3, yaw: float) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = centre
	shape.rotation.y = yaw
	_solids.add_child(shape)


static func _with_commas(value: int) -> String:
	var digits: String = str(absi(value))
	var result: String = ""
	while digits.length() > 3:
		result = "," + digits.substr(digits.length() - 3) + result
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if value < 0 else "") + digits + result
