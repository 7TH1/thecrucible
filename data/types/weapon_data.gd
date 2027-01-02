class_name WeaponData
extends EquipmentData
## IW: a weapon.

## data/game_rules.tres says which stat each type uses.
enum Type { SWORD, GUN, GRIMOIRE, HAMMER, DAGGER }

@export var type := Type.SWORD
## Percent of the type's stat added to the damage of every attack. Poison and Bleed don't get it.
@export_range(0, 200, 1, "suffix:%") var damage_bonus := 0


func stat() -> Stats.Primary:
	return Database.rules.weapon_stats[type]


func _own_lines() -> PackedStringArray:
	return ["Attacks add %d%% of %s" % [damage_bonus, Stats.PRIMARY_NAMES[stat()]]]
