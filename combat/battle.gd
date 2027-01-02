class_name Battle
extends RefCounted
## The combat rules, with no visuals. The screen calls these methods and plays back the events they return.
##
## A round: begin_round() runs the enemy turn (regen, casts, declared attacks) and starts the player's turn
## (regen). The player then calls use_instant() and queue_attack(). end_turn() locks the queue in, and
## resolve_step() runs one fight at a time, then the end of combat, where poison triggers and debuffs halve.
##
## Bleed triggers after each action its owner takes in combat: an attack, reply, counter or double hit.
## An attack on several targets is one action.

const UNGUARDED_BONUS := 0.5
const DOUBLE_SPEED := 1.5
const STAMINA_REGEN := 10
const BREAKER_UNGUARDED := 1.5
const BREAKER_THROUGH_SHIELD := 0.5
const MAX_WARNINGS := 3
const DETONATE := 2.5
const BLEED_KEPT := 0.75 ## Share of Bleed left after it triggers.
## These halve at the start of their owner's turn, and debuffs at the end of combat. Bleed only fades by triggering.
const BUFFS: Array[String] = ["power_up", "fortify", "smug", "slippery", "pent_up"]
const DEBUFFS: Array[String] = ["poison", "weaken", "slow"]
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
		e.cast_wait = 0 if _data(e).cast_every == 1 else rng.randi_range(0, 1)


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
		e.locked_next = false
	for h in heroes:
		_turn_start(h)
		h.ap = CombatUnit.MAX_AP if h.can_act() else 0
		h.used_this_turn.clear()
	_event("phase", {"text": "Your turn"})
	return _take_events()


## Where effects that trigger at the start of a battle go. Nothing has one yet.
func _battle_start(_u: CombatUnit) -> void:
	pass


## Regen, and buffs and shields fading. Skipped in round 1, so start of battle effects keep their full value.
func _turn_start(u: CombatUnit) -> void:
	if round_number == 1 or not u.alive():
		return
	if u.main_event:
		u.main_event = false
		u.stacks.power_up = 0
	_halve(u, BUFFS)
	u.shield = floori(u.shield / 2.0)
	u.openings = 0
	u.got_em = false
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
			u.stamina = minf(u.max_stamina, u.stamina + STAMINA_REGEN)


func _halve(u: CombatUnit, keys: Array[String]) -> void:
	for key in keys:
		u.stacks[key] = floori(u.stacks[key] / 2.0)


func _data(e: CombatUnit) -> Dictionary:
	return Roster.ENEMIES[e.type_id]


func _enemy_casts(e: CombatUnit) -> void:
	if e.cast_wait > 0:
		return
	var data := _data(e)
	if data.casts.is_empty():
		e.silenced = false
		return
	e.cast_wait = data.cast_every
	if e.silenced:
		e.silenced = false
		_event("note", {"dst": e, "text": "Muted! Can't cast"})
		return
	var options: Array = data.casts.duplicate()
	for i in int(data.cast_count):
		var cast: String = options.pop_at(rng.randi_range(0, options.size() - 1))
		var amount := floori(e.stat("skill") / 2.0)
		match cast:
			"shield":
				e.shield += e.stat("skill")
				_event("buff", {"src": e, "dst": e, "text": "+%d Shield" % e.stat("skill")})
			"power_up":
				_add_stack(e, e, "power_up", amount)
			_:
				var target := _random_living(heroes)
				if target != null and _effect_lands(e, target):
					_add_stack(e, target, cast, amount)


func _declare(e: CombatUnit) -> void:
	var data := _data(e)
	var count: int = data.intents
	if e.locked_next:
		count -= 1
		e.openings += 1
		_event("note", {"dst": e, "text": "Locked: Opening!"})
	for i in count:
		var n := Intent.new()
		n.id = _new_id()
		n.enemy = e
		n.type = data.attacks[rng.randi_range(0, data.attacks.size() - 1)]
		if i == 0 and data.get("breaker_each_round", false):
			n.type = "breaker"
		var options := living(heroes)
		var wanted: int = Intent.TYPES[n.type].count
		while n.targets.size() < wanted and not options.is_empty():
			n.targets.append(options.pop_at(rng.randi_range(0, options.size() - 1)))
		intents.append(n)


# --- Player turn -------------------------------------------------------------

