class_name JobScreen
extends ModalScreen
## The job screen: the customer's order, the timer, the products, the tray,
## the answer feedback, the "quit?" question and the result. Display only.
## It shows what JobManager reports and forwards clicks and key presses; the
## rules, the tray and the timer all live in JobManager and JobRules.
##
## Keys: 1 to 9 toggle products, Enter serves. They are read in _input and
## marked handled, so a key press acts once even if a button has focus, and
## the buttons take no keyboard focus. Key repeat is ignored. The freeze, mouse
## and Esc rules are shared with the other screens (ModalScreen). It closes
## (closed) on Done or a confirmed quit.

const ICON_BIG: Vector2 = Vector2(72, 72)
const ICON_SMALL: Vector2 = Vector2(48, 48)
const ICON_BUTTON: Vector2 = Vector2(60, 60)
const BUTTON_SIZE: Vector2 = Vector2(120, 140)
const LOW_TIME_SECONDS: float = 3.0
const COLOR_NORMAL: Color = Color.WHITE
const COLOR_LOW_TIME: Color = Color(1.0, 0.45, 0.4)
const COLOR_CORRECT: Color = Color(0.45, 0.95, 0.5)
const COLOR_WRONG: Color = Color(1.0, 0.4, 0.4)
const COLOR_LATE: Color = Color(1.0, 0.7, 0.25)
const COLOR_PICKED_BORDER: Color = Color(1.0, 0.85, 0.3)
const COLOR_PICKED_FILL: Color = Color(0.38, 0.3, 0.08)

var _product_buttons: Dictionary = {}
var _product_ids: PackedStringArray = []

@onready var _shift_view: Control = %ShiftView
@onready var _result_view: Control = %ResultView
@onready var _customer_label: Label = %CustomerLabel
@onready var _quit_button: Button = %QuitButton
@onready var _timer_bar: ProgressBar = %TimerBar
@onready var _timer_label: Label = %TimerLabel
@onready var _order_label: Label = %OrderLabel
@onready var _order_row: HBoxContainer = %OrderRow
@onready var _feedback_label: Label = %FeedbackLabel
@onready var _tray_row: HBoxContainer = %TrayRow
@onready var _product_row: HBoxContainer = %ProductRow
@onready var _serve_button: Button = %ServeButton
@onready var _score_label: Label = %ScoreLabel
@onready var _orders_label: Label = %OrdersLabel
@onready var _reward_label: Label = %RewardLabel
@onready var _balance_label: Label = %BalanceLabel
@onready var _done_button: Button = %DoneButton
@onready var _confirm_overlay: Control = %ConfirmOverlay
@onready var _yes_button: Button = %YesButton
@onready var _no_button: Button = %NoButton


func _ready() -> void:
	super()
	_confirm_overlay.hide()
	_quit_button.pressed.connect(_open_confirm)
	_serve_button.pressed.connect(_on_serve_pressed)
	_done_button.pressed.connect(_on_done_pressed)
	_yes_button.pressed.connect(_on_yes_pressed)
	_no_button.pressed.connect(_close_confirm)
	JobManager.shift_started.connect(_on_shift_started)
	JobManager.order_started.connect(_on_order_started)
	JobManager.tray_changed.connect(_on_tray_changed)
	JobManager.order_resolved.connect(_on_order_resolved)
	JobManager.shift_finished.connect(_on_shift_finished)
	JobManager.shift_cancelled.connect(_on_shift_cancelled)


func _process(_delta: float) -> void:
	if not visible or not _shift_view.visible:
		return
	var left: float = JobManager.get_time_left()
	_timer_bar.value = left
	_timer_label.text = "%d s" % ceili(left)
	_timer_bar.modulate = COLOR_LOW_TIME if left <= LOW_TIME_SECONDS else COLOR_NORMAL


func _has_open_question() -> bool:
	return _confirm_overlay.visible


func _dismiss_question() -> void:
	_close_confirm()


func _on_screen_input(event: InputEvent) -> void:
	if not _shift_view.visible or not event is InputEventKey:
		return
	var key: InputEventKey = event
	if not key.pressed or key.echo:
		return
	var index: int = _product_index(key.physical_keycode)
	if index >= 0:
		if index < _product_ids.size():
			JobManager.toggle_product(_product_ids[index])
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER:
		_on_serve_pressed()
		get_viewport().set_input_as_handled()


## 0 for the 1 key up to 8 for the 9 key (top row or keypad), else -1.
func _product_index(keycode: Key) -> int:
	if keycode >= KEY_1 and keycode <= KEY_9:
		return keycode - KEY_1
	if keycode >= KEY_KP_1 and keycode <= KEY_KP_9:
		return keycode - KEY_KP_1
	return -1


func _on_serve_pressed() -> void:
	JobManager.submit_order()


func _on_product_pressed(product_id: String) -> void:
	JobManager.toggle_product(product_id)


func _open_confirm() -> void:
	if not JobManager.can_quit_shift():
		return
	# The timer stops while the question is open.
	JobManager.set_timer_held(true)
	_confirm_overlay.show()
	_no_button.grab_focus()


func _close_confirm() -> void:
	JobManager.set_timer_held(false)
	_confirm_overlay.hide()


