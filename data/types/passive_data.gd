class_name PassiveData
extends DbEntry
## PC: class. PG: generic. PI: item. PH: character. PE: enemy.

enum Trigger {
	ALWAYS, ## Only changes numbers or rules, so it has no effects to trigger.
	START_OF_BATTLE,
	START_OF_TURN,
	ON_HIT, ## Once per attack that lands, however many hits it has.
	WHEN_HIT,
	END_OF_BATTLE, ## Only after a win.
	SHIELD_TAKES_ALL, ## A shield absorbed a whole hit.
	ON_HEAL,
	TEAM_STRIKES_OPENING, ## Any ally strikes an Opening. Owning it twice in a team changes nothing.
	ON_DEFEAT, ## An attack of the owner's defeated its target.
}
enum Who { OWNER, OTHER, ALL_ALLIES, ALL_FOES }
enum Rule { NONE, COUNTER_AFTER_DODGE }

@export var trigger := Trigger.ALWAYS
## Who gets the effects. OTHER is whoever was hit, healed or struck, or the attacker for WHEN_HIT.
@export var who := Who.OWNER
## Leave empty to work with every skill.
@export var only_skill: SkillData
@export var effects: Array[SkillEffect] = []

@export_group("Always on")
@export var primary_mods: Dictionary[Stats.Primary, int] = {}
@export var special_mods: Dictionary[Stats.Special, int] = {}
@export var max_health := 0
@export var max_stamina := 0
## Adds a share of a primary stat to a special stat.
@export var conversions: Array[StatConversion] = []
@export var rule := Rule.NONE

@export_group("Learning")
## Level in the class needed to pick this passive.
@export_range(1, 10) var class_level := 1
## Generic passives can need levels in classes of one type.
@export_enum("None:-1", "Power:0", "Will:1", "Perception:2", "Speed:3", "Skill:4") var needs_type := -1
@export_range(0, 20) var needs_type_levels := 0


func _tokens() -> Dictionary:
	var tokens := _effect_tokens(effects)
	tokens.merge({"health": "%+d" % max_health, "stamina": "%+d" % max_stamina})
	for i in conversions.size():
		if conversions[i] != null:
			tokens["convert%d" % (i + 1)] = "%d%% of %s" % [conversions[i].percent, Stats.PRIMARY_NAMES[conversions[i].from]]
	return tokens