## Returns "" when the skill can be used, or the reason it can't.
func why_not(h: CombatUnit, skill_id: String) -> String:
	var skill := SkillDB.get_skill(skill_id)
	if resolving:
		return "The turn is resolving."
	if not h.alive():
		return "%s is down." % h.display_name
	if h.stun != CombatUnit.STUN_NONE:
		return "%s is stunned." % h.display_name
	if skill_id != SkillDB.BASIC and h.used_this_turn.has(skill_id):
		return "Already used this turn."
	if int(h.ready_round.get(skill_id, 0)) > round_number:
		return "Ready in %d turn(s)." % (int(h.ready_round[skill_id]) - round_number)
	if h.ap < int(skill.cost):
		return "Needs %d action points." % skill.cost
	if skill.has("clashes") and _unclaimed().is_empty():
		return "No unmatched attacks to clash with."
	return ""


func can_target(h: CombatUnit, skill_id: String, target: CombatUnit, intent: Intent = null) -> bool:
	if target == null or not target.alive():
		return false
	match String(SkillDB.get_skill(skill_id).target):
		"enemy": return not target.is_hero
		"intent":
			if target.is_hero:
				return false
			var n := intent if intent != null else _best_intent(h, skill_id, target)
			return n != null and _intent_ok(h, skill_id, n)
		"ally": return target.is_hero
		"other_ally": return target.is_hero and target != h
		"self": return target == h
	return true


func _intent_ok(h: CombatUnit, skill_id: String, n: Intent) -> bool:
	if not n.live:
		return false
	if skill_id == "bait":
		return n.claimed_by < 0 and not n.hits_everyone() and not n.targets.has(h)
	return true


## The attack a Lock or Bait picks when the player clicks the enemy instead of one attack.
func _best_intent(h: CombatUnit, skill_id: String, enemy: CombatUnit) -> Intent:
	var best: Intent = null
	var best_score := -1
	for n in live_intents(enemy):
		if not _intent_ok(h, skill_id, n):
			continue
		var score: int = {"breaker": 4, "area": 3, "multi": 2, "single": 1}[n.type]
		if n.claimed_by >= 0:
			score -= 4
		if best == null or score > best_score:
			best = n
			best_score = score
	return best


func use_instant(h: CombatUnit, skill_id: String, target: CombatUnit, intent: Intent = null) -> Array[Dictionary]:
	_events = []
	if why_not(h, skill_id) != "" or SkillDB.is_attack(skill_id):
		return _take_events()
	var skill := SkillDB.get_skill(skill_id)
	var chosen: Array[CombatUnit] = []
	match String(skill.target):
		"all_allies": chosen = living(heroes)
		"all_enemies": chosen = living(enemies)
		_:
			if not can_target(h, skill_id, target, intent):
				return _take_events()
			chosen = [target]
	if skill.target == "intent" and intent == null:
		intent = _best_intent(h, skill_id, target)
	_pay(h, skill_id)
	_event("cast", {"src": h, "text": skill.name})
	for t in chosen:
		_apply_instant(h, skill_id, skill, t, intent)
	return _take_events()


