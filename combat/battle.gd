class_name Battle
extends RefCounted
## The combat rules, with no visuals. Numbers come from the database (see data/README.md). The screen calls these methods and plays back the events they return.
##
## A round: begin_round() runs the enemy turn (regen, casts, declared attacks) and starts the player's turn
## (regen). The player then calls use_instant() and queue_attack(). end_turn() locks the queue in, and
## resolve_step() runs one fight at a time, then the end of combat, where poison triggers and debuffs halve.
##
## Bleed triggers after each action its owner takes in combat: an attack, reply, counter or double hit.
## An attack on several targets is one action.

const ONGOING := 0
const WON := 1
const LOST := 2

var heroes: Array[CombatUnit] = []
var enemies: Array[CombatUnit] = []
var intents: Array[Intent] = []
var queue: Array[Dictionary] = []
var round_number := 0
var resolving := false
var combat_ended := false
var battle_ended := false
var rules := Database.rules
var rng := RandomNumberGenerator.new()

var _events: Array[Dictionary] = []
var _next_id := 1


func setup(hero_units: Array[CombatUnit], enemy_units: Array[CombatUnit], seed_value := -1) -> void:
	heroes = hero_units
	enemies = enemy_units
	for i in heroes.size():
		heroes[i].index = i
	for i in enemies.size():
		enemies[i].index = i
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	for e in enemies:
		e.cast_wait = 0 if (e.data as EnemyData).cast_every == 1 else rng.randi_range(0, 1)


func outcome() -> int:
	if living(enemies).is_empty():
		return WON
	if living(heroes).is_empty():
		return LOST
	return ONGOING


func living(units: Array[CombatUnit]) -> Array[CombatUnit]:
	var result: Array[CombatUnit] = []
	for u in units:
		if u.alive():
			result.append(u)
	return result


func live_intents(enemy: CombatUnit = null) -> Array[Intent]:
	var result: Array[Intent] = []
	for n in intents:
		if n.live and (enemy == null or n.enemy == enemy):
			result.append(n)
	return result


func intent_by_id(id: int) -> Intent:
	for n in intents:
		if n.id == id:
			return n
	return null


func queue_item(id: int) -> Dictionary:
	for item in queue:
		if item.id == id:
			return item
	return {}


# --- Round start -------------------------------------------------------------

func begin_round() -> Array[Dictionary]:
	_events = []
	round_number += 1
	resolving = false
	queue.clear()
	intents.clear()
	_event("round", {"round": round_number})
	if round_number == 1:
		for u: CombatUnit in heroes + enemies: # The party first, each side from left to right
			_battle_start(u)
		if outcome() != ONGOING:
			return _take_events()
	_event("phase", {"text": "Enemy turn"})
	for e in enemies:
		_turn_start(e)
	for e in enemies:
		if e.can_act():
			_enemy_casts(e)
	for e in enemies:
		if e.can_act():
			_declare(e)
	for h in heroes:
		_turn_start(h)
		h.ap = rules.action_points if h.can_act() else 0
		h.used_this_turn.clear()
	_event("phase", {"text": "Your turn"})
	return _take_events()


func _battle_start(u: CombatUnit) -> void:
	_trigger(PassiveData.Trigger.START_OF_BATTLE, u)


## Regen, and buffs and shields fading. Skipped in round 1, so start of battle effects keep their full value.
func _turn_start(u: CombatUnit) -> void:
	if not u.alive():
		return
	if round_number > 1:
		_regen_and_fade(u)
	_trigger(PassiveData.Trigger.START_OF_TURN, u)


func _regen_and_fade(u: CombatUnit) -> void:
	_fade(u, StatusData.Fades.START_OF_OWNERS_TURN)
	u.shield = floori(u.shield / 2.0)
	u.openings = 0
	u.cast_wait = maxi(0, u.cast_wait - 1)
	match u.stun:
		CombatUnit.STUN_NOW:
			u.stun = CombatUnit.STUN_TURN
			_event("note", {"dst": u, "text": "Stunned this turn"})
		CombatUnit.STUN_TURN:
			u.stun = CombatUnit.STUN_NONE
			u.stamina = u.max_stamina
			_event("note", {"dst": u, "text": "Recovered"})
		_:
			u.stamina = minf(u.max_stamina, u.stamina + rules.stamina_regen)


func _fade(u: CombatUnit, when: StatusData.Fades) -> void:
	for id: String in u.stacks.keys():
		var s := Database.status(id)
		if s.fades != when or not u.stacks.has(id):
			continue
		u.set_stacks(s, s.after_fading(u.stacks[id]))
		if s.rule == StatusData.Rule.OVERCHARGE and u.count(id) == 0:
			u.set_stacks(s.linked_status, 0)


func _enemy_casts(e: CombatUnit) -> void:
	if e.cast_wait > 0:
		return
	var data := e.data as EnemyData
	var muted := e.status_with(StatusData.Rule.CANT_CAST)
	if muted != null:
		e.set_stacks(muted, 0)
	if data.casts.is_empty():
		return
	e.cast_wait = data.cast_every
	if muted != null:
		_event("note", {"dst": e, "text": "%s! Can't cast" % muted.name})
		return
	var options: Array[EnemyMove] = []
	for move in data.casts:
		if _move_allowed(e, move, {}):
			options.append(move)
	for i in mini(data.cast_count, options.size()):
		var move := _roll_move(options) if data.cast_order == EnemyData.Order.RANDOM else options[0]
		options.erase(move)
		e.ready_round[move] = round_number + move.cooldown + 1
		for target in _aim(e, move.skill, move.aim):
			for effect in move.skill.effects:
				_apply_effect(e, target, effect)


