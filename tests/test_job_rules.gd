extends "res://tests/base_test_case.gd"
## JobRules and the cafe job data: order checking, orders, times, score and
## reward. Pure functions, no nodes.

const JOB_PATH: String = "res://resources/jobs/cafe_assistant.tres"
const PRODUCT_DIR: String = "res://resources/jobs/products/"


func _job() -> JobData:
	# A copy, so a test can change it without touching the shared Resource.
	return (load(JOB_PATH) as JobData).duplicate()


func test_cafe_job_resource_is_valid() -> void:
	var job: JobData = load(JOB_PATH)
	assert_true(job != null, "cafe_assistant.tres did not load")
	if job == null:
		return
	assert_eq(JobRules.validate_job(job), PackedStringArray())
	assert_eq(job.id, "cafe_assistant")
	assert_eq(job.full_reward, 1500)
	assert_eq(job.min_reward_percent, 50)
	assert_eq(job.order_item_counts.size(), 5)
	assert_eq(job.order_item_counts, [1, 1, 2, 2, 3] as Array[int])


func test_cafe_job_has_the_six_products_with_distinct_looks() -> void:
	var job: JobData = load(JOB_PATH)
	var ids: Array[String] = []
	var looks: Dictionary = {}
	for product: ProductData in job.products:
		ids.append(product.id)
		looks["%d/%s" % [product.shape, product.color.to_html()]] = true
		assert_false(product.display_name.is_empty())
	assert_eq(ids, ["plain_tea", "milk_tea", "egg_roti", "fish_bun", "kiribath", "king_coconut"] as Array[String])
	assert_eq(looks.size(), 6, "every product needs its own shape and colour")


func test_every_product_file_loads() -> void:
	for file_name: String in DirAccess.get_files_at(PRODUCT_DIR):
		if file_name.ends_with(".tres"):
			assert_true(load(PRODUCT_DIR + file_name) is ProductData, file_name)


func test_time_limits_come_from_the_resource() -> void:
	var job: JobData = load(JOB_PATH)
	var limits: Array[float] = []
	for count: int in job.order_item_counts:
		limits.append(JobRules.time_limit(job, count))
	assert_eq(limits, [9.0, 9.0, 12.0, 12.0, 15.0] as Array[float])
	var slower: JobData = _job()
	slower.base_seconds = 10.0
	assert_eq(JobRules.time_limit(slower, 1), 13.0)


func test_order_check_ignores_order_but_not_content() -> void:
	var wanted: PackedStringArray = ["a", "b"]
	assert_true(JobRules.is_order_correct(wanted, PackedStringArray(["a", "b"])))
	assert_true(JobRules.is_order_correct(wanted, PackedStringArray(["b", "a"])))
	assert_false(JobRules.is_order_correct(wanted, PackedStringArray(["a"])), "missing item")
	assert_false(JobRules.is_order_correct(wanted, PackedStringArray(["a", "b", "c"])), "extra item")
	assert_false(JobRules.is_order_correct(wanted, PackedStringArray(["a", "c"])), "wrong item")
	assert_false(JobRules.is_order_correct(wanted, PackedStringArray(["a", "a"])), "repeated item")
	assert_false(JobRules.is_order_correct(wanted, PackedStringArray()), "empty tray")
	assert_false(JobRules.is_order_correct(PackedStringArray(), PackedStringArray()), "empty order")


func test_orders_grow_from_one_item_to_three() -> void:
	var job: JobData = load(JOB_PATH)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var known: Dictionary = {}
	for product: ProductData in job.products:
		known[product.id] = true
	for seed_value: int in range(1, 30):
		rng.seed = seed_value
		var orders: Array[PackedStringArray] = JobRules.make_orders(job, rng)
		var sizes: Array[int] = []
		for order: PackedStringArray in orders:
			sizes.append(order.size())
			var seen: Dictionary = {}
			for id: String in order:
				assert_true(known.has(id), "unknown product %s" % id)
				assert_false(seen.has(id), "repeated item inside one order")
				seen[id] = true
		assert_eq(sizes, [1, 1, 2, 2, 3] as Array[int])