func _apply_instant(h: CombatUnit, skill_id: String, skill: Dictionary, t: CombatUnit, intent: Intent) -> void:
	if skill.get("resistable", false) and not _effect_lands(h, t):
		return
	if skill.has("shield"):
		var amount := roundi(h.stat("will") * float(skill.shield))
		t.shield += amount
		_event("buff", {"src": h, "dst": t, "text": "+%d Shield" % amount})
		if skill.get("pent_from_shield", false):
			_add_stack(h, h, "pent_up", amount)
	if skill.has("stack"):
		var amount := floori(h.stat("skill") * float(skill.skill_share))
		_add_stack(h, t, skill.stack, amount)
		if skill.get("pent_from_stack", false):
			_add_stack(h, h, "pent_up", amount)
	if skill.has("heal"):
		var amount := roundi(h.stat("perception") * float(skill.heal))
		var healed := mini(amount, t.max_hp - t.hp)
		t.hp += healed
		_event("heal", {"src": h, "dst": t, "amount": healed})
		if h.class_id == "superfan":
			_add_stack(h, t, "power_up", 5)
			var extra := floori((amount - healed) / 2.0)
			if skill_id == "patch_up" and extra > 0:
				t.shield += extra
				_event("buff", {"src": h, "dst": t, "text": "+%d Shield" % extra})
	if skill.has("stamina"):
		t.stamina = minf(t.max_stamina, t.stamina + float(skill.stamina))
		_event("buff", {"src": h, "dst": t, "text": "+%d Stamina" % skill.stamina})
	match String(skill.get("effect", "")):
		"silence":
			t.silenced = true
			_event("buff", {"src": h, "dst": t, "text": "Muted"})
		"got_em":
			t.got_em = true
			_event("buff", {"src": h, "dst": t, "text": "Next counter crits"})
		"main_event":
			t.main_event = true
			t.stacks.power_up *= 2
			_event("buff", {"src": h, "dst": t, "text": "Power Up doubled!"})
		"cleanse":
			_halve(t, ["poison", "weaken", "bleed"])
			_event("buff", {"src": h, "dst": t, "text": "Debuffs halved"})
		"detonate":
			var damage := roundi(t.stacks.poison * DETONATE)
			t.stacks.poison = 0
			t.hp = maxi(0, t.hp - damage)
			_event("damage", {"src": h, "dst": t, "amount": damage, "label": "Call Out"})
			_check_death(t)
		"bait":
			for i in intent.targets.size():
				if intent.targets[i] != h:
					intent.targets[i] = h
					break
			_event("buff", {"src": h, "dst": h, "text": "Come at me!"})
		"lock":
			_lock(intent)
			if int(skill.turns) > 1:
				t.locked_next = true


func _lock(n: Intent) -> void:
	n.live = false
	n.locked = true
	n.enemy.openings += 1
	# An attack that was going to match it strikes into the Opening instead.
	var item := queue_item(n.claimed_by)
	n.claimed_by = -1
	if not item.is_empty():
		item.intents.erase(n.id)
		if not SkillDB.get_skill(item.skill).has("clashes"):
			item.openings.append(n.enemy)
	_event("note", {"dst": n.enemy, "text": "Locked: Opening!"})


func _pay(h: CombatUnit, skill_id: String) -> void:
	h.ap -= int(SkillDB.get_skill(skill_id).cost)
	if skill_id != SkillDB.BASIC:
		h.used_this_turn[skill_id] = true
	if SkillDB.every(skill_id) > 1:
		h.ready_round[skill_id] = round_number + SkillDB.every(skill_id)


## How many targets the player may pick for a multi-target attack, or 1 for any other skill.
func max_picks(skill_id: String) -> int:
	var skill := SkillDB.get_skill(skill_id)
	if skill.has("clashes"):
		return mini(int(skill.clashes), _unclaimed().size())
	if skill.has("enemies"):
		return mini(int(skill.enemies), living(enemies).size())
	return 1


## Turns a click into one pick for a multi-target attack: {"enemy", "intent"}. Empty if it can't be picked.
## Flame War picks declared attacks, so it can pick one enemy several times. Purge picks each enemy once.
func make_pick(h: CombatUnit, skill_id: String, enemy: CombatUnit, intent: Intent, picks: Array[Dictionary]) -> Dictionary:
	if not can_target(h, skill_id, enemy):
		return {}
	if intent != null and (not intent.live or intent.claimed_by >= 0 or intent.enemy != enemy):
		intent = null
	if SkillDB.get_skill(skill_id).has("clashes"):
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
func queue_picks(h: CombatUnit, skill_id: String, picks: Array[Dictionary]) -> Dictionary:
	if picks.is_empty() or picks.size() > max_picks(skill_id) or why_not(h, skill_id) != "":
		return {}
	var item := {"id": _new_id(), "hero": h, "skill": skill_id, "enemy": picks[0].enemy, "intents": [], "enemies": [], "openings": []}
	for pick in picks:
		if not item.enemies.has(pick.enemy):
			item.enemies.append(pick.enemy)
		if pick.intent != null:
			item.intents.append(pick.intent.id)
			pick.intent.claimed_by = item.id
	_pay(h, skill_id)
	queue.append(item)
	return item