func _declare(e: CombatUnit) -> void:
	var data := e.data as EnemyData
	var used := {} ## EnemyMove -> times picked this round
	var next := 0 ## Where a top to bottom list carries on
	for i in data.attack_count:
		var move := _pick_attack(e, data, used, next)
		if move != null:
			used[move] = used.get(move, 0) + 1
			if not move.always_first:
				next = data.attacks.find(move) + 1
		var n := Intent.new()
		n.id = _new_id()
		n.enemy = e
		n.move = move
		n.skill = move.skill if move != null else data.basic_attack
		n.round_declared = round_number
		n.targets = _aim(e, n.skill, move.aim if move != null else EnemyMove.Aim.RANDOM)
		intents.append(n)
	for move: EnemyMove in used:
		e.ready_round[move] = round_number + move.cooldown + 1


## The next attack from the enemy's list, or null for its basic attack.
func _pick_attack(e: CombatUnit, data: EnemyData, used: Dictionary, next: int) -> EnemyMove:
	for move in data.attacks:
		if move.always_first and _move_allowed(e, move, used):
			return move
	if data.attack_order == EnemyData.Order.RANDOM:
		# A locked move stays in the draw, and its share goes to the basic attack. Otherwise locking a weak
		# attack would only make the strong ones more common.
		var options: Array[EnemyMove] = []
		for move in data.attacks:
			if not move.always_first and (_move_allowed(e, move, used) or _is_locked(e, move)):
				options.append(move)
		if options.is_empty():
			return null
		var rolled := _roll_move(options)
		return rolled if _move_allowed(e, rolled, used) else null
	for step in data.attacks.size():
		var move := data.attacks[(next + step) % data.attacks.size()]
		if not move.always_first and _move_allowed(e, move, used):
			return move
	return null


func _roll_move(options: Array[EnemyMove]) -> EnemyMove:
	var total := 0
	for move in options:
		total += move.weight
	var roll := rng.randi_range(0, total - 1)
	for move in options:
		roll -= move.weight
		if roll < 0:
			return move
	return options[0]


func _move_allowed(e: CombatUnit, move: EnemyMove, used: Dictionary) -> bool:
	if int(e.ready_round.get(move, 0)) > round_number:
		return false
	if move.uses_per_turn > 0 and int(used.get(move, 0)) >= move.uses_per_turn:
		return false
	match move.when:
		EnemyMove.When.ROUND_ONE: return round_number == 1
		EnemyMove.When.EVERY_N_ROUNDS: return round_number % maxi(1, move.value) == 0
		EnemyMove.When.BELOW_HEALTH: return e.hp * 100 < e.max_hp * move.value
	return true


## Resting because of a Lock.
func _is_locked(e: CombatUnit, move: EnemyMove) -> bool:
	return e.locked.has(move) and int(e.ready_round.get(move, 0)) > round_number


## Who an enemy's skill goes for. Stops early when there are fewer heroes than it can hit.
func _aim(e: CombatUnit, skill: SkillData, aim: EnemyMove.Aim) -> Array[CombatUnit]:
	var result: Array[CombatUnit] = []
	match skill.target:
		SkillData.Target.SELF: return [e]
		SkillData.Target.ALL_ALLIES: return living(enemies)
		SkillData.Target.ALLY, SkillData.Target.OTHER_ALLY:
			result.append_array(living(enemies))
			if skill.target == SkillData.Target.OTHER_ALLY:
				result.erase(e)
			while result.size() > 1:
				result.remove_at(rng.randi_range(0, result.size() - 1))
			return result
	var options := living(heroes)
	var wanted := options.size() if skill.target == SkillData.Target.ALL_FOES else skill.max_targets
	while result.size() < wanted and not options.is_empty():
		var best := rng.randi_range(0, options.size() - 1) # Ties go to a random hero
		if aim != EnemyMove.Aim.RANDOM:
			for i in options.size():
				if _aim_score(options[i], aim) > _aim_score(options[best], aim):
					best = i
		result.append(options.pop_at(best))
	return result


func _aim_score(h: CombatUnit, aim: EnemyMove.Aim) -> float:
	match aim:
		EnemyMove.Aim.LOWEST_HEALTH: return -h.hp
		EnemyMove.Aim.HIGHEST_HEALTH: return h.hp
		EnemyMove.Aim.LOWEST_STAMINA: return -h.stamina
		EnemyMove.Aim.HIGHEST_POWER: return h.stat(Stats.Primary.POWER)
	return 0.0


# --- Player turn -------------------------------------------------------------

