extends Node
## Runs part-time job shifts: the orders, the timer, the score and the pay.
## Autoload named "JobManager" (no class_name, it would clash with the Autoload
## name), listed after EconomyManager. Rules live in JobRules; this node holds
## the state of one shift and the list of completed shifts.
##
## A shift is: ORDER (a customer waits, the timer runs) -> FEEDBACK (the answer
## is shown) -> next ORDER ... -> done. Every shift gets a new id. The shift
## ends (state IDLE, id cleared) BEFORE the reward is paid, so a shift can
## never pay twice. Cancelling pays nothing. A running shift is never saved.
##
## The timer is advanced by tick(). The node is pausable, so the game's pause
## stops it. The tray (picked products) lives here too, so the UI only
## forwards key presses and clicks.

signal shift_started(shift_id: int)
signal order_started(index: int, total: int, wanted: PackedStringArray, time_limit: float)
signal tray_changed(picked: PackedStringArray)
signal order_resolved(outcome: int, wanted: PackedStringArray)
signal shift_finished(summary: Dictionary)
signal shift_cancelled
signal job_completed(job_id: String, reward: int)

enum State { IDLE, ORDER, FEEDBACK }

## A long frame (a stutter, a drag of the window) must not make an order late.
const MAX_FRAME_DELTA: float = 0.25
const MAX_COMPLETED: int = 50
const MAX_JOB_ID_LENGTH: int = 64
const REASON_FORMAT: String = "%s shift #%d"
## Largest whole number a float can hold exactly; JSON numbers arrive as floats.
const MAX_SAFE_INT: float = 9007199254740991.0

## Tests give it their own EconomyManager. Null means the Autoload.
var economy: Node = null
## Tests seed it to get the same orders every time.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _state: State = State.IDLE
var _job: JobData = null
var _shift_id: int = 0
var _orders: Array[PackedStringArray] = []
var _outcomes: Array[int] = []
var _order_index: int = 0
var _time_left: float = 0.0
var _time_limit: float = 0.0
var _feedback_left: float = 0.0
var _tray: PackedStringArray = []
var _timer_held: bool = false

var _next_shift_id: int = 1
var _completed: Array[Dictionary] = []


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _ready() -> void:
	set_process(false)
	SaveManager.register(&"jobs", self)


func _process(delta: float) -> void:
	tick(minf(delta, MAX_FRAME_DELTA))


# ---- Playing a shift -------------------------------------------------------

## Starts a shift. Returns its new id, or 0 when refused (a shift is already
## running, or the job's data is not valid).
func start_shift(job: JobData) -> int:
	if _state != State.IDLE:
		return 0
	var errors: PackedStringArray = JobRules.validate_job(job)
	if not errors.is_empty():
		push_error("JobManager: job data is not valid: %s" % ", ".join(errors))
		return 0
	_job = job
	_shift_id = _next_shift_id
	_next_shift_id += 1
	_orders = JobRules.make_orders(job, rng)
	_outcomes.clear()
	_timer_held = false
	set_process(true)
	shift_started.emit(_shift_id)
	_begin_order(0)
	return _shift_id


## Adds the product to the tray, or takes it out if it is already there.
## Refused (false) outside an order or for a product the job does not have.
func toggle_product(product_id: String) -> bool:
	if _state != State.ORDER or get_product(product_id) == null:
		return false
	var position: int = _tray.find(product_id)
	if position >= 0:
		_tray.remove_at(position)
	else:
		_tray.append(product_id)
	tray_changed.emit(_tray.duplicate())
	return true


## Serves the tray to the waiting customer. Refused (false) when no order is
## waiting or the tray is empty, so a stray key press never costs an order.
func submit_order() -> bool:
	if _state != State.ORDER or _tray.is_empty():
		return false
	var wanted: PackedStringArray = _orders[_order_index]
	if JobRules.is_order_correct(wanted, _tray):
		_resolve(JobRules.Outcome.CORRECT)
	else:
		_resolve(JobRules.Outcome.WRONG)
	return true


