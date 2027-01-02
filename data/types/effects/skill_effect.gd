class_name SkillEffect
extends Resource
## One thing a skill, passive or item does to its target. Pick one of the effects built on this, not this one.
## What each does is in Battle._apply_effect().

## Only against the other side: rolls Effect Chance against Effect Resist.
@export var can_be_resisted := false
## For attacks: happens even if the target dodges.
@export var even_if_dodged := false


## Fills in {e1}, {e2} and so on in descriptions.
func amount_text() -> String:
	return ""


static func _amount(scaling: Dictionary[Stats.Primary, int], flat: int) -> String:
	if scaling.is_empty():
		return str(flat)
	return Stats.shares_text(scaling) + (" plus %d" % flat if flat > 0 else "")