## Returns "" when the skill can be used, or the reason it can't.
func why_not(h: CombatUnit, skill: SkillData) -> String:
	if resolving:
		return "The turn is resolving."
	if not h.alive():
		return "%s is down." % h.display_name
	if h.stun != CombatUnit.STUN_NONE:
		return "%s is stunned." % h.display_name
	if h.used_this_turn.has(skill):
		return "Already used this turn."
	if int(h.ready_round.get(skill, 0)) > round_number:
		return "Ready in %d turn(s)." % (int(h.ready_round[skill]) - round_number)
	if h.ap < skill.cost:
		return "Needs %d action points." % skill.cost
	if skill.clashes() and _unclaimed().is_empty():
		return "No unmatched attacks to clash with."
	return ""


func can_target(h: CombatUnit, skill: SkillData, target: CombatUnit, intent: Intent = null) -> bool:
	if target == null or not target.alive():
		return false
	match skill.target:
		SkillData.Target.FOE: return not target.is_hero
		SkillData.Target.DECLARED_ATTACK:
			if target.is_hero:
				return false
			if skill.is_attack():
				return true
			var n := intent if intent != null else _best_intent(h, skill, target)
			return n != null and _intent_ok(h, skill, n)
		SkillData.Target.ALLY: return target.is_hero
		SkillData.Target.OTHER_ALLY: return target.is_hero and target != h
		SkillData.Target.SELF: return target == h
	return true


func _intent_ok(h: CombatUnit, skill: SkillData, n: Intent) -> bool:
	if not n.live:
		return false
	for effect in skill.effects:
		if effect is BaitEffect and (n.claimed_by >= 0 or n.hits_everyone() or n.targets.has(h)):
			return false
		if effect is LockEffect and not n.can_be_locked():
			return false
	return true


## The attack a Lock or Bait picks when the player clicks the enemy instead of one attack.
func _best_intent(h: CombatUnit, skill: SkillData, enemy: CombatUnit) -> Intent:
	var best: Intent = null
	var best_score := 0
	for n in live_intents(enemy):
		if not _intent_ok(h, skill, n):
			continue
		var score := n.threat() - (100000 if n.claimed_by >= 0 else 0)
		if best == null or score > best_score:
			best = n
			best_score = score
	return best


func use_instant(h: CombatUnit, skill: SkillData, target: CombatUnit, intent: Intent = null) -> Array[Dictionary]:
	_events = []
	if why_not(h, skill) != "" or skill.is_attack():
		return _take_events()
	var chosen: Array[CombatUnit] = []
	match skill.target:
		SkillData.Target.ALL_ALLIES: chosen = living(heroes)
		SkillData.Target.ALL_FOES: chosen = living(enemies)
		_:
			if not can_target(h, skill, target, intent):
				return _take_events()
			chosen = [target]
	if skill.target == SkillData.Target.DECLARED_ATTACK and intent == null:
		intent = _best_intent(h, skill, target)
	_pay(h, skill)
	_event("cast", {"src": h, "text": skill.name})
	for t in chosen:
		for effect in skill.effects:
			_apply_effect(h, t, effect, {"skill": skill, "intent": intent})
	return _take_events()


# --- Effects and passives ----------------------------------------------------

## Does one effect from a skill or passive. "how" can hold the skill, the declared attack it was aimed at,
## excess healing, and whether it came from a passive.
func _apply_effect(src: CombatUnit, t: CombatUnit, effect: SkillEffect, how := {}) -> void:
	if not t.alive():
		return
	if effect.can_be_resisted and src.is_hero != t.is_hero and not _effect_lands(src, t):
		return
	if effect is StatusEffect:
		var e := effect as StatusEffect
		var amount := e.flat + floori(_scaled(src, e.scaling, e.status))
		_add_stack(src, t, e.status, amount)
		if e.also_gain != null:
			_add_stack(src, src, e.also_gain, amount)
	elif effect is ShieldEffect:
		var e := effect as ShieldEffect
		var amount := e.flat + roundi(_scaled(src, e.scaling)) + floori(int(how.get("excess", 0)) * e.of_excess_healing / 100.0)
		if amount > 0:
			t.shield += amount
			_event("buff", {"src": src, "dst": t, "text": "+%d Shield" % amount})
		if e.also_gain != null:
			_add_stack(src, src, e.also_gain, amount)
	elif effect is HealEffect:
		var e := effect as HealEffect
		var amount := e.flat + roundi(_scaled(src, e.scaling))
		var healed := mini(amount, t.max_hp - t.hp)
		t.hp += healed
		_event("heal", {"src": src, "dst": t, "amount": healed})
		if not how.get("passive", false): # Or a passive that heals would trigger itself
			_trigger(PassiveData.Trigger.ON_HEAL, src, t, {"skill": how.get("skill"), "excess": amount - healed})
	elif effect is StaminaEffect:
		var amount := (effect as StaminaEffect).amount
		t.stamina = minf(t.max_stamina, t.stamina + amount)
		_event("buff", {"src": src, "dst": t, "text": "+%d Stamina" % amount})
	elif effect is ScaleStatusEffect:
		var e := effect as ScaleStatusEffect
		for s in e.statuses:
			t.set_stacks(s, floori(t.count(s.id) * e.percent / 100.0))
		_event("buff", {"src": src, "dst": t, "text": e.message})
	elif effect is DetonateEffect:
		var e := effect as DetonateEffect
		var damage := roundi(t.count(e.status.id) * e.multiplier)
		t.set_stacks(e.status, 0)
		var skill: SkillData = how.get("skill")
		_pure_damage(t, damage, skill.name if skill != null else e.status.name, src)
	elif effect is BaitEffect:
		var n: Intent = how.intent
		if not n.targets.has(src):
			n.targets[0] = src
		_event("buff", {"src": src, "dst": src, "text": "Come at me!"})
	elif effect is LockEffect:
		_lock(how.intent, (effect as LockEffect).turns)


