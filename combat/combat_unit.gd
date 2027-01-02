class_name CombatUnit
extends RefCounted
## One fighter's numbers and current state. The rules that change it live in Battle.

const STUN_NONE := 0
const STUN_NOW := 1 ## Just broken: loses the rest of this round.
const STUN_TURN := 2 ## Sitting out a full turn.

var index := -1 ## Position in Battle.heroes or Battle.enemies.
var is_hero := false
var data: DbEntry ## CharacterData for heroes, EnemyData for enemies.
var job: ClassData
var display_name := ""
var level := 1
var stats: Dictionary[Stats.Primary, int] = {} ## With gear and passives, before boosts.
var special: Dictionary[Stats.Special, int] = {}
var skills: Array[SkillData] = []
var normal_attack: SkillData ## Also used for counters and double hits.
var passives: Array[PassiveData] = []
var gear: Array[EquipmentData] = []
var dodge_limit := 100

var hp := 0
var max_hp := 0
var shield := 0
var stamina := 0.0
var max_stamina := 100
var ap := 0
var stacks := {} ## Status ID -> stacks. Statuses at 0 aren't in here.
var stun := STUN_NONE
var openings := 0
var cast_wait := 0
var used_this_turn := {}
var ready_round := {} ## SkillData or EnemyMove -> first round it can be used again.
var locked := {} ## EnemyMove -> round it was locked. Gone once the enemy has used the move again.


func reset() -> void:
	hp = max_hp
	shield = 0
	stamina = max_stamina
	stacks.clear()


func alive() -> bool:
	return hp > 0


func can_act() -> bool:
	return hp > 0 and stun == STUN_NONE


func count(status_id: String) -> int:
	return stacks.get(status_id, 0)


func set_stacks(status: StatusData, amount: int) -> void:
	if status.max_stacks > 0:
		amount = mini(amount, status.max_stacks)
	if amount > 0:
		stacks[status.id] = amount
	else:
		stacks.erase(status.id)


## The status with this rule on the fighter, or null.
func status_with(rule: StatusData.Rule) -> StatusData:
	for id: String in stacks:
		var s := Database.status(id)
		if s.rule == rule:
			return s
	return null


func has_passive_rule(rule: PassiveData.Rule) -> bool:
	return passives.any(func(p: PassiveData) -> bool: return p.rule == rule)


## A primary stat with its boosts. Leave out a status to ignore what it adds.
func stat(key: Stats.Primary, without: StatusData = null) -> int:
	return floori(exact_stat(key, without))


func speed() -> float:
	return exact_stat(Stats.Primary.SPEED)


func exact_stat(key: Stats.Primary, without: StatusData = null) -> float:
	var base: int = stats[key]
	var up := 0
	var down := 0
	var share := 0
	for id: String in stacks:
		var s := Database.status(id)
		if s.affects != StatusData.Affects.PRIMARY_STAT or s.primary_stat != key or s == without:
			continue
		if not s.is_flat_boost():
			share += _change(s)
		elif s.per_stack > 0:
			up += s.per_stack * stacks[id]
		else:
			down -= s.per_stack * stacks[id]
	var rules := Database.rules
	var cap := rules.primary_boost_cap
	var overcharge := status_with(StatusData.Rule.OVERCHARGE)
	if overcharge != null and overcharge.linked_status.is_flat_boost() and overcharge.linked_status.primary_stat == key:
		cap *= 2
	var value := base + mini(up, floori(base * cap / 100.0))
	value = maxi(value - down, mini(value, rules.primary_down_floor))
	return value * (100 + share) / 100.0


## What a status adds in total, within its own limit.
func _change(s: StatusData) -> int:
	var most := s.cap()
	var overcharge := status_with(StatusData.Rule.OVERCHARGE)
	if overcharge != null and overcharge.linked_status == s:
		most *= 2
	return clampi(s.per_stack * int(stacks[s.id]), -most, most)


func _total_change(affects: StatusData.Affects, sign_wanted: int) -> int:
	var total := 0
	for id: String in stacks:
		var s := Database.status(id)
		if s.affects == affects and signi(s.per_stack) == sign_wanted:
			total += _change(s)
	return total


## A special stat in percent, before the attacker's or defender's opposing stat.
func chance(key: Stats.Special) -> int:
	var value: int = special[key]
	for p in passives:
		for c in p.conversions:
			if c.to == key:
				value += floori(stat(c.from) * c.percent / 100.0)
	for id: String in stacks:
		var s := Database.status(id)
		if s.affects == StatusData.Affects.SPECIAL_STAT and s.special_stat == key:
			value += _change(s)
	match key:
		Stats.Special.DODGE: value = mini(value, mini(Database.rules.roll_cap, dodge_limit))
		Stats.Special.COUNTER, Stats.Special.BLOCK: value = mini(value, Database.rules.roll_cap)
		Stats.Special.CRIT_DAMAGE: value = clampi(value, 100, Database.rules.crit_damage_cap)
		Stats.Special.COUNTER_DAMAGE: value = mini(value, Database.rules.counter_damage_cap)
	return maxi(0, value)


func crit_damage() -> float:
	return chance(Stats.Special.CRIT_DAMAGE) / 100.0


func counter_damage() -> float:
	return chance(Stats.Special.COUNTER_DAMAGE) / 100.0


## Extra damage from statuses such as Damage Up, as a fraction. It adds to the unguarded and crit bonuses.
func power_bonus() -> float:
	return _total_change(StatusData.Affects.DAMAGE_DEALT, 1) / 100.0


## Statuses such as Weaken and Damage Down, which reduce the total.
func damage_dealt_mult() -> float:
	return (100 - mini(Database.rules.damage_down_cap, -_total_change(StatusData.Affects.DAMAGE_DEALT, -1))) / 100.0


func damage_taken_mult() -> float:
	return maxi(0, 100 + _total_change(StatusData.Affects.DAMAGE_TAKEN, -1) + _total_change(StatusData.Affects.DAMAGE_TAKEN, 1)) / 100.0


## Small copy of what the screen shows, so animations can catch up with the rules.
func snapshot() -> Dictionary:
	return {"hp": hp, "shield": shield, "stamina": stamina, "stacks": stacks.duplicate(), "stun": stun, "openings": openings, "ap": ap}
