class_name ConsumableData
extends ItemData
## IC: an item that is used up.

@export var target := SkillData.Target.ALLY
## Times it can be used before it's gone.
@export_range(1, 99) var uses := 1
## Turns it rests after each use.
@export_range(0, 9) var cooldown := 0
@export var effects: Array[SkillEffect] = []


func _tokens() -> Dictionary:
	return _effect_tokens(effects)
