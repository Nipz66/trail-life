extends CanvasLayer
## Shows the money balance. Display only: reads the balance on load, then
## follows EconomyManager.money_changed.

@onready var _money_label: Label = %MoneyLabel


func _ready() -> void:
	_show_balance(EconomyManager.balance)
	EconomyManager.money_changed.connect(_show_balance)


func _show_balance(new_balance: int) -> void:
	_money_label.text = EconomyManager.format_money(new_balance)
