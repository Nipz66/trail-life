class_name ProductIcon
extends Control
## Draws a product as a simple shape in its own colours. Display only.
## Everything is drawn in a unit square and scaled to the control's size.

const OUTLINE_COLOR: Color = Color(0.1, 0.08, 0.06, 0.85)
const OUTLINE_WIDTH: float = 0.035

var _product: ProductData = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(product: ProductData, icon_size: Vector2) -> void:
	_product = product
	custom_minimum_size = icon_size
	queue_redraw()


func _draw() -> void:
	if _product == null:
		return
	var side: float = minf(size.x, size.y)
	var origin: Vector2 = (size - Vector2(side, side)) / 2.0
	draw_set_transform(origin, 0.0, Vector2(side, side))
	var main: Color = _product.color
	var accent: Color = _product.accent_color
	match _product.shape:
		ProductData.Shape.CUP:
			draw_arc(Vector2(0.83, 0.52), 0.13, -PI / 2.0, PI / 2.0, 12, OUTLINE_COLOR, 0.08)
			draw_arc(Vector2(0.83, 0.52), 0.13, -PI / 2.0, PI / 2.0, 12, main, 0.045)
			_polygon([Vector2(0.15, 0.3), Vector2(0.8, 0.3), Vector2(0.7, 0.85), Vector2(0.25, 0.85)], main)
			_polygon([Vector2(0.15, 0.3), Vector2(0.8, 0.3), Vector2(0.79, 0.4), Vector2(0.16, 0.4)], accent)
		ProductData.Shape.TALL_GLASS:
			_polygon([Vector2(0.3, 0.08), Vector2(0.7, 0.08), Vector2(0.64, 0.92), Vector2(0.36, 0.92)], main)
			_polygon([Vector2(0.3, 0.08), Vector2(0.7, 0.08), Vector2(0.685, 0.35), Vector2(0.315, 0.35)], accent)
		ProductData.Shape.SQUARE:
			_polygon([Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.9, 0.9), Vector2(0.1, 0.9)], main)
			draw_circle(Vector2(0.5, 0.5), 0.2, accent)
			draw_arc(Vector2(0.5, 0.5), 0.2, 0.0, TAU, 20, OUTLINE_COLOR, OUTLINE_WIDTH)
		ProductData.Shape.TRIANGLE:
			_polygon([Vector2(0.5, 0.08), Vector2(0.94, 0.86), Vector2(0.06, 0.86)], main)
			draw_circle(Vector2(0.5, 0.56), 0.07, accent)
		ProductData.Shape.DIAMOND:
			_polygon([Vector2(0.5, 0.06), Vector2(0.94, 0.5), Vector2(0.5, 0.94), Vector2(0.06, 0.5)], main)
			_polygon([Vector2(0.5, 0.3), Vector2(0.7, 0.5), Vector2(0.5, 0.7), Vector2(0.3, 0.5)], accent)
		ProductData.Shape.CIRCLE:
			draw_circle(Vector2(0.5, 0.55), 0.38, main)
			draw_arc(Vector2(0.5, 0.55), 0.38, 0.0, TAU, 28, OUTLINE_COLOR, OUTLINE_WIDTH)
			draw_circle(Vector2(0.5, 0.2), 0.12, accent)
			draw_arc(Vector2(0.5, 0.2), 0.12, 0.0, TAU, 16, OUTLINE_COLOR, OUTLINE_WIDTH)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _polygon(points: Array[Vector2], fill: Color) -> void:
	var packed: PackedVector2Array = PackedVector2Array(points)
	draw_colored_polygon(packed, fill)
	var outline: PackedVector2Array = packed.duplicate()
	outline.append(packed[0])
	draw_polyline(outline, OUTLINE_COLOR, OUTLINE_WIDTH)
