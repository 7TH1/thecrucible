class_name ScaleStatusEffect
extends SkillEffect
## Multiplies the stacks the target already has. 200 doubles them, 50 halves them, 0 removes them.

@export var statuses: Array[StatusData] = []
@export_range(0, 500, 1, "suffix:%") var percent := 50
## Pops up over the target.
@export var message := ""


func amount_text() -> String:
	return "%d%%" % percent