func test_same_seed_gives_the_same_orders() -> void:
	var job: JobData = load(JOB_PATH)
	var first: RandomNumberGenerator = RandomNumberGenerator.new()
	var second: RandomNumberGenerator = RandomNumberGenerator.new()
	first.seed = 42
	second.seed = 42
	assert_eq(JobRules.make_orders(job, first), JobRules.make_orders(job, second))


func test_score_is_the_share_of_correct_items() -> void:
	assert_eq(JobRules.calculate_score(9, 9), 100)
	assert_eq(JobRules.calculate_score(0, 9), 0)
	assert_eq(JobRules.calculate_score(6, 9), 66)
	assert_eq(JobRules.calculate_score(1, 9), 11)
	assert_eq(JobRules.calculate_score(5, 0), 0, "no items")
	assert_eq(JobRules.calculate_score(99, 9), 100, "never above 100")


func test_perfect_shift_pays_exactly_the_full_reward() -> void:
	assert_eq(JobRules.calculate_reward(load(JOB_PATH), 100, 5), 1500)


func test_no_correct_order_pays_nothing() -> void:
	var job: JobData = load(JOB_PATH)
	assert_eq(JobRules.calculate_reward(job, 0, 0), 0)
	assert_eq(JobRules.calculate_reward(job, 100, 0), 0, "even with a high score")


func test_reward_examples_round_down() -> void:
	var job: JobData = load(JOB_PATH)
	assert_eq(JobRules.calculate_reward(job, 66, 3), 1245)
	assert_eq(JobRules.calculate_reward(job, 11, 1), 832)
	assert_eq(JobRules.calculate_reward(job, 0, 1), 750, "lowest paying reward is 50%")


func test_reward_stays_between_half_and_full_and_never_drops() -> void:
	var job: JobData = load(JOB_PATH)
	var previous: int = 0
	for score: int in range(0, 101):
		var reward: int = JobRules.calculate_reward(job, score, 1)
		assert_eq(typeof(reward), TYPE_INT)
		assert_true(reward >= 750 and reward <= 1500, "score %d paid %d" % [score, reward])
		assert_true(reward >= previous, "reward dropped at score %d" % score)
		previous = reward


func test_reward_uses_the_percent_from_the_resource() -> void:
	var job: JobData = _job()
	job.min_reward_percent = 20
	assert_eq(JobRules.calculate_reward(job, 0, 1), 300)
	assert_eq(JobRules.calculate_reward(job, 100, 1), 1500)
	job.full_reward = 2001
	job.min_reward_percent = 50
	assert_eq(JobRules.calculate_reward(job, 0, 1), 1000, "whole rupees, rounded down")


func test_validate_job_finds_bad_data() -> void:
	var job: JobData = _job()
	job.full_reward = 0
	assert_false(JobRules.validate_job(job).is_empty(), "zero reward")
	job = _job()
	job.min_reward_percent = 101
	assert_false(JobRules.validate_job(job).is_empty(), "percent over 100")
	job = _job()
	job.products = [] as Array[ProductData]
	assert_false(JobRules.validate_job(job).is_empty(), "no products")
	job = _job()
	job.order_item_counts = [1, 7] as Array[int]
	assert_false(JobRules.validate_job(job).is_empty(), "order bigger than the menu")
	job = _job()
	job.order_item_counts = [1, 0] as Array[int]
	assert_false(JobRules.validate_job(job).is_empty(), "empty order")
	job = _job()
	job.order_item_counts = [] as Array[int]
	assert_false(JobRules.validate_job(job).is_empty(), "no orders")
	job = _job()
	job.base_seconds = 0.0
	assert_false(JobRules.validate_job(job).is_empty(), "no time")
	job = _job()
	var copy: Array[ProductData] = job.products.duplicate()
	copy.append(copy[0])
	job.products = copy
	assert_false(JobRules.validate_job(job).is_empty(), "duplicate product id")
	assert_false(JobRules.validate_job(JobData.new()).is_empty(), "default job has no id")
	assert_false(JobRules.validate_job(null).is_empty(), "null job")
