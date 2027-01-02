class_name HealEffect
extends SkillEffect
## Restores health.

@export var scaling: Dictionary[Stats.Primary, int] = {}
@export var flat := 0


func amount_text() -> String:
	return _amount(scaling, flat)
