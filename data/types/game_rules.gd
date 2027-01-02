class_name GameRules
extends Resource
## Numbers that apply to the whole game. They live in data/game_rules.tres and nowhere else.

@export_group("Heroes")
@export var max_level := 20
@export var max_class_level := 10
@export var max_classes := 3
@export var action_points := 5
@export var hero_stamina := 100
@export var normal_attack: SkillData
## Special stats everyone starts with, heroes and enemies, in percent.
@export var base_special: Dictionary[Stats.Special, int] = {}

@export_group("Limits")
## Dodge, Block and Counter never pass this.
@export_range(0, 100, 1, "suffix:%") var roll_cap := 75
@export var crit_damage_cap := 250
@export var counter_damage_cap := 200
## Up boosts add at most this share of a primary stat. 100 doubles it.
@export_range(0, 300, 1, "suffix:%") var primary_boost_cap := 100
## Up and Down boosts change a special stat by at most this much.
@export_range(0, 300, 1, "suffix:%") var special_boost_cap := 100
## Statuses such as Weaken and Damage Down lower damage dealt by at most this much, all together.
@export_range(0, 100, 1, "suffix:%") var damage_down_cap := 50
## Down boosts can't take a primary stat below this. Armor can.
@export var primary_down_floor := 10

@export_group("Combat")
@export_range(0, 200, 1, "suffix:%") var unguarded_bonus := 50
## Speed needed to double, as percent of the target's Speed.
@export var double_speed := 150
@export var stamina_regen := 10
## Damage and Stamina drain a block takes away.
@export_range(0, 100, 1, "suffix:%") var block_reduction := 50
## Share of a Crush hit that always reaches health.
@export_range(0, 100, 1, "suffix:%") var crush_through := 50

@export_group("Gear")
## The stat each weapon type adds to attacks.
@export var weapon_stats: Dictionary[WeaponData.Type, Stats.Primary] = {}
@export var armor: Dictionary[ArmorData.Type, ArmorRules] = {}

@export_group("Enemy strength")
## Average primary stat of a level 1 hero that enemies are built for, and how much it grows per level.
@export var level_1_average := 11.5
@export var average_per_level := 0.8
## The average at which enemies have exactly the stats in their files.
@export var reference_average := 20.0
## Simulated teams won about half their fights at this strength, so a difficulty of 100% is an even match.
@export var even_match := 1.53
## Percent of that strength.
@export var difficulties: Dictionary[String, int] = {}


## From weakest to strongest. Godot sorts saved dictionaries by name.
func difficulty_names() -> Array:
	var names := difficulties.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return difficulties[a] < difficulties[b])
	return names


func level_scale(level: int) -> float:
	return (level_1_average + average_per_level * (level - 1)) / reference_average