func _on_yes_pressed() -> void:
	_confirm_overlay.hide()
	JobManager.cancel_shift()


func _on_done_pressed() -> void:
	_close_screen()


func _close_screen() -> void:
	_confirm_overlay.hide()
	close_screen()


# ---- Reacting to JobManager ------------------------------------------------

func _on_shift_started(_shift_id: int) -> void:
	get_viewport().gui_release_focus()
	_build_product_buttons(JobManager.get_current_job())
	_shift_view.show()
	_result_view.hide()
	_quit_button.show()
	_confirm_overlay.hide()
	open_screen()


func _on_order_started(index: int, total: int, wanted: PackedStringArray,
		time_limit: float) -> void:
	_customer_label.text = "Customer %d of %d" % [index + 1, total]
	_order_label.text = "The customer wants:"
	_fill_icons(_order_row, wanted, ICON_BIG)
	_fill_icons(_tray_row, PackedStringArray(), ICON_SMALL)
	_feedback_label.text = ""
	_timer_bar.max_value = time_limit
	_timer_bar.value = time_limit
	_set_buttons_enabled(true)
	_quit_button.disabled = false
	for button: Button in _product_buttons.values():
		button.set_pressed_no_signal(false)


func _on_tray_changed(picked: PackedStringArray) -> void:
	_fill_icons(_tray_row, picked, ICON_SMALL)
	for product_id: String in _product_buttons:
		var button: Button = _product_buttons[product_id]
		var is_picked: bool = picked.has(product_id)
		button.set_pressed_no_signal(is_picked)


func _on_order_resolved(outcome: int, _wanted: PackedStringArray) -> void:
	_set_buttons_enabled(false)
	# The last answer ends the shift, so quitting now would lose its pay.
	_quit_button.disabled = not JobManager.can_quit_shift()
	match outcome:
		JobRules.Outcome.CORRECT:
			_feedback_label.text = "Correct!"
			_feedback_label.modulate = COLOR_CORRECT
		JobRules.Outcome.WRONG:
			_feedback_label.text = "Wrong order! They wanted this:"
			_feedback_label.modulate = COLOR_WRONG
		_:
			_feedback_label.text = "Too late! They wanted this:"
			_feedback_label.modulate = COLOR_LATE


func _on_shift_finished(summary: Dictionary) -> void:
	_confirm_overlay.hide()
	_shift_view.hide()
	_result_view.show()
	_quit_button.hide()
	var reward: int = summary["reward"]
	_score_label.text = "Score: %d / 100" % summary["score"]
	_orders_label.text = "Correct orders: %d of %d" % [
			summary["correct_orders"], summary["total_orders"]]
	if reward > 0:
		_reward_label.text = "Reward: %s" % EconomyManager.format_money(reward)
	else:
		_reward_label.text = "No correct orders, so no pay this time."
	_balance_label.text = "New balance: %s" % EconomyManager.format_money(
			summary["new_balance"])
	_done_button.grab_focus()


func _on_shift_cancelled() -> void:
	_close_screen()


# ---- Drawing helpers -------------------------------------------------------

func _set_buttons_enabled(enabled: bool) -> void:
	_serve_button.disabled = not enabled
	for button: Button in _product_buttons.values():
		button.disabled = not enabled


func _build_product_buttons(job: JobData) -> void:
	for child: Node in _product_row.get_children():
		child.queue_free()
	_product_buttons.clear()
	_product_ids = PackedStringArray()
	for index: int in job.products.size():
		var product: ProductData = job.products[index]
		_product_ids.append(product.id)
		var button: Button = _make_product_button(product, index + 1)
		_product_row.add_child(button)
		_product_buttons[product.id] = button


func _make_product_button(product: ProductData, number: int) -> Button:
	var button: Button = Button.new()
	button.toggle_mode = true
	# No keyboard focus: keys are read in _input, so a press never acts twice.
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = BUTTON_SIZE
	button.pressed.connect(_on_product_pressed.bind(product.id))
	# A picked product gets a bright border so it is easy to see.
	var picked_style: StyleBoxFlat = StyleBoxFlat.new()
	picked_style.bg_color = COLOR_PICKED_FILL
	picked_style.set_border_width_all(3)
	picked_style.border_color = COLOR_PICKED_BORDER
	picked_style.set_corner_radius_all(4)
	button.add_theme_stylebox_override("pressed", picked_style)
	button.add_theme_stylebox_override("hover_pressed", picked_style)

	var box: VBoxContainer = VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	button.add_child(box)

	var number_label: Label = Label.new()
	number_label.text = str(number)
	number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number_label.add_theme_font_size_override("font_size", 22)
	box.add_child(number_label)

	var icon: ProductIcon = ProductIcon.new()
	icon.setup(product, ICON_BUTTON)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(icon)

	var name_label: Label = Label.new()
	name_label.text = product.display_name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 15)
	box.add_child(name_label)
	return button


func _fill_icons(row: HBoxContainer, ids: PackedStringArray, icon_size: Vector2) -> void:
	for child: Node in row.get_children():
		row.remove_child(child)
		child.queue_free()
	for id: String in ids:
		var product: ProductData = JobManager.get_product(id)
		if product == null:
			continue
		var icon: ProductIcon = ProductIcon.new()
		icon.setup(product, icon_size)
		row.add_child(icon)
