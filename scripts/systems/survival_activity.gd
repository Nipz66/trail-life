class_name SurvivalActivity
extends RefCounted
## What the player did during one physics step. The player fills it in and hands
## it to SurvivalManager.advance(); the manager never looks at the scene.

## Moving on purpose (not just sliding or standing).
var moving: bool = false
## Sprint key held, allowed and moving on the ground.
var sprinting: bool = false
## Rise over run of the ground being walked (0.1 = 10% uphill).
var grade: float = 0.0
## 1.0 normally; below 1.0 with shoes that save energy uphill.
var uphill_multiplier: float = 1.0
## GameMap.SurvivalZone of the map the player is in.
var zone: int = GameMap.SurvivalZone.TOWN
