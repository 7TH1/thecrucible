class_name ClassData
extends DbEntry
## CB: base class. CP: prestige class.

## Counts towards requirements such as "3 levels in Power type classes".
@export_enum("None:-1", "Power:0", "Will:1", "Perception:2", "Speed:3", "Skill:4") var type := -1

@export_group("Growth per level")
@export_range(0, 20, 0.1) var health_growth := 4.0
## Percent per level, so 150 adds 1.5 points.
@export var growths: Dictionary[Stats.Primary, int] = {}

@export_group("Skills and passives")
## Added to the starting special stats.
@export var special_mods: Dictionary[Stats.Special, int] = {}
## Given with the first level. Until skill picks are built, this is the class's whole kit.
@export var starter_skills: Array[SkillData] = []
@export var starter_passives: Array[PassiveData] = []
## Picked from on later levels. Each skill and passive says which class level it needs.
@export var skill_pool: Array[SkillData] = []
@export var passive_pool: Array[PassiveData] = []

@export_group("Gear")
## A character can use any gear that at least one of their classes allows.
@export var weapon_types: Array[WeaponData.Type] = []
@export var armor_types: Array[ArmorData.Type] = []

@export_group("Prestige")
@export var requirements: Array[ClassRequirement] = []


func allows(item: EquipmentData) -> bool:
	if item is WeaponData:
		return weapon_types.has((item as WeaponData).type)
	if item is ArmorData:
		return armor_types.has((item as ArmorData).type)
	return true


func passives_text() -> String:
	return "\n".join(starter_passives.map(func(p: PassiveData) -> String: return "%s: %s" % [p.name, p.describe()]))
