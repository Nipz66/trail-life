class_name JobData
extends Resource
## A part-time job. Pure data: rewards, products, order sizes and times live
## here so they can be tuned without touching code. JobRules checks it.

@export var id: String = ""
@export var display_name: String = ""
@export_group("Reward")
## Pay for a perfect shift, in whole rupees.
@export var full_reward: int = 1500
## Pay for the lowest paying score, as a whole percent (50 means 50%).
## A shift with no correct order pays nothing at all.
@export_range(0, 100) var min_reward_percent: int = 50
@export_group("Orders")
@export var products: Array[ProductData] = []
## One entry per customer: how many items that customer orders. The number of
## customers is the size of this list.
@export var order_item_counts: Array[int] = [1, 1, 2, 2, 3]
@export_group("Time")
## Seconds for an order: base_seconds + seconds_per_item * items in the order.
@export var base_seconds: float = 6.0
@export var seconds_per_item: float = 3.0
## How long the "correct / wrong / too late" message stays up.
@export var feedback_seconds: float = 1.5
