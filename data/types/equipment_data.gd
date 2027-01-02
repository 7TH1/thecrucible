class_name EquipmentData
extends ItemData
## Shared by weapons, armor and accessories. Use one of those, not this.
## Their stats and passives describe themselves, so "text" can stay empty.

## Added to primary stats. Negative numbers lower them, even below 10.
@export var primary_mods: Dictionary[Stats.Primary, int] = {}
## Added to special stats, in percent.
@export var special_mods: Dictionary[Stats.Special, int] = {}
@export var passives: Array[PassiveData] = []


func describe() -> String:
	var parts := _own_lines()
	for key in primary_mods:
		parts.append("%+d %s" % [primary_mods[key], Stats.PRIMARY_NAMES[key]])
	for key in special_mods:
		parts.append("%+d%% %s" % [special_mods[key], Stats.SPECIAL_NAMES[key]])
	for p in passives:
		parts.append(p.describe())
	return "\n".join(parts)


func _own_lines() -> PackedStringArray:
	return []
