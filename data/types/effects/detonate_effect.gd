class_name DetonateEffect
extends SkillEffect
## Removes all stacks of a status and deals them as Pure damage.

@export var status: StatusData
## Damage per stack.
@export var multiplier := 2.5


func amount_text() -> String:
	return str(multiplier)
