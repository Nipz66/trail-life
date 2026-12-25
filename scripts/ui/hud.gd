class_name Hud
extends CanvasLayer
## Shows the money balance and the interaction prompt. Display only: reads the
## balance on load, then follows EconomyManager.money_changed. The prompt text
## is given to it by the game world; it decides nothing.

@onready var _money_label: Label = %MoneyLabel
@onready var _prompt_label: Label = %PromptLabel


func _ready() -> void:
	_show_balance(EconomyManager.balance)
	EconomyManager.money_changed.connect(_show_balance)
	set_prompt("")


## Empty text hides the prompt.
func set_prompt(text: String) -> void:
	_prompt_label.text = text
	_prompt_label.visible = not text.is_empty()


func _show_balance(new_balance: int) -> void:
	_money_label.text = EconomyManager.format_money(new_balance)
