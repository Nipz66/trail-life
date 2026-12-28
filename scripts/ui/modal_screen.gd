class_name ModalScreen
extends CanvasLayer
## Base for the full screens that cover the world (job, shop, inventory). It
## holds the one rule they share: while a screen is open, the world is frozen
## and the mouse is free. The game world listens to opened and closed and does
## that for every screen in the same way, so no screen copies it.
##
## Esc is never taken by a screen, so it opens the pause menu (Resume keeps the
## mouse free while a screen is open). The one exception: while a screen has a
## question open (_has_open_question), Esc closes only that question. Losing
## window focus opens the pause menu, which is the same for every screen.

## Emitted when the screen opens.
signal opened
## Emitted when the screen closes.
signal closed


func _ready() -> void:
	hide()


func is_open() -> bool:
	return visible


func open_screen() -> void:
	if visible:
		return
	show()
	opened.emit()


func close_screen() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _has_open_question():
		# Esc closes only the question. The pause menu never sees this press.
		if event.is_action_pressed("pause"):
			_dismiss_question()
			get_viewport().set_input_as_handled()
		return
	_on_screen_input(event)


## Override: true while a Yes/No question is open.
func _has_open_question() -> bool:
	return false


## Override: close the open question without answering it.
func _dismiss_question() -> void:
	pass


## Override: keys for the screen itself. Called only when no question is open.
func _on_screen_input(_event: InputEvent) -> void:
	pass
