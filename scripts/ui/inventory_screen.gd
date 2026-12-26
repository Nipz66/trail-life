class_name InventoryScreen
extends ModalScreen
## The inventory (I): equipped slots, carried items and their buttons. Display
## only. Every button calls InventoryManager, which decides; the screen shows
## the message it gets back. Dropping asks first; while that question is open,
## Esc closes only the question (see ModalScreen).

const NAME_WIDTH: float = 200.0
const COLOR_GOOD: Color = Color(0.45, 0.95, 0.5)
const COLOR_BAD: Color = Color(1.0, 0.55, 0.45)
const COLOR_HINT: Color = Color(0.75, 0.75, 0.75)
const SLOT_TITLES: Dictionary = {
	ItemData.Slot.BACK: "Back",
	ItemData.Slot.FEET: "Feet",
	ItemData.Slot.HAND: "Hand",
}

var _pending_drop_id: String = ""

@onready var _bottle_label: Label = %TopRightLabel
@onready var _capacity_label: Label = %CapacityLabel
@onready var _rows: VBoxContainer = %Rows
@onready var _status_label: Label = %StatusLabel
@onready var _close_button: Button = %CloseButton
@onready var _confirm_overlay: Control = %ConfirmOverlay
@onready var _question_label: Label = %QuestionLabel
@onready var _yes_button: Button = %YesButton
@onready var _no_button: Button = %NoButton


func _ready() -> void:
	super()
	_confirm_overlay.hide()
	_close_button.pressed.connect(close_screen)
	_yes_button.pressed.connect(_on_yes_pressed)
	_no_button.pressed.connect(_dismiss_question)
	InventoryManager.inventory_changed.connect(_refresh)


func open_screen() -> void:
	if visible:
		return
	get_viewport().gui_release_focus()
	_status_label.text = ""
	_confirm_overlay.hide()
	_refresh()
	super()
	_close_button.grab_focus()


func close_screen() -> void:
	_confirm_overlay.hide()
	_pending_drop_id = ""
	super()


func _has_open_question() -> bool:
	return _confirm_overlay.visible


func _dismiss_question() -> void:
	_pending_drop_id = ""
	_confirm_overlay.hide()
	_close_button.grab_focus()


## I closes the screen, like the Close button.
func _on_screen_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		close_screen()
		get_viewport().set_input_as_handled()


func _show_result(result: Dictionary) -> void:
	_status_label.text = result["message"]
	_status_label.modulate = COLOR_GOOD if result["ok"] else COLOR_BAD


func _on_use_pressed(item_id: String) -> void:
	_show_result(InventoryManager.use_item(item_id))


func _on_equip_pressed(item_id: String) -> void:
	_show_result(InventoryManager.equip(item_id))


func _on_unequip_pressed(item_id: String) -> void:
	_show_result(InventoryManager.unequip(item_id))


func _on_drop_pressed(item_id: String) -> void:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if item == null:
		return
	_pending_drop_id = item_id
	_question_label.text = "Drop 1 x %s?\nIt will be gone for good." % item.display_name
	_confirm_overlay.show()
	_no_button.grab_focus()


func _on_yes_pressed() -> void:
	var item_id: String = _pending_drop_id
	_dismiss_question()
	if not item_id.is_empty():
		_show_result(InventoryManager.drop(item_id))


func _refresh() -> void:
	_capacity_label.text = "Carrying %s of %s" % [
			ItemData.format_grams(InventoryManager.get_weight()),
			ItemData.format_grams(InventoryManager.get_capacity())]
	if InventoryManager.has_bottle():
		_bottle_label.text = "Bottle: %s" % (
				"full" if InventoryManager.is_bottle_full() else "empty")
	else:
		_bottle_label.text = ""
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_rows.add_child(_make_heading("Equipped"))
	for slot: int in InventoryManager.SLOTS:
		_rows.add_child(_make_slot_row(slot))
	_rows.add_child(_make_heading("Carried"))
	var carried: PackedStringArray = InventoryManager.get_carried_ids()
	if carried.is_empty():
		_rows.add_child(_make_hint("Nothing. Visit the shop in the village."))
	for item_id: String in carried:
		_rows.add_child(_make_carried_row(ItemCatalog.get_item(item_id)))


func _make_heading(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 22)
	return label


func _make_hint(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.modulate = COLOR_HINT
	label.add_theme_font_size_override("font_size", 16)
	return label


func _make_slot_row(slot: int) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var title: Label = Label.new()
	title.text = "%s:" % SLOT_TITLES[slot]
	title.custom_minimum_size.x = 70.0
	row.add_child(title)
	var item_id: String = InventoryManager.get_equipped_id(slot)
	var item: ItemData = ItemCatalog.get_item(item_id)
	var name_label: Label = Label.new()
	name_label.custom_minimum_size.x = NAME_WIDTH
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if item == null:
		name_label.text = "empty"
		name_label.modulate = COLOR_HINT
		row.add_child(name_label)
		return row
	name_label.text = item.display_name
	if item.provides_light:
		name_label.text += "  (F: %s)" % (
				"on" if InventoryManager.is_flashlight_on() else "off")
	row.add_child(name_label)
	row.add_child(_make_button("Unequip", _on_unequip_pressed.bind(item.id)))
	row.add_child(_make_button("Drop", _on_drop_pressed.bind(item.id)))
	return row


func _make_carried_row(item: ItemData) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var quantity: int = InventoryManager.get_quantity(item.id)
	var name_label: Label = Label.new()
	name_label.text = item.display_name
	if item.stackable:
		name_label.text += " x%d" % quantity
	if item.refillable:
		name_label.text += " (%s)" % (
				"full" if InventoryManager.is_bottle_full() else "empty")
	name_label.custom_minimum_size.x = NAME_WIDTH
	row.add_child(name_label)
	var weight: Label = Label.new()
	weight.text = ItemData.format_grams(item.weight * quantity)
	weight.custom_minimum_size.x = 90.0
	weight.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(weight)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	if item.is_usable():
		var use: Dictionary = InventoryManager.can_use(item.id)
		var use_button: Button = _make_button("Use", _on_use_pressed.bind(item.id))
		use_button.disabled = not use["ok"]
		row.add_child(use_button)
		if not use["ok"]:
			var hint: Label = _make_hint(use["message"])
			row.add_child(hint)
	if item.is_equippable():
		row.add_child(_make_button("Equip", _on_equip_pressed.bind(item.id)))
	row.add_child(_make_button("Drop", _on_drop_pressed.bind(item.id)))
	return row


func _make_button(text: String, on_pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(90, 34)
	if on_pressed.is_valid():
		button.pressed.connect(on_pressed)
	return button
