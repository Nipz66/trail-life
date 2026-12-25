extends Interactable
## Greybox test object for step 4: counts how often it was used and shows the
## count in its prompt. Remove it in step 11 ("test objects").

var _uses: int = 0


func get_prompt() -> String:
	if _uses == 0:
		return prompt_text
	return "%s (used %d)" % [prompt_text, _uses]


func interact(by: Node3D) -> void:
	_uses += 1
	super(by)