## Advances the timers. Called every frame by _process (with the delta capped),
## and directly by tests. Does nothing while no shift runs or the timer is held.
func tick(delta: float) -> void:
	if _state == State.IDLE or _timer_held or delta <= 0.0:
		return
	if _state == State.ORDER:
		_time_left = maxf(_time_left - delta, 0.0)
		if _time_left <= 0.0:
			_resolve(JobRules.Outcome.TOO_LATE)
	else:
		_feedback_left -= delta
		if _feedback_left <= 0.0:
			_advance()


## Stops or restarts the timers, for example while a "quit?" question is open.
## Cleared by itself when the shift ends.
func set_timer_held(held: bool) -> void:
	_timer_held = held and _state != State.IDLE


func is_timer_held() -> bool:
	return _timer_held


## Ends the shift without pay. Returns false if no shift was running.
func cancel_shift() -> bool:
	if _state == State.IDLE:
		return false
	_end_shift()
	shift_cancelled.emit()
	return true


# ---- Reading the state (for the UI) ----------------------------------------

func is_shift_active() -> bool:
	return _state != State.IDLE


## False when no shift runs, or while the last order's answer is shown: the
## shift is already finished then, so quitting would throw away its pay.
func can_quit_shift() -> bool:
	if _state == State.IDLE:
		return false
	return not (_state == State.FEEDBACK and _order_index + 1 >= _orders.size())


func get_state() -> State:
	return _state


func get_time_left() -> float:
	return _time_left


func get_time_limit() -> float:
	return _time_limit


func get_tray() -> PackedStringArray:
	return _tray.duplicate()


func get_current_job() -> JobData:
	return _job


## The products of the order that is waiting (or was just answered).
func get_current_order() -> PackedStringArray:
	if _state == State.IDLE or _order_index >= _orders.size():
		return PackedStringArray()
	return _orders[_order_index]


## The product with this id in the running job, or null.
func get_product(product_id: String) -> ProductData:
	if _job == null:
		return null
	for product: ProductData in _job.products:
		if product.id == product_id:
			return product
	return null


func get_completed_shifts() -> Array[Dictionary]:
	return _completed.duplicate(true)


# ---- Saving ----------------------------------------------------------------

## The counter and the completed shifts. A running shift is not saved.
func to_dict() -> Dictionary:
	return {
		"next_shift_id": _next_shift_id,
		"completed": _completed.duplicate(true),
	}


## Checks save data without changing anything. Same rules as from_dict().
func validate_dict(data: Dictionary) -> bool:
	return _parse_dict(data) != null


## On any problem returns false and changes nothing. A shift in progress is
## cancelled first when the data is good (loading replaces the whole game).
func from_dict(data: Dictionary) -> bool:
	var parsed_data: Variant = _parse_dict(data)
	if parsed_data == null:
		return false
	var parsed: Dictionary = parsed_data
	cancel_shift()
	_next_shift_id = parsed["next_shift_id"]
	var completed: Array[Dictionary] = []
	completed.assign(parsed["completed"])
	_completed = completed
	return true


## New Game: no history, ids start again, any running shift is cancelled.
func reset() -> void:
	cancel_shift()
	_next_shift_id = 1
	_completed.clear()


# ---- Inside ----------------------------------------------------------------

func _begin_order(index: int) -> void:
	_order_index = index
	_tray.clear()
	var wanted: PackedStringArray = _orders[index]
	_time_limit = JobRules.time_limit(_job, wanted.size())
	_time_left = _time_limit
	_state = State.ORDER
	order_started.emit(index, _orders.size(), wanted, _time_limit)


func _resolve(outcome: JobRules.Outcome) -> void:
	_outcomes.append(outcome)
	_state = State.FEEDBACK
	_feedback_left = _job.feedback_seconds
	order_resolved.emit(outcome, _orders[_order_index])
	# With no feedback time the answer moves on at once.
	if _feedback_left <= 0.0:
		_advance()


