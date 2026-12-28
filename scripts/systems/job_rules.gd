class_name JobRules
extends RefCounted
## Pure rules for jobs: order checking, order generation, time limits, score
## and reward. No nodes, no UI, no state, so tests can call it directly.
## Money is whole rupees only: the reward uses integer maths.

enum Outcome { CORRECT, WRONG, TOO_LATE }

## Largest reward a job may define. Saves with more are rejected.
const MAX_REWARD: int = 1000000
const MAX_SCORE: int = 100


## True when the tray holds exactly the wanted products. Order does not
## matter; a missing, extra or repeated item makes it wrong; empty is wrong.
static func is_order_correct(wanted: PackedStringArray, picked: PackedStringArray) -> bool:
	if wanted.is_empty() or wanted.size() != picked.size():
		return false
	for id: String in wanted:
		if not picked.has(id):
			return false
	for id: String in picked:
		if picked.count(id) != 1:
			return false
	return true


## Seconds allowed for an order with this many items.
static func time_limit(job: JobData, item_count: int) -> float:
	return job.base_seconds + job.seconds_per_item * float(item_count)


## One entry per customer. Items inside an order are all different and come
## from the job's products. Uses the given RNG so tests can seed it.
static func make_orders(job: JobData, rng: RandomNumberGenerator) -> Array[PackedStringArray]:
	var orders: Array[PackedStringArray] = []
	for count: int in job.order_item_counts:
		var pool: PackedStringArray = []
		for product: ProductData in job.products:
			pool.append(product.id)
		# Fisher-Yates shuffle with the given RNG (Array.shuffle uses the global one).
		for index: int in range(pool.size() - 1, 0, -1):
			var other: int = rng.randi_range(0, index)
			var swap: String = pool[index]
			pool[index] = pool[other]
			pool[other] = swap
		orders.append(pool.slice(0, count))
	return orders


## Score from 0 to 100: the share of ordered items that were served in
## correct orders. A bigger order is worth more. Rounded down.
@warning_ignore("integer_division")
static func calculate_score(correct_items: int, total_items: int) -> int:
	if total_items <= 0 or correct_items <= 0:
		return 0
	return clampi(correct_items * MAX_SCORE / total_items, 0, MAX_SCORE)


## Reward in whole rupees. No correct order pays nothing. Otherwise it goes
## from min_reward_percent of the full reward (score 0) to all of it (score
## 100), rounded down.
@warning_ignore("integer_division")
static func calculate_reward(job: JobData, score: int, correct_orders: int) -> int:
	if correct_orders <= 0:
		return 0
	var percent: int = clampi(job.min_reward_percent, 0, 100)
	var points: int = clampi(score, 0, MAX_SCORE)
	# percent * 100 + (100 - percent) * points runs from percent*100 to 10000.
	var scaled: int = percent * 100 + (100 - percent) * points
	return job.full_reward * scaled / 10000


## Problems with a job's data. Empty means the job is usable.
static func validate_job(job: JobData) -> PackedStringArray:
	var errors: PackedStringArray = []
	if job == null:
		errors.append("job is missing")
		return errors
	if job.id.is_empty():
		errors.append("id is empty")
	if job.full_reward <= 0 or job.full_reward > MAX_REWARD:
		errors.append("full_reward must be between 1 and %d" % MAX_REWARD)
	if job.min_reward_percent < 0 or job.min_reward_percent > 100:
		errors.append("min_reward_percent must be between 0 and 100")
	if job.base_seconds <= 0.0 or job.seconds_per_item < 0.0 or job.feedback_seconds < 0.0:
		errors.append("times must be positive (feedback and per-item may be 0)")
	if job.products.is_empty():
		errors.append("no products")
	var seen: Dictionary = {}
	for product: ProductData in job.products:
		if product == null or product.id.is_empty():
			errors.append("a product is missing or has no id")
		elif seen.has(product.id):
			errors.append("duplicate product id '%s'" % product.id)
		else:
			seen[product.id] = true
	if job.order_item_counts.is_empty():
		errors.append("no orders")
	for count: int in job.order_item_counts:
		if count < 1:
			errors.append("an order needs at least 1 item")
		elif count > seen.size():
			errors.append("an order has more items than there are products")
	return errors
