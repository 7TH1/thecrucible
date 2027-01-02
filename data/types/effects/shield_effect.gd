class_name ShieldEffect
extends SkillEffect
## Gives a shield.

@export var scaling: Dictionary[Stats.Primary, int] = {}
@export var flat := 0
## For passives that trigger on a heal: share of the healing that was too much.
@export_range(0, 100, 1, "suffix:%") var of_excess_healing := 0
## The user also gains this many stacks of a status, such as Pent Up.
@export var also_gain: StatusData


func amount_text() -> String:
	return "%d%%" % of_excess_healing if of_excess_healing > 0 else _amount(scaling, flat)
