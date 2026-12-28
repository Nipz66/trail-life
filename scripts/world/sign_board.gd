@tool
class_name SignBoard
extends Node3D
## A painted sign: a board with a white frame, a Sinhala line above an
## English line, optionally on two posts that stand behind the board (so the
## front reads cleanly). Text is readable from both sides and scales with the
## board height. The back shows the same text unless it has its own (the
## trail's distance signs: "Campsite" on the front, "Village" on the back).
## The board faces local +Z. Sinhala uses the system font fallback for now
## (Windows ships Nirmala UI); a bundled font may replace it later.

## Text pixel size for a board 1.2 m tall (scaled with the board).
const TEXT_PIXEL_SIZE: float = 0.006
const BOARD_THICKNESS: float = 0.1
const POST_SIZE: float = 0.14

@export var sinhala_text: String = "":
	set(value):
		sinhala_text = value
		_queue_build()
@export var english_text: String = "":
	set(value):
		english_text = value
		_queue_build()
## Back text. Both empty: the back repeats the front.
@export var back_sinhala_text: String = "":
	set(value):
		back_sinhala_text = value
		_queue_build()
@export var back_english_text: String = "":
	set(value):
		back_english_text = value
		_queue_build()
@export var board_size: Vector2 = Vector2(2.4, 0.95):
	set(value):
		board_size = value
		_queue_build()
@export var board_colour: VillagePalette.Swatch = VillagePalette.Swatch.TILE_ROOF:
	set(value):
		board_colour = value
		_queue_build()
## Over 0: the board stands on two posts this tall (with collision).
@export var post_height: float = 0.0:
	set(value):
		post_height = value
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
	var board_y: float = post_height + board_size.y * 0.5
	var white: Color = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	kit.block(Vector3(0, board_y, 0), Vector3(board_size.x + 0.12, board_size.y + 0.12, 0.06), white)
	kit.block(Vector3(0, board_y, 0), Vector3(board_size.x, board_size.y, BOARD_THICKNESS),
			VillagePalette.colour(board_colour))
	if post_height > 0.0:
		var body := StaticBody3D.new()
		body.name = "Posts"
		_add(body)
		# Posts behind the board, from the ground to just under its top edge.
		var post_top: float = board_y + board_size.y * 0.5 - 0.06
		var post_z: float = -(BOARD_THICKNESS + POST_SIZE) * 0.5
		for side: float in [-1.0, 1.0]:
			var center: Vector3 = Vector3(side * (board_size.x * 0.5 - 0.3), post_top * 0.5, post_z)
			var size: Vector3 = Vector3(POST_SIZE, post_top, POST_SIZE)
			kit.block(center, size, VillagePalette.colour(VillagePalette.Swatch.WOOD))
			var shape := BoxShape3D.new()
			shape.size = size
			var collision := CollisionShape3D.new()
			collision.shape = shape
			collision.position = center
			body.add_child(collision)
	var mesh := MeshInstance3D.new()
	mesh.name = "BoardMesh"
	mesh.mesh = kit.commit(VillagePalette.solid_material())
	_add(mesh)

	var own_back: bool = not back_sinhala_text.is_empty() or not back_english_text.is_empty()
	for facing: float in [1.0, -1.0]:
		var back: bool = facing < 0.0 and own_back
		var sinhala: String = back_sinhala_text if back else sinhala_text
		# English alone (the checkpoint banners) sits in the middle.
		var english_y: float = board_y if sinhala.is_empty() \
				else board_y - board_size.y * 0.24
		_add_label(sinhala, 72, board_y + board_size.y * 0.2, facing)
		_add_label(back_english_text if back else english_text, 56, english_y, facing)


func _add_label(text: String, font_size: int, y: float, facing: float) -> void:
	if text.is_empty():
		return
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = TEXT_PIXEL_SIZE * board_size.y / 1.2
	label.modulate = VillagePalette.colour(VillagePalette.Swatch.TRIM_WHITE)
	label.outline_size = 0
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.position = Vector3(0, y, facing * (BOARD_THICKNESS * 0.5 + 0.006))
	if facing < 0.0:
		label.rotation = Vector3(0, PI, 0)
	_add(label)


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)
