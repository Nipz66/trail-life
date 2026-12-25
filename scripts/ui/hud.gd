class_name Hud
extends CanvasLayer
## Shows the money balance and the interaction prompt. Display only: reads the
## balance on load, then follows EconomyManager.money_changed. The prompt text
## is given to it by the game world; it decides nothing.

var _prompt_text: String = ""
var _prompt_hidden: bool = false

@onready var _money_label: Label = %MoneyLabel
@onready var _prompt_label: Label = %PromptLabel


func _ready() -> void:
	_show_balance(EconomyManager.balance)
	EconomyManager.money_changed.connect(_show_balance)
	set_prompt("")


## Empty text hides the prompt.
func set_prompt(text: String) -> void:
	_prompt_text = text
	_refresh_prompt()


## Hides the prompt while a screen covers the world (it keeps the text, so
## showing it again needs no new text from the player).
func set_prompt_hidden(hidden: bool) -> void:
	_prompt_hidden = hidden
	_refresh_prompt()


func _refresh_prompt() -> void:
	_prompt_label.text = _prompt_text
	_prompt_label.visible = not _prompt_text.is_empty() and not _prompt_hidden


func _show_balance(new_balance: int) -> void:
	_money_label.text = EconomyManager.format_money(new_balance)
