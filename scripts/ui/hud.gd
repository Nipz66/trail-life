class_name Hud
extends CanvasLayer
## Shows the money balance, the four survival bars (StatBar nodes, which
## follow SurvivalManager themselves), the interaction prompt and a short
## message line. Display only: reads the balance on load, then follows
## EconomyManager.money_changed. The prompt and the messages are given to it by
## the game world; it decides nothing.

const MESSAGE_SECONDS: float = 4.0
const MESSAGE_FADE_SECONDS: float = 0.6

var _prompt_text: String = ""
var _prompt_hidden: bool = false
var _message_tween: Tween = null

@onready var _money_label: Label = %MoneyLabel
@onready var _prompt_label: Label = %PromptLabel
@onready var _message_label: Label = %MessageLabel


func _ready() -> void:
	_show_balance(EconomyManager.balance)
	EconomyManager.money_changed.connect(_show_balance)
	set_prompt("")
	_message_label.modulate.a = 0.0


## Empty text hides the prompt.
func set_prompt(text: String) -> void:
	_prompt_text = text
	_refresh_prompt()


## Hides the prompt while a screen covers the world (it keeps the text, so
## showing it again needs no new text from the player).
func set_prompt_hidden(hidden: bool) -> void:
	_prompt_hidden = hidden
	_refresh_prompt()


## Shows a line of text for a few seconds, then fades it out. Empty text hides it.
func show_message(text: String) -> void:
	if _message_tween != null and _message_tween.is_valid():
		_message_tween.kill()
	_message_label.text = text
	if text.is_empty():
		_message_label.modulate.a = 0.0
		return
	_message_label.modulate.a = 1.0
	_message_tween = create_tween()
	_message_tween.tween_interval(MESSAGE_SECONDS)
	_message_tween.tween_property(_message_label, "modulate:a", 0.0, MESSAGE_FADE_SECONDS)


func _refresh_prompt() -> void:
	_prompt_label.text = _prompt_text
	_prompt_label.visible = not _prompt_text.is_empty() and not _prompt_hidden


func _show_balance(new_balance: int) -> void:
	_money_label.text = EconomyManager.format_money(new_balance)