## Queues an attack. With no intent given, it picks the most useful thing to strike.
## Multi-target attacks fill their other targets automatically here. The screen uses queue_picks() instead.
func queue_attack(h: CombatUnit, skill_id: String, enemy: CombatUnit, intent: Intent = null) -> Dictionary:
	if why_not(h, skill_id) != "" or not SkillDB.is_attack(skill_id) or not can_target(h, skill_id, enemy):
		return {}
	var skill := SkillDB.get_skill(skill_id)
	var item := {"id": _new_id(), "hero": h, "skill": skill_id, "enemy": enemy, "intents": [], "enemies": [enemy], "openings": []}
	if intent != null and (not intent.live or intent.claimed_by >= 0 or intent.enemy != enemy):
		intent = null
	if skill.has("clashes"):
		for n in _clash_order(h, enemy, intent):
			if item.intents.size() < int(skill.clashes):
				item.intents.append(n.id)
	elif skill.has("enemies"):
		for step in range(1, enemies.size()):
			var other := enemies[(enemy.index + step) % enemies.size()]
			if other.alive() and item.enemies.size() < int(skill.enemies):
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
	_pay(h, skill_id)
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
	h.ap += int(SkillDB.get_skill(item.skill).cost)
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
func forecast(h: CombatUnit, skill_id: String, enemy: CombatUnit, intent: Intent = null) -> Dictionary:
	var wide := SkillDB.get_skill(skill_id).has("clashes") or SkillDB.get_skill(skill_id).has("enemies")
	var opening := intent == null and not wide and free_openings(enemy) > 0
	if intent == null and not opening:
		intent = _default_intent(h, enemy)
	var unguarded := opening or enemy.stun != CombatUnit.STUN_NONE or live_intents(enemy).is_empty()
	var attack := _attack_profile(h, skill_id, enemy)
	var result := {
		"damage": _damage(attack.raw, h, enemy, attack.extra, unguarded, false),
		"hit": _hit_chance(h, enemy), "crit": _crit_chance(h, enemy), "unguarded": unguarded, "opening": opening,
		"double": unguarded and h.speed() >= DOUBLE_SPEED * enemy.speed(),
		"first": h.speed() >= enemy.speed(), "reply": 0, "reply_hit": 0,
	}
	if not unguarded:
		if intent == null:
			intent = live_intents(enemy)[0]
		result.reply = _damage(enemy.stat("power") * intent.share(), enemy, h, 0.0, false, false)
		result.reply_hit = _hit_chance(enemy, h)
	return result


## Damage a declared attack would do to this hero, for the numbers on the screen.
func incoming_damage(n: Intent, h: CombatUnit, unguarded := true) -> int:
	return _damage(n.enemy.stat("power") * n.share(), n.enemy, h, 0.0, unguarded, false)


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
	var bleed: int = h.stacks.bleed
	for item in queue:
		if item.hero == h:
			total += bleed
			bleed = _bleed_left(bleed)
	return total + int(h.stacks.poison)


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
		if u.alive() and u.stacks.poison > 0:
			_pure_damage(u, u.stacks.poison, "Poison")
		_halve(u, DEBUFFS)


func _pure_damage(u: CombatUnit, amount: int, label: String) -> void:
	u.hp = maxi(0, u.hp - amount)
	_event("damage", {"dst": u, "amount": amount, "label": label})
	_check_death(u)


## Call after each action a unit takes in combat.
func _trigger_bleed(u: CombatUnit) -> void:
	if not u.alive() or u.stacks.bleed <= 0:
		return
	var damage: int = u.stacks.bleed
	u.stacks.bleed = _bleed_left(damage)
	_pure_damage(u, damage, "Bleed")


func _bleed_left(stacks: int) -> int:
	return floori(stacks * BLEED_KEPT)