## Percent of the fighter's stats, added up. A status never boosts how much of itself is added.
func _scaled(u: CombatUnit, scaling: Dictionary[Stats.Primary, int], status: StatusData = null) -> float:
	var total := 0.0
	for key in scaling:
		total += u.stat(key, status) * scaling[key] / 100.0
	return total


## Runs the owner's passives that wait for this moment. "other" is whoever was hit, healed or struck.
func _trigger(when: PassiveData.Trigger, owner: CombatUnit, other: CombatUnit = null, how := {}) -> void:
	for p in owner.passives:
		if p.trigger == when:
			_run_passive(p, owner, other, how)


func _run_passive(p: PassiveData, owner: CombatUnit, other: CombatUnit, how := {}) -> void:
	if p.only_skill != null and p.only_skill != how.get("skill"):
		return
	var chosen: Array[CombatUnit] = []
	match p.who:
		PassiveData.Who.OWNER: chosen = [owner]
		PassiveData.Who.OTHER:
			if other != null:
				chosen = [other]
		PassiveData.Who.ALL_ALLIES: chosen = living(heroes if owner.is_hero else enemies)
		PassiveData.Who.ALL_FOES: chosen = living(enemies if owner.is_hero else heroes)
	for t in chosen:
		for effect in p.effects:
			_apply_effect(owner, t, effect, {"skill": how.get("skill"), "excess": how.get("excess", 0), "passive": true})


## For passives such as Paper Trail, which a team only benefits from once.
func _trigger_team(when: PassiveData.Trigger, team: Array[CombatUnit], other: CombatUnit) -> void:
	var done := {}
	for u in living(team):
		for p in u.passives:
			if p.trigger == when and not done.has(p):
				done[p] = true
				_run_passive(p, u, other)


func _lock(n: Intent, turns: int) -> void:
	n.live = false
	n.enemy.locked[n.move] = round_number
	n.enemy.ready_round[n.move] = maxi(n.enemy.ready_round.get(n.move, 0), round_number + turns + 1)
	n.enemy.openings += 1
	# An attack that was going to match it strikes into the Opening instead.
	var item := queue_item(n.claimed_by)
	n.claimed_by = -1
	if not item.is_empty():
		item.intents.erase(n.id)
		if not (item.skill as SkillData).clashes():
			item.openings.append(n.enemy)
	_event("note", {"dst": n.enemy, "text": "Locked: Opening!"})


# --- Queueing attacks --------------------------------------------------------

func _pay(h: CombatUnit, skill: SkillData) -> void:
	h.ap -= skill.cost
	if skill != h.normal_attack:
		h.used_this_turn[skill] = true
	if skill.cooldown > 0:
		h.ready_round[skill] = round_number + skill.cooldown + 1


## How many targets the player may pick for a multi-target attack, or 1 for any other skill.
func max_picks(skill: SkillData) -> int:
	if skill.clashes():
		return mini(skill.max_targets, _unclaimed().size())
	if skill.is_multi():
		return mini(skill.max_targets, living(enemies).size())
	return 1


## Turns a click into one pick for a multi-target attack: {"enemy", "intent"}. Empty if it can't be picked.
## Flame War picks declared attacks, so it can pick one enemy several times. Purge picks each enemy once.
func make_pick(h: CombatUnit, skill: SkillData, enemy: CombatUnit, intent: Intent, picks: Array[Dictionary]) -> Dictionary:
	if not can_target(h, skill, enemy):
		return {}
	if intent != null and (not intent.live or intent.claimed_by >= 0 or intent.enemy != enemy):
		intent = null
	if skill.clashes():
		var taken := picks.map(func(pick: Dictionary) -> Intent: return pick.intent)
		if intent != null:
			return {} if taken.has(intent) else {"enemy": enemy, "intent": intent}
		for on_hero: bool in [true, false]:
			for n in _unclaimed(enemy):
				if n.targets.has(h) == on_hero and not taken.has(n):
					return {"enemy": enemy, "intent": n}
		return {}
	for pick in picks:
		if pick.enemy == enemy:
			return {}
	return {"enemy": enemy, "intent": intent if intent != null else _default_intent(h, enemy)}


## Queues a multi-target attack on exactly these picks, struck in the order they were picked.
func queue_picks(h: CombatUnit, skill: SkillData, picks: Array[Dictionary]) -> Dictionary:
	if picks.is_empty() or picks.size() > max_picks(skill) or why_not(h, skill) != "":
		return {}
	var item := {"id": _new_id(), "hero": h, "skill": skill, "enemy": picks[0].enemy, "intents": [], "enemies": [], "openings": []}
	for pick in picks:
		if not item.enemies.has(pick.enemy):
			item.enemies.append(pick.enemy)
		if pick.intent != null:
			item.intents.append(pick.intent.id)
			pick.intent.claimed_by = item.id
	_pay(h, skill)
	queue.append(item)
	return item