func _advance() -> void:
	if _order_index + 1 < _orders.size():
		_begin_order(_order_index + 1)
	else:
		_finish()


## Scores the shift, ends it, then pays. Ending first means nothing that
## reacts to the payment can serve or pay this shift again.
func _finish() -> void:
	var total_items: int = 0
	var correct_items: int = 0
	var correct_orders: int = 0
	for index: int in _orders.size():
		var item_count: int = _orders[index].size()
		total_items += item_count
		if _outcomes[index] == JobRules.Outcome.CORRECT:
			correct_items += item_count
			correct_orders += 1
	var score: int = JobRules.calculate_score(correct_items, total_items)
	var reward: int = JobRules.calculate_reward(_job, score, correct_orders)
	var shift_id: int = _shift_id
	var job: JobData = _job
	var order_count: int = _orders.size()
	_end_shift()

	var bank: Node = _get_economy()
	if reward > 0 and not bank.call("earn", reward, REASON_FORMAT % [job.display_name, shift_id]):
		push_error("JobManager: the economy refused the reward of %d." % reward)
		reward = 0
	_completed.append({
		"id": shift_id, "job_id": job.id, "score": score, "reward": reward,
	})
	while _completed.size() > MAX_COMPLETED:
		_completed.pop_front()
	var summary: Dictionary = {
		"shift_id": shift_id,
		"job_id": job.id,
		"score": score,
		"reward": reward,
		"correct_orders": correct_orders,
		"total_orders": order_count,
		"new_balance": bank.get("balance"),
	}
	shift_finished.emit(summary)
	job_completed.emit(job.id, reward)


func _end_shift() -> void:
	_state = State.IDLE
	_shift_id = 0
	_job = null
	_orders = []
	_outcomes.clear()
	_tray.clear()
	_time_left = 0.0
	_time_limit = 0.0
	_feedback_left = 0.0
	_timer_held = false
	set_process(false)


func _get_economy() -> Node:
	return economy if economy != null else EconomyManager


## Returns clean values ({next_shift_id, completed}) or null if invalid.
func _parse_dict(data: Dictionary) -> Variant:
	var next_id: Variant = _to_int(data.get("next_shift_id"))
	var raw_completed: Variant = data.get("completed")
	if next_id == null or next_id < 1 or not raw_completed is Array:
		return null
	var source: Array = raw_completed
	if source.size() > MAX_COMPLETED:
		return null
	var parsed: Array[Dictionary] = []
	var seen: Dictionary = {}
	for item: Variant in source:
		var entry: Variant = _parse_entry(item)
		if entry == null:
			return null
		var entry_id: int = entry["id"]
		# An id at or above the counter would be handed out again.
		if seen.has(entry_id) or entry_id >= next_id:
			return null
		seen[entry_id] = true
		parsed.append(entry)
	return {"next_shift_id": next_id, "completed": parsed}


func _parse_entry(item: Variant) -> Variant:
	if not item is Dictionary:
		return null
	var raw: Dictionary = item
	var entry_id: Variant = _to_int(raw.get("id"))
	var score: Variant = _to_int(raw.get("score"))
	var reward: Variant = _to_int(raw.get("reward"))
	var job_id: Variant = raw.get("job_id")
	if entry_id == null or score == null or reward == null or not job_id is String:
		return null
	var job_text: String = job_id
	if entry_id < 1 or score < 0 or score > JobRules.MAX_SCORE:
		return null
	if reward < 0 or reward > JobRules.MAX_REWARD:
		return null
	if job_text.is_empty() or job_text.length() > MAX_JOB_ID_LENGTH:
		return null
	return {"id": entry_id, "job_id": job_text, "score": score, "reward": reward}


## Returns an int for ints and whole floats, otherwise null.
func _to_int(value: Variant) -> Variant:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_FLOAT:
		var number: float = value
		if is_finite(number) and number == floorf(number) \
				and absf(number) <= MAX_SAFE_INT:
			return int(number)
	return null