func _resolve_item(item: Dictionary) -> void:
	var h: CombatUnit = item.hero
	var skill := SkillDB.get_skill(item.skill)
	if not h.can_act():
		if h.alive():
			_event("note", {"dst": h, "text": "%s lost" % skill.name})
		return
	_event("attack", {"src": h, "dst": item.enemy, "text": skill.name})
	var multi := skill.has("clashes") or skill.has("enemies")
	var swung := false
	if skill.has("clashes"):
		for id: int in item.intents:
			var n := intent_by_id(id)
			if n.live and h.can_act():
				if _fight(h, n.enemy, _attack_profile(h, item.skill, n.enemy), n, false, multi):
					swung = true
		if swung:
			_trigger_bleed(h)
		return
	var struck := false
	for e: CombatUnit in item.enemies:
		if not e.alive() or not h.can_act():
			continue
		struck = true
		var n: Intent = null
		for id: int in item.intents:
			var option := intent_by_id(id)
			if option.enemy == e and option.live:
				n = option
		var attack := _attack_profile(h, item.skill, e)
		# A hero stunned or beaten before their blow lands doesn't use up or apply anything.
		if not _fight(h, e, attack, n, item.openings.has(e), multi):
			continue
		swung = true
		if skill.has("per_warning"):
			e.warnings = 0
		if skill.has("warning") and e.alive():
			e.warnings = mini(MAX_WARNINGS, e.warnings + int(skill.warning))
			_event("note", {"dst": e, "text": "Warning %d/%d" % [e.warnings, MAX_WARNINGS]})
		if item.skill == "ban_hammer" and not e.alive():
			for other in living(enemies):
				other.warnings = mini(MAX_WARNINGS, other.warnings + 1)
				_event("note", {"dst": other, "text": "Warning %d/%d" % [other.warnings, MAX_WARNINGS]})
	if skill.get("uses_pent_up", false) and swung:
		h.stacks.pent_up = 0
	if multi and swung:
		_trigger_bleed(h)
	if not struck:
		_event("note", {"dst": h, "text": "No target left"})


func _attack_profile(h: CombatUnit, skill_id: String, enemy: CombatUnit) -> Dictionary:
	var skill := SkillDB.get_skill(skill_id)
	var raw := 0.0
	for key in Roster.STATS:
		raw += h.stat(key) * float(skill.get(key, 0.0))
	raw += h.stat("power") * float(skill.get("per_warning", 0.0)) * enemy.warnings
	if skill.get("uses_pent_up", false):
		raw += h.stacks.pent_up
	return {"raw": raw, "extra": 0.0, "drain": float(skill.drain), "crush": skill.get("crush", false), "breaker": false,
		"bleed": floori(h.stat("skill") * float(skill.get("bleed", 0.0)))}


func _enemy_profile(n: Intent) -> Dictionary:
	return {"raw": n.enemy.stat("power") * n.share(), "extra": 0.0, "drain": n.drain(), "crush": false, "breaker": n.type == "breaker"}


func _basic_profile(u: CombatUnit) -> Dictionary:
	return {"raw": float(u.stat("power")), "extra": 0.0, "drain": 25.0, "crush": false, "breaker": false}


## A hero's attack on an enemy: into an Opening, a clash, or a free hit on an unguarded enemy.
## Returns false if the enemy struck first and the hero never got to attack.
## With multi, the caller triggers the hero's Bleed once after every target.
func _fight(h: CombatUnit, e: CombatUnit, attack: Dictionary, n: Intent, opening: bool, multi: bool) -> bool:
	if opening and e.openings > 0:
		e.openings -= 1
		_event("note", {"dst": e, "text": "Opening!"})
		_hit(h, e, attack, true, false)
		if e.alive():
			for ally in living(heroes):
				if ally.class_id == "lurker":
					_add_stack(ally, e, "poison", 5)
					break
		if not multi:
			_trigger_bleed(h)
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
		_hit(h, e, attack, true, true)
		if not multi:
			_trigger_bleed(h)
		_try_double(h, e, true)
		return true
	n.live = false
	if not n.targets.has(h):
		n.targets[0] = h
	_event("clash", {"src": h, "dst": e})
	if h.speed() >= e.speed():
		_hit(h, e, attack, false, true)
		if not multi:
			_trigger_bleed(h)
		if e.can_act():
			_enemy_strikes(n, h)
	else:
		_enemy_strikes(n, h)
		if not h.can_act() or not e.alive():
			return false
		_hit(h, e, attack, false, true)
		if not multi:
			_trigger_bleed(h)
	return true


func _unmatched(n: Intent) -> void:
	n.live = false
	if not n.enemy.can_act():
		return
	_event("attack", {"src": n.enemy, "dst": n.targets[0], "text": Intent.TYPES[n.type].name})
	_enemy_strikes(n, null)
	if n.targets.size() == 1:
		_try_double(n.enemy, n.targets[0], true)


func _enemy_strikes(n: Intent, matched_by: CombatUnit) -> void:
	var swung := false
	for t in n.targets:
		if t.alive() and n.enemy.can_act():
			swung = true
			_hit(n.enemy, t, _enemy_profile(n), t != matched_by, true)
	if swung:
		_trigger_bleed(n.enemy)


