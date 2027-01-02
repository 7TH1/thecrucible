class_name StatusEffect
extends SkillEffect
## Adds stacks of a status.

@export var status: StatusData
## Stacks as percent of the user's stats, usually Skill.
@export var scaling: Dictionary[Stats.Primary, int] = {}
@export var flat := 0
## The user also gains this many stacks of another status, such as Pent Up.
@export var also_gain: StatusData


func amount_text() -> String:
	return _amount(scaling, flat)