## Queues an attack. With no intent given, it picks the most useful thing to strike.
## Multi-target attacks fill their other targets automatically here. The screen uses queue_picks() instead.
func queue_attack(h: CombatUnit, skill: SkillData, enemy: CombatUnit, intent: Intent = null) -> Dictionary:
	if why_not(h, skill) != "" or not skill.is_attack() or not can_target(h, skill, enemy):
		return {}
	var item := {"id": _new_id(), "hero": h, "skill": skill, "enemy": enemy, "intents": [], "enemies": [enemy], "openings": []}
	if intent != null and (not intent.live or intent.claimed_by >= 0 or intent.enemy != enemy):
		intent = null
	if skill.clashes():
		for n in _clash_order(h, enemy, intent):
			if item.intents.size() < skill.max_targets:
				item.intents.append(n.id)
	elif skill.is_multi():
		for step in range(1, enemies.size()):
			var other := enemies[(enemy.index + step) % enemies.size()]
			if other.alive() and item.enemies.size() < skill.max_targets:
				item.enemies.append(other)
		for e: CombatUnit in item.enemies:
			var n := intent if e == enemy and intent != null else _default_intent(h, e)
			if n != null:
				item.intents.append(n.id)
	elif intent != null:
		item.intents.append(intent.id)
	elif free_openings(enemy) > 0:
		item.openings.append(enemy)
	else:
		var n := _default_intent(h, enemy)
		if n != null:
			item.intents.append(n.id)
	for id: int in item.intents:
		intent_by_id(id).claimed_by = item.id
	_pay(h, skill)
	queue.append(item)
	return item


func unqueue(id: int) -> void:
	var item := queue_item(id)
	if item.is_empty() or resolving:
		return
	for n in intents:
		if n.claimed_by == id:
			n.claimed_by = -1
	var h: CombatUnit = item.hero
	h.ap += (item.skill as SkillData).cost
	h.used_this_turn.erase(item.skill)
	h.ready_round.erase(item.skill)
	queue.erase(item)


func move_in_queue(id: int, by: int) -> void:
	var from := queue.find(queue_item(id))
	var to := from + by
	if resolving or from < 0 or to < 0 or to >= queue.size():
		return
	var item := queue[from]
	queue.remove_at(from)
	queue.insert(to, item)


## Openings on this enemy that no queued attack is using yet.
func free_openings(enemy: CombatUnit) -> int:
	var used := 0
	for item in queue:
		used += item.openings.count(enemy)
	return enemy.openings - used


func _unclaimed(enemy: CombatUnit = null) -> Array[Intent]:
	var result: Array[Intent] = []
	for n in live_intents(enemy):
		if n.claimed_by < 0:
			result.append(n)
	return result


func _default_intent(h: CombatUnit, enemy: CombatUnit) -> Intent:
	var options := _unclaimed(enemy)
	for n in options:
		if n.targets.has(h):
			return n
	return options[0] if not options.is_empty() else null


func _clash_order(h: CombatUnit, enemy: CombatUnit, first: Intent) -> Array[Intent]:
	var result: Array[Intent] = []
	if first != null:
		result.append(first)
	for same_enemy: bool in [true, false]:
		for on_ally: bool in [true, false]:
			for n in _unclaimed():
				if (n.enemy == enemy) == same_enemy and n.targets.has(h) != on_ally and not result.has(n):
					result.append(n)
	return result


# --- Forecast ----------------------------------------------------------------

## What the player can expect from an attack, before any dice are rolled.
func forecast(h: CombatUnit, skill: SkillData, enemy: CombatUnit, intent: Intent = null) -> Dictionary:
	var wide := skill.is_multi()
	var opening := intent == null and not wide and free_openings(enemy) > 0
	if intent == null and not opening:
		intent = _default_intent(h, enemy)
	var unguarded := opening or enemy.stun != CombatUnit.STUN_NONE or live_intents(enemy).is_empty()
	var attack := _attack_profile(h, skill, enemy)
	var result := {
		"damage": _total_damage(attack, h, enemy, unguarded),
		"hit": _hit_chance(h, enemy), "crit": _crit_chance(h, enemy), "unguarded": unguarded, "opening": opening,
		"double": unguarded and _doubles(h, enemy),
		"first": h.speed() >= enemy.speed(), "reply": 0, "reply_hit": 0,
	}
	if not unguarded:
		if intent == null:
			intent = live_intents(enemy)[0]
		result.reply = incoming_damage(intent, h, false)
		result.reply_hit = _hit_chance(enemy, h)
	return result


## Damage a declared attack would do to this hero, for the numbers on the screen.
func incoming_damage(n: Intent, h: CombatUnit, unguarded := true) -> int:
	return _total_damage(_attack_profile(n.enemy, n.skill, h), n.enemy, h, unguarded)


## Attack damage this hero should expect this round if nothing dodges, blocks or crits.
func expected_damage(h: CombatUnit) -> int:
	var total := 0
	for n in live_intents():
		var item := queue_item(n.claimed_by)
		var matched_by: CombatUnit = item.get("hero")
		var hit := n.targets.duplicate()
		if matched_by != null and not hit.has(matched_by):
			hit[0] = matched_by
		if hit.has(h):
			total += incoming_damage(n, h, h != matched_by)
	return total


