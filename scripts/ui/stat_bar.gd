class_name StatBar
extends Control
## One survival bar: an icon drawn in code, the stat's name, a fill bar and its
## number. At or below the low threshold the bar pulses and shows "LOW", so the
## warning does not depend on colour alone. Display only: it listens to
## SurvivalManager and decides nothing.

const ICON_SIZE: float = 26.0
const BAR_HEIGHT: float = 12.0
const COLOURS: Dictionary = {
	&"health": Color("e0584f"), &"energy": Color("f2c14e"),
	&"hunger": Color("e8964a"), &"hydration": Color("4fa8e8"),
}
const LABELS: Dictionary = {
	&"health": "Health", &"energy": "Energy", &"hunger": "Food", &"hydration": "Water",
}
const WARNING: Color = Color("ff8a70")
const PULSE_SPEED: float = 5.0

@export var stat: StringName = &"health"

var _value: float = 100.0
var _low: bool = false
var _time: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(250, 30)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_value = SurvivalManager.get_stat(stat)
	_low = SurvivalManager.is_low(stat)
	SurvivalManager.stat_changed.connect(_on_stat_changed)
	SurvivalManager.stat_low_changed.connect(_on_low_changed)
	set_process(_low)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _on_stat_changed(changed: StringName, value: float) -> void:
	if changed == stat:
		_value = value
		queue_redraw()


func _on_low_changed(changed: StringName, is_low: bool) -> void:
	if changed == stat:
		_low = is_low
		set_process(is_low)
		queue_redraw()


func _draw() -> void:
	var colour: Color = COLOURS.get(stat, Color.WHITE)
	var pulse: float = 0.5 + 0.5 * sin(_time * PULSE_SPEED) if _low else 1.0
	# Low: the bar keeps its own colour and pulses brighter, so the stat stays
	# recognisable; the word LOW says it in text too.
	var icon_colour: Color = colour.lerp(Color.WHITE, 0.5 * (1.0 - pulse)) if _low else colour
	# Dark disc behind the icon keeps it readable on any ground.
	var icon_centre: Vector2 = Vector2(ICON_SIZE * 0.5, size.y * 0.5)
	draw_circle(icon_centre, ICON_SIZE * 0.5, Color(0, 0, 0, 0.45))
	_draw_icon(icon_centre, icon_colour)

	var bar_left: float = ICON_SIZE + 8.0
	var bar_width: float = size.x - bar_left
	var font: Font = get_theme_default_font()
	var font_size: int = 13
	var name_text: String = LABELS.get(stat, String(stat))
	var text_y: float = 11.0
	_draw_outlined_text(font, Vector2(bar_left, text_y), name_text, font_size, Color.WHITE)
	var value_text: String = str(roundi(_value))
	var value_width: float = font.get_string_size(value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_draw_outlined_text(font, Vector2(size.x - value_width, text_y), value_text, font_size, Color.WHITE)
	if _low:
		_draw_outlined_text(font, Vector2(bar_left + 56.0, text_y), "LOW", font_size + 1, WARNING)

	var bar_rect := Rect2(bar_left, size.y - BAR_HEIGHT - 2.0, bar_width, BAR_HEIGHT)
	draw_rect(bar_rect.grow(1.5), Color(0, 0, 0, 0.55))
	draw_rect(bar_rect, Color(0.12, 0.12, 0.12, 0.9))
	var fill: Rect2 = bar_rect
	fill.size.x = bar_width * clampf(_value / 100.0, 0.0, 1.0)
	var fill_colour: Color = colour.lerp(Color.WHITE, 0.5 * (1.0 - pulse)) if _low else colour
	draw_rect(fill, fill_colour)


func _draw_outlined_text(font: Font, position_: Vector2, text: String, font_size: int, colour: Color) -> void:
	draw_string_outline(font, position_, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.85))
	draw_string(font, position_, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)


func _draw_icon(centre: Vector2, colour: Color) -> void:
	match String(stat):
		"health":
			# A heart: two circles and a triangle.
			draw_circle(centre + Vector2(-3.6, -2.6), 4.4, colour)
			draw_circle(centre + Vector2(3.6, -2.6), 4.4, colour)
			draw_colored_polygon(PackedVector2Array([
					centre + Vector2(-7.7, -1.6), centre + Vector2(7.7, -1.6),
					centre + Vector2(0, 7.6)]), colour)
		"energy":
			# A lightning bolt.
			draw_colored_polygon(PackedVector2Array([
					centre + Vector2(2.5, -9.0), centre + Vector2(-5.0, 1.2),
					centre + Vector2(-0.6, 1.2), centre + Vector2(-2.5, 9.0),
					centre + Vector2(5.2, -1.6), centre + Vector2(0.8, -1.6)]), colour)
		"hunger":
			# An apple: a round body, a stem and a leaf.
			draw_circle(centre + Vector2(0, 2.0), 6.2, colour)
			draw_rect(Rect2(centre + Vector2(-0.8, -7.4), Vector2(1.6, 4.0)), Color("6b4630"))
			draw_colored_polygon(PackedVector2Array([
					centre + Vector2(0.8, -5.2), centre + Vector2(5.8, -8.0),
					centre + Vector2(4.4, -3.4)]), Color("7bb74a"))
		"hydration":
			# A drop: a triangle on a circle.
			draw_circle(centre + Vector2(0, 3.0), 5.6, colour)
			draw_colored_polygon(PackedVector2Array([
					centre + Vector2(0, -9.0), centre + Vector2(-5.1, 1.6),
					centre + Vector2(5.1, 1.6)]), colour)
