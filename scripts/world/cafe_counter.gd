class_name CafeCounter
extends Interactable
## The cafe counter: press E to start a shift of its job. It only asks
## JobManager to start; the manager decides whether that is allowed.

@export var job: JobData


func get_prompt() -> String:
	if job == null:
		return "Cafe counter (no job set)"
	return "Work a shift: %s (up to %s)" % [
			job.display_name, EconomyManager.format_money(job.full_reward)]


func interact(by: Node3D) -> void:
	if job != null:
		JobManager.start_shift(job)
	super(by)