## Damage that ignores shields: Bleed from this hero's queued attacks, then Poison. Counters and doubles can add more Bleed.
func expected_pure_damage(h: CombatUnit) -> int:
	var total := 0
	var left := {}
	for id: String in h.stacks:
		var s := Database.status(id)
		if s.hurts == StatusData.Hurts.AFTER_EACH_ACTION:
			left[s] = h.stacks[id]
		elif s.hurts == StatusData.Hurts.END_OF_COMBAT:
			total += h.stacks[id]
	for item in queue:
		if item.hero == h:
			for s: StatusData in left:
				total += left[s]
				left[s] = s.after_fading(left[s])
	return total


# --- Resolution --------------------------------------------------------------

func end_turn() -> void:
	resolving = true
	combat_ended = false


## True until every fight and the end of combat have played out this round.
func has_steps() -> bool:
	return resolving and outcome() == ONGOING and not combat_ended


## Runs the next queued attack, or the next unmatched enemy attack once the queue is empty, or else the end of combat.
func resolve_step() -> Array[Dictionary]:
	_events = []
	if not queue.is_empty():
		_resolve_item(queue.pop_front())
	else:
		var next: Intent = null
		for n in live_intents():
			if next == null or n.enemy.speed() > next.enemy.speed():
				next = n
		if next != null:
			_unmatched(next)
		elif not combat_ended:
			_end_combat()
	return _take_events()


## Poison hurts everyone who has it, even if they didn't act. Debuffs halve afterwards.
func _end_combat() -> void:
	combat_ended = true
	_event("phase", {"text": "End of combat"})
	for u: CombatUnit in heroes + enemies:
		for id: String in u.stacks.keys():
			var s := Database.status(id)
			if s.hurts == StatusData.Hurts.END_OF_COMBAT and u.alive():
				_pure_damage(u, u.stacks[id], s.name)
		_fade(u, StatusData.Fades.END_OF_COMBAT)


func _pure_damage(u: CombatUnit, amount: int, label: String, src: CombatUnit = null) -> void:
	u.hp = maxi(0, u.hp - amount)
	var event := {"dst": u, "amount": amount, "label": label}
	if src != null:
		event.src = src
	_event("damage", event)
	_check_death(u)


## Call after each action a unit takes in combat. Triggers Bleed.
func _after_action(u: CombatUnit) -> void:
	for id: String in u.stacks.keys():
		var s := Database.status(id)
		if s.hurts == StatusData.Hurts.AFTER_EACH_ACTION and u.alive():
			var damage: int = u.stacks[id]
			if s.fades == StatusData.Fades.WHEN_IT_TRIGGERS:
				u.set_stacks(s, s.after_fading(damage))
			_pure_damage(u, damage, s.name)


func _resolve_item(item: Dictionary) -> void:
	var h: CombatUnit = item.hero
	var skill: SkillData = item.skill
	if not h.can_act():
		if h.alive():
			_event("note", {"dst": h, "text": "%s lost" % skill.name})
		return
	_event("attack", {"src": h, "dst": item.enemy, "text": skill.name})
	var multi := skill.is_multi()
	var swung := false
	var struck := false
	for strike in _strikes(item):
		var e: CombatUnit = strike.enemy
		var n: Intent = strike.intent
		if not e.alive() or not h.can_act() or (skill.clashes() and not n.live):
			continue
		if n != null and not n.live: # An earlier strike of this attack ended it, such as by felling its only target
			n = null
		struck = true
		# A hero stunned or beaten before their blow lands doesn't use up or apply anything.
		if not _fight(h, e, _attack_profile(h, skill, e), n, item.openings.has(e), multi):
			continue
		swung = true
		if skill.spends != null and skill.spends_targets_stacks:
			e.set_stacks(skill.spends, 0)
		if not e.alive():
			_trigger(PassiveData.Trigger.ON_DEFEAT, h, e, {"skill": skill})
	if skill.spends != null and not skill.spends_targets_stacks and swung:
		h.set_stacks(skill.spends, 0)
	if multi and swung:
		_after_action(h)
	if not struck and not skill.clashes():
		_event("note", {"dst": h, "text": "No target left"})