func _try_double(a: CombatUnit, d: CombatUnit, can_counter: bool) -> void:
	if a.can_act() and d.alive() and a.speed() >= DOUBLE_SPEED * d.speed():
		_event("note", {"dst": a, "text": "Double!"})
		_hit(a, d, _basic_profile(a), true, can_counter)
		_trigger_bleed(a)


func _hit_chance(a: CombatUnit, d: CombatUnit) -> int:
	return clampi(a.chance("accuracy") - d.chance("dodge"), 0, 100)


func _crit_chance(a: CombatUnit, d: CombatUnit) -> int:
	return clampi(a.chance("crit") - d.chance("crit_avoid"), 0, 100)


## Bonuses add together, then Weaken and Fortify reduce the total.
func _damage(raw: float, a: CombatUnit, d: CombatUnit, extra: float, unguarded: bool, crit: bool) -> int:
	var bonus := 1.0 + a.power_bonus() + extra
	if unguarded:
		bonus += UNGUARDED_BONUS
	if crit:
		bonus += a.crit_damage() - 1.0
	return maxi(1, roundi(raw * bonus * a.damage_dealt_mult() * d.damage_taken_mult()))


func _hit(a: CombatUnit, d: CombatUnit, attack: Dictionary, unguarded: bool, can_counter: bool, is_counter := false) -> void:
	if not d.alive() or not a.alive():
		return
	if not _roll(_hit_chance(a, d)):
		_event("dodge", {"src": a, "dst": d})
		if can_counter and d.class_id == "troll":
			_try_counter(d, a)
		return
	var crit := _roll(_crit_chance(a, d))
	if is_counter and a.got_em:
		crit = true
		a.got_em = false
	var damage := _damage(attack.raw, a, d, attack.extra, unguarded, crit)
	var drain: float = attack.drain
	if attack.breaker and unguarded:
		drain *= BREAKER_UNGUARDED
	var blocked := _roll(d.chance("block"))
	if blocked:
		damage = maxi(1, roundi(damage * 0.5))
		drain *= 0.5
	var absorbed := mini(d.shield, damage)
	var through := damage - absorbed
	if attack.crush:
		through = maxi(through, floori(damage / 2.0))
	d.shield -= absorbed
	d.hp = maxi(0, d.hp - through)
	var share := float(through) / damage
	if attack.breaker:
		share = maxf(share, BREAKER_THROUGH_SHIELD)
	if d.stun == CombatUnit.STUN_NONE:
		d.stamina = maxf(0.0, d.stamina - drain * share)
	_event("hit", {"src": a, "dst": d, "amount": through, "absorbed": absorbed, "crit": crit, "blocked": blocked,
		"counter": is_counter, "unguarded": unguarded})
	if through == 0 and d.class_id == "shut_in":
		_add_stack(d, d, "fortify", 3)
	_check_death(d)
	if not d.alive():
		return
	if d.stamina <= 0.0 and d.stun == CombatUnit.STUN_NONE:
		d.stun = CombatUnit.STUN_NOW
		_cancel_intents(d)
		_event("stun", {"dst": d, "text": "STUNNED!"})
	if int(attack.get("bleed", 0)) > 0 and _effect_lands(a, d):
		_add_stack(a, d, "bleed", attack.bleed)
	if can_counter:
		_try_counter(d, a)


## A counter is a normal attack, and can't be countered itself.
func _try_counter(d: CombatUnit, a: CombatUnit) -> void:
	if not d.can_act() or not a.alive() or not _roll(d.chance("counter")):
		return
	var attack := _basic_profile(d)
	attack.extra = d.counter_damage() - 1.0
	_event("note", {"dst": d, "text": "Counter!"})
	_hit(d, a, attack, false, false, true)
	_trigger_bleed(d)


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

func _add_stack(src: CombatUnit, dst: CombatUnit, key: String, amount: int) -> void:
	if amount <= 0:
		return
	dst.stacks[key] += amount
	_event("stack", {"src": src, "dst": dst, "text": "+%d %s" % [amount, SkillDB.STACK_NAMES[key]], "stack": key})


func effect_chance(a: CombatUnit, d: CombatUnit) -> int:
	return clampi(a.chance("effect_chance") - d.chance("effect_resist"), 0, 100)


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
	var result := _events
	_events = []
	return result
