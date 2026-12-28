class_name SurvivalSettings
extends Resource
## Every survival number in one place (step 8). Rates are per second. Hunger
## and hydration drain at the trail rate; in the village they are multiplied by
## `village_drain_multiplier`. Edit resources/survival/survival_settings.tres to
## tune the feel; no code needs to change.

@export_group("Drain (per second, trail)")
@export var hunger_drain: float = 0.06
@export var hydration_drain: float = 0.12
## In the village hunger and hydration drain this much slower.
@export_range(0.0, 1.0) var village_drain_multiplier: float = 0.5
## Hunger and hydration drain this much faster while sprinting or uphill.
@export var effort_multiplier: float = 1.5

@export_group("Energy (per second)")
@export var sprint_cost: float = 3.0
@export var uphill_cost: float = 0.45
@export var standing_regen: float = 3.0
## Walking on flat or downhill ground.
@export var walking_regen: float = 0.8
## A climb of this grade (rise over run) or more counts as uphill.
@export var uphill_grade: float = 0.10
## After running out, sprinting is allowed again from this energy.
@export var sprint_resume_energy: float = 15.0

@export_group("Health (per second)")
## Lost for each of hunger and hydration that is at 0.
@export var health_loss_per_empty_stat: float = 0.35
@export var health_regen: float = 0.15
## Health only regenerates while hunger and hydration are both above this.
@export var health_regen_min_stat: float = 50.0

@export_group("Other")
## A stat at or below this shows the low warning.
@export var low_threshold: float = 25.0
## Every stat after waking from a collapse.
@export var wake_value: float = 50.0
## Hydration from drinking straight from a tap or water point.
@export var drink_from_source: float = 40.0
## Longest time step one call may use (a long frame never drains a lot).
@export var max_step: float = 0.25
