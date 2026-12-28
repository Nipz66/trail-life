class_name ScreenFade
extends CanvasLayer
## A black cover for fades (a collapse now, map changes in step 8B). It sits
## above the HUD and the screens but below the pause menu (layer 10). Display
## only: the world decides when to fade. Both functions can be awaited.

const DEFAULT_SECONDS: float = 0.4

var _tween: Tween = null

@onready var _cover: ColorRect = $Cover


func _ready() -> void:
	_cover.color = Color(0, 0, 0, 0)
	_cover.visible = false


## Fades to black. While it runs and while black, the cover also stops clicks.
func fade_out(seconds: float = DEFAULT_SECONDS) -> void:
	await _fade_to(1.0, seconds)


func fade_in(seconds: float = DEFAULT_SECONDS) -> void:
	await _fade_to(0.0, seconds)
	_cover.visible = false


## True while the screen is black or fading.
func is_covering() -> bool:
	return _cover.visible


func _fade_to(alpha: float, seconds: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_cover.visible = true
	if seconds <= 0.0:
		_cover.color.a = alpha
		return
	_tween = create_tween()
	_tween.tween_property(_cover, "color:a", alpha, seconds)
	await _tween.finished
