class_name ArmorData
extends EquipmentData
## IA: armor. What each type does is in data/game_rules.tres.

enum Type { LIGHT, MEDIUM, HEAVY }

@export var type := Type.LIGHT


func rules() -> ArmorRules:
	return Database.rules.armor[type]


func _own_lines() -> PackedStringArray:
	var lines: PackedStringArray = ["%+d Stamina" % rules().max_stamina]
	if rules().speed != 0:
		lines.append("%+d Speed" % rules().speed)
	if rules().dodge_limit < Database.rules.roll_cap:
		lines.append("Dodge can't pass %d%%" % rules().dodge_limit)
	return lines