## What a queued attack goes for, in order: {"enemy", "intent"}. A clash strikes declared attacks, others strike enemies.
func _strikes(item: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if (item.skill as SkillData).clashes():
		for id: int in item.intents:
			var n := intent_by_id(id)
			result.append({"enemy": n.enemy, "intent": n})
		return result
	for e: CombatUnit in item.enemies:
		var matched: Intent = null
		for id: int in item.intents:
			var n := intent_by_id(id)
			if n.enemy == e and n.live:
				matched = n
		result.append({"enemy": e, "intent": matched})
	return result


## Everything about an attack that _attack() needs. "raw" is the damage of all hits together, before bonuses.
func _attack_profile(a: CombatUnit, skill: SkillData, d: CombatUnit) -> Dictionary:
	var raw := _scaled(a, skill.scaling)
	for item in a.gear:
		if item is WeaponData:
			raw += a.stat((item as WeaponData).stat()) * (item as WeaponData).damage_bonus / 100.0
	if skill.spends != null:
		var spent := (d if skill.spends_targets_stacks else a).count(skill.spends.id)
		raw += spent * (_scaled(a, skill.per_stack_scaling) + skill.per_stack_damage)
	return {"skill": skill, "raw": raw, "extra": 0.0}


## A hero's attack on an enemy: into an Opening, a clash, or a free hit on an unguarded enemy.
## Returns false if the enemy struck first and the hero never got to attack.
## With multi, the caller triggers the hero's Bleed once after every target.
func _fight(h: CombatUnit, e: CombatUnit, attack: Dictionary, n: Intent, opening: bool, multi: bool) -> bool:
	if opening and e.openings > 0:
		e.openings -= 1
		_event("note", {"dst": e, "text": "Opening!"})
		_attack(h, e, attack, true, false)
		if e.alive():
			_trigger_team(PassiveData.Trigger.TEAM_STRIKES_OPENING, heroes, e)
		if not multi:
			_after_action(h)
		_try_double(h, e, false)
		return true
	if n == null:
		# Leave attacks that another hero is lined up to match, if there is a free one.
		var options := _unclaimed(e)
		if options.is_empty():
			options = live_intents(e)
		for option in options:
			if n == null or (option.targets.has(h) and not n.targets.has(h)):
				n = option
	if n == null or e.stun != CombatUnit.STUN_NONE:
		_attack(h, e, attack, true, true)
		if not multi:
			_after_action(h)
		_try_double(h, e, true)
		return true
	n.live = false
	if not n.targets.has(h):
		n.targets[0] = h
	_event("clash", {"src": h, "dst": e})
	if h.speed() >= e.speed():
		_attack(h, e, attack, false, true)
		if not multi:
			_after_action(h)
		if e.can_act():
			_enemy_strikes(n, h)
	else:
		_enemy_strikes(n, h)
		if not h.can_act() or not e.alive():
			return false
		_attack(h, e, attack, false, true)
		if not multi:
			_after_action(h)
	return true


func _unmatched(n: Intent) -> void:
	n.live = false
	if not n.enemy.can_act():
		return
	_event("attack", {"src": n.enemy, "dst": n.targets[0], "text": n.skill.name})
	_enemy_strikes(n, null)
	if n.targets.size() == 1:
		_try_double(n.enemy, n.targets[0], true)


func _enemy_strikes(n: Intent, matched_by: CombatUnit) -> void:
	var swung := false
	for t in n.targets:
		if t.alive() and n.enemy.can_act():
			swung = true
			_attack(n.enemy, t, _attack_profile(n.enemy, n.skill, t), t != matched_by, true)
	if swung:
		if n.round_declared > int(n.enemy.locked.get(n.move, round_number)): # Used since it was locked
			n.enemy.locked.erase(n.move)
		_after_action(n.enemy)


func _try_double(a: CombatUnit, d: CombatUnit, can_counter: bool) -> void:
	if a.can_act() and d.alive() and _doubles(a, d):
		_event("note", {"dst": a, "text": "Double!"})
		_attack(a, d, _attack_profile(a, a.normal_attack, d), true, can_counter)
		_after_action(a)


func _doubles(a: CombatUnit, d: CombatUnit) -> bool:
	return a.speed() * 100 >= rules.double_speed * d.speed()


func _hit_chance(a: CombatUnit, d: CombatUnit) -> int:
	return clampi(a.chance(Stats.Special.ACCURACY) - d.chance(Stats.Special.DODGE), 0, 100)


func _crit_chance(a: CombatUnit, d: CombatUnit) -> int:
	return clampi(a.chance(Stats.Special.CRIT) - d.chance(Stats.Special.CRIT_AVOID), 0, 100)


## Bonuses add together, then Weaken and Fortify reduce the total.
func _damage(raw: float, a: CombatUnit, d: CombatUnit, extra: float, unguarded: bool, crit: bool) -> int:
	var bonus := 1.0 + a.power_bonus() + extra
	if unguarded:
		bonus += rules.unguarded_bonus / 100.0
	if crit:
		bonus += a.crit_damage() - 1.0
	return maxi(1, roundi(raw * bonus * a.damage_dealt_mult() * d.damage_taken_mult()))


## What an attack deals if every hit lands and none of them crit or get blocked.
func _total_damage(attack: Dictionary, a: CombatUnit, d: CombatUnit, unguarded: bool) -> int:
	var hits: int = attack.skill.hit_count
	return hits * _damage(attack.raw / hits, a, d, attack.extra, unguarded, false)


## One attack on one target: every hit, then what it does on top, then the counter.
func _attack(a: CombatUnit, d: CombatUnit, attack: Dictionary, unguarded: bool, can_counter: bool, is_counter := false) -> void:
	if not d.alive() or not a.alive():
		return
	var skill: SkillData = attack.skill
	var sure_crit := a.status_with(StatusData.Rule.NEXT_COUNTER_CRITS) if is_counter else null
	var landed := false
	for i in skill.hit_count:
		if d.alive() and _hit(a, d, attack, unguarded, is_counter, sure_crit != null):
			landed = true
	if landed and sure_crit != null:
		a.set_stacks(sure_crit, 0)
	if not d.alive():
		return
	for effect in skill.effects:
		if landed or effect.even_if_dodged:
			_apply_effect(a, d, effect, {"skill": skill})
	if landed:
		_trigger(PassiveData.Trigger.ON_HIT, a, d, {"skill": skill})
		_trigger(PassiveData.Trigger.WHEN_HIT, d, a)
	if can_counter and (landed or d.has_passive_rule(PassiveData.Rule.COUNTER_AFTER_DODGE)):
		_try_counter(d, a)


## One hit of an attack. Returns false if it was dodged.
func _hit(a: CombatUnit, d: CombatUnit, attack: Dictionary, unguarded: bool, is_counter: bool, sure_crit: bool) -> bool:
	if not _roll(_hit_chance(a, d)):
		_event("dodge", {"src": a, "dst": d})
		return false
	var skill: SkillData = attack.skill
	var crit := _roll(_crit_chance(a, d)) or sure_crit
	var damage := _damage(attack.raw / skill.hit_count, a, d, attack.extra, unguarded, crit)
	var drain := float(skill.stamina_drain) / skill.hit_count
	if unguarded:
		drain *= skill.unguarded_drain / 100.0
	var blocked := _roll(d.chance(Stats.Special.BLOCK))
	if blocked:
		damage = maxi(1, roundi(damage * (100 - rules.block_reduction) / 100.0))
		drain *= (100 - rules.block_reduction) / 100.0
	var absorbed := mini(d.shield, damage)
	var through := damage - absorbed
	if skill.damage_type == SkillData.DamageType.CRUSH:
		through = maxi(through, floori(damage * rules.crush_through / 100.0))
	d.shield -= absorbed
	d.hp = maxi(0, d.hp - through)
	if d.stun == CombatUnit.STUN_NONE:
		d.stamina = maxf(0.0, d.stamina - drain * maxf(float(through) / damage, skill.drain_through_shield / 100.0))
	_event("hit", {"src": a, "dst": d, "amount": through, "absorbed": absorbed, "crit": crit, "blocked": blocked,
		"counter": is_counter, "unguarded": unguarded})
	if through == 0:
		_trigger(PassiveData.Trigger.SHIELD_TAKES_ALL, d, a)
	_check_death(d)
	if d.alive() and d.stamina <= 0.0 and d.stun == CombatUnit.STUN_NONE:
		d.stun = CombatUnit.STUN_NOW
		_cancel_intents(d)
		_event("stun", {"dst": d, "text": "STUNNED!"})
	return true


## A counter is a normal attack, and can't be countered itself.
func _try_counter(d: CombatUnit, a: CombatUnit) -> void:
	if not d.can_act() or not a.alive() or not _roll(d.chance(Stats.Special.COUNTER)):
		return
	var attack := _attack_profile(d, d.normal_attack, a)
	attack.extra = d.counter_damage() - 1.0
	_event("note", {"dst": d, "text": "Counter!"})
	_attack(d, a, attack, false, false, true)
	_after_action(d)


func _check_death(u: CombatUnit) -> void:
	if u.alive():
		return
	u.shield = 0
	u.openings = 0
	_cancel_intents(u)
	if u.is_hero:
		for n in live_intents():
			n.targets.erase(u)
			if n.targets.is_empty():
				n.live = false
	_event("death", {"dst": u})


func _cancel_intents(u: CombatUnit) -> void:
	for n in intents:
		if n.enemy == u:
			n.live = false


# --- Helpers -----------------------------------------------------------------

func _add_stack(src: CombatUnit, dst: CombatUnit, status: StatusData, amount: int) -> void:
	if amount <= 0:
		return
	dst.set_stacks(status, dst.count(status.id) + amount)
	var text := "+%d %s" % [amount, status.name]
	if status.is_switch():
		text = status.name
	elif status.max_stacks > 0:
		text = "%s %d/%d" % [status.name, dst.count(status.id), status.max_stacks]
	_event("stack", {"src": src, "dst": dst, "text": text, "stack": status.id})


func effect_chance(a: CombatUnit, d: CombatUnit) -> int:
	return clampi(a.chance(Stats.Special.EFFECT_CHANCE) - d.chance(Stats.Special.EFFECT_RESIST), 0, 100)


func _effect_lands(a: CombatUnit, d: CombatUnit) -> bool:
	if _roll(effect_chance(a, d)):
		return true
	_event("note", {"dst": d, "text": "Resisted"})
	return false


func _roll(percent: int) -> bool:
	return rng.randi_range(1, 100) <= percent


func _random_living(units: Array[CombatUnit]) -> CombatUnit:
	var options := living(units)
	return options[rng.randi_range(0, options.size() - 1)] if not options.is_empty() else null


func _new_id() -> int:
	_next_id += 1
	return _next_id


func _event(type: String, data := {}) -> void:
	data["type"] = type
	var state := {}
	for u: CombatUnit in heroes + enemies:
		state[u] = u.snapshot()
	data["state"] = state
	_events.append(data)


func _take_events() -> Array[Dictionary]:
	if outcome() == WON and not battle_ended: # Every way to win ends up here
		battle_ended = true
		for h in living(heroes):
			_trigger(PassiveData.Trigger.END_OF_BATTLE, h)
	var result := _events
	_events = []
	return result
