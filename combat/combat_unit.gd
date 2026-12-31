class_name CombatUnit
extends RefCounted
## One fighter's numbers and current state. The rules that change it live in Battle.

const MAX_AP := 5
const ROLL_CAP := 75
const STUN_NONE := 0
const STUN_NOW := 1 ## Just broken: loses the rest of this round.
const STUN_TURN := 2 ## Sitting out a full turn.

var index := -1 ## Position in Battle.heroes or Battle.enemies.
var is_hero := false
var type_id := ""
var class_id := ""
var display_name := ""
var level := 1
var stats := {}
var special := {}
var skills: Array[String] = []

var hp := 0
var max_hp := 0
var shield := 0
var stamina := 0.0
var max_stamina := 100
var ap := 0
var stacks := {}
var warnings := 0
var stun := STUN_NONE
var silenced := false
var locked_next := false ## A 2-turn Lock removes one attack next round.
var openings := 0
var got_em := false
var main_event := false
var cast_wait := 0
var used_this_turn := {}
var ready_round := {} ## Skill id -> first round it can be used again.


func reset() -> void:
	hp = max_hp
	shield = 0
	stamina = max_stamina
	stacks = {}
	for key: String in SkillDB.STACK_NAMES:
		stacks[key] = 0


func alive() -> bool:
	return hp > 0


func can_act() -> bool:
	return hp > 0 and stun == STUN_NONE


func stat(key: String) -> int:
	return int(stats[key])


func speed() -> float:
	return stats.speed * (1.0 - minf(0.5, 0.02 * stacks.slow))


## Chance in percent, before the attacker's or defender's opposing stat.
func chance(key: String) -> int:
	var value: int = special[key]
	match key:
		"dodge": value = mini(ROLL_CAP, value + 2 * int(stacks.slippery))
		"counter": value = mini(ROLL_CAP, value + 2 * int(stacks.smug))
		"block": value = mini(ROLL_CAP, value)
	return value


func crit_damage() -> float:
	return minf(2.5, special.crit_damage / 100.0)


func counter_damage() -> float:
	return minf(2.0, special.counter_damage / 100.0)


## Extra damage from Power Up, as a fraction.
func power_bonus() -> float:
	return minf(2.0 if main_event else 1.0, 0.03 * stacks.power_up)


func damage_dealt_mult() -> float:
	return 1.0 - minf(0.5, 0.02 * stacks.weaken)


func damage_taken_mult() -> float:
	return 1.0 - minf(0.5, 0.02 * stacks.fortify)


## Small copy of what the screen shows, so animations can catch up with the rules.
func snapshot() -> Dictionary:
	return {"hp": hp, "shield": shield, "stamina": stamina, "stacks": stacks.duplicate(), "warnings": warnings,
		"stun": stun, "silenced": silenced, "openings": openings, "ap": ap, "got_em": got_em, "main_event": main_event}
