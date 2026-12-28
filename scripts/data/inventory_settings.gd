class_name InventorySettings
extends Resource
## Carrying limits, kept out of the code so they can be tuned.

## Capacity in grams with nothing equipped that adds more.
@export var base_capacity: int = 3000
## Most units of one stackable item the player can buy or carry.
@export var max_stack: int = 20
