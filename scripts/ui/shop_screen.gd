class_name ShopScreen
extends ModalScreen
## The village shop: every item with its weight and price, and a Buy button.
## Display only. Buying is InventoryManager.buy_item(), which checks the item,
## the room and the money and either does everything or nothing; the screen
## shows the message it gets back.

const NAME_WIDTH: float = 190.0
const WEIGHT_WIDTH: float = 90.0
const PRICE_WIDTH: float = 100.0
const COLOR_GOOD: Color = Color(0.45, 0.95, 0.5)
const COLOR_BAD: Color = Color(1.0, 0.55, 0.45)

@onready var _balance_label: Label = %TopRightLabel
@onready var _capacity_label: Label = %CapacityLabel
@onready var _rows: VBoxContainer = %Rows
@onready var _status_label: Label = %StatusLabel
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	super()
	_close_button.pressed.connect(close_screen)
	_build_rows()
	EconomyManager.money_changed.connect(_on_money_changed)
	InventoryManager.inventory_changed.connect(_refresh)


func open_screen() -> void:
	if visible:
		return
	get_viewport().gui_release_focus()
	_status_label.text = ""
	_refresh()
	super()
	_close_button.grab_focus()


func _on_money_changed(_balance: int) -> void:
	_refresh()


func _refresh() -> void:
	_balance_label.text = EconomyManager.format_money(EconomyManager.balance)
	_capacity_label.text = "Carrying %s of %s" % [
			ItemData.format_grams(InventoryManager.get_weight()),
			ItemData.format_grams(InventoryManager.get_capacity())]


func _on_buy_pressed(item_id: String) -> void:
	var result: Dictionary = InventoryManager.buy_item(item_id)
	_status_label.text = result["message"]
	_status_label.modulate = COLOR_GOOD if result["ok"] else COLOR_BAD


func _build_rows() -> void:
	for child: Node in _rows.get_children():
		child.queue_free()
	for item: ItemData in ItemCatalog.all():
		_rows.add_child(_make_row(item))


func _make_row(item: ItemData) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	var name_label: Label = Label.new()
	name_label.text = item.display_name
	name_label.custom_minimum_size.x = NAME_WIDTH
	name_label.add_theme_font_size_override("font_size", 20)
	row.add_child(name_label)

	var description: Label = Label.new()
	description.text = item.description
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 15)
	row.add_child(description)

	var weight: Label = Label.new()
	weight.text = ItemData.format_grams(item.weight)
	weight.custom_minimum_size.x = WEIGHT_WIDTH
	weight.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(weight)

	var price: Label = Label.new()
	price.text = EconomyManager.format_money(item.price)
	price.custom_minimum_size.x = PRICE_WIDTH
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(price)

	var button: Button = Button.new()
	button.text = "Buy"
	button.custom_minimum_size = Vector2(80, 36)
	button.pressed.connect(_on_buy_pressed.bind(item.id))
	row.add_child(button)
	return row
