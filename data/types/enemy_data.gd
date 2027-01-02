class_name EnemyData
extends DbEntry
## EN: normal enemy. EE: elite. EB: boss.

enum Order {
	TOP_TO_BOTTOM, ## The first move that's allowed. With several to choose, it carries on down the list and starts over.
	RANDOM,
}

@export_group("Stats at strength 1.0")
## These grow with the fight's level and difficulty. data/game_rules.tres has the numbers.
@export var health := 50
@export var stats: Dictionary[Stats.Primary, int] = {}
@export var special_mods: Dictionary[Stats.Special, int] = {}
## Doesn't grow.
@export var stamina := 60
@export var passives: Array[PassiveData] = []

@export_group("Attacks")
## How many attacks it declares each round.
@export_range(0, 5) var attack_count := 1
@export var attack_order := Order.TOP_TO_BOTTOM
@export var attacks: Array[EnemyMove] = []
## Used when nothing in the list is allowed, and for counters and double hits. Lock can't stop it.
@export var basic_attack: SkillData

@export_group("Buffs and debuffs")
## How many it casts at a time.
@export_range(0, 5) var cast_count := 0
## 1 casts every round, 3 every third round.
@export_range(1, 9) var cast_every := 1
@export var cast_order := Order.TOP_TO_BOTTOM
@export var casts: Array[EnemyMove] = []

@export_group("Art")
@export var sprite: Texture2D
## Tint and size of the placeholder paper doll.
@export var color := Color.WHITE
@export_range(0.5, 3.0, 0.05) var size := 1.0
