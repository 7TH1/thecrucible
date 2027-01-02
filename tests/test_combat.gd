extends SceneTree
## Rule checks and automatic fights. Run with:
##   godot --headless --path . -s tests/test_combat.gd
## Add "-- report" to print win rates for a simple automatic player.

static var WARN := Database.skill("SH002")
static var BAN_HAMMER := Database.skill("SH003")
static var PURGE := Database.skill("SH004")
static var CLOSE_THE_DOOR := Database.skill("SH008")
static var OUTBURST := Database.skill("SH013")
static var BAIT := Database.skill("SH014")
static var FLAME_WAR := Database.skill("SH020")
static var CHEAP_SHOT := Database.skill("SH018")
static var CALL_OUT := Database.skill("SH023")
static var LEFT_ON_READ := Database.skill("SH024")
static var SHADOWBAN := Database.skill("SH025")
static var MAIN_EVENT := Database.skill("SH031")
static var NORMAL_ATTACK := Database.skill("SH001")
const POWER_UP := "ST001"
const POISON := "ST003"
const FORTIFY := "ST004"
const SMUG := "ST005"
const PENT_UP := "ST008"
const BLEED := "ST009"
const WEAKEN := "ST002"
const WARNING := "ST010"
static var STRIKE := Database.skill("SE002")
static var AREA := Database.skill("SE004")

var _checks := 0
var _failures := 0


func _init() -> void:
	_test_stats()
	_test_clash_and_unguarded()
	_test_shields_and_damage_types()
	_test_lock_and_opening()
	_test_stun()
	_test_turn_flow()
	_test_bleed()
	_test_queue_costs()
	_test_class_skills()
	_test_bait_and_multi_clash()
	_test_picked_targets()
	_test_struck_first()
	_test_shared_targets()
	_test_every_skill_runs()
	_test_dummies()
	_test_lock_cooldown()
	_test_move_lists()
	_test_hit_count()
	_test_boosts()
	_test_gear()
	_test_full_fights()
	if "report" in OS.get_cmdline_user_args():
		_report()
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAILED: ", what)


func equal(got: Variant, wanted: Variant, what: String) -> void:
	check(got == wanted, "%s: got %s, wanted %s" % [what, got, wanted])


func _hero(character: String, job: String, level: int) -> CombatUnit:
	return Roster.make_hero(Database.find(character) as CharacterData, Database.find(job) as ClassData, level)


func _enemy(id: String, level: int, difficulty: String) -> CombatUnit:
	return Roster.make_enemy(Database.find(id) as EnemyData, level, difficulty)


## An attack with made-up numbers, for calling Battle._attack() directly.
func _blow(raw: float, drain: int, changes := {}) -> Dictionary:
	var skill := SkillData.new()
	skill.stamina_drain = drain
	for key: String in changes:
		skill.set(key, changes[key])
	return {"skill": skill, "raw": raw, "extra": 0.0}


## A battle with no luck in it: nothing dodges, blocks, counters or crits, and enemies don't cast.
func _plain(classes: Array, enemy_ids: Array, level := 10) -> Battle:
	var heroes: Array[CombatUnit] = []
	var chars := ["CH001", "CH002", "CH003", "CH004", "CH005"]
	for i in classes.size():
		heroes.append(_hero(chars[i], classes[i], level))
	var enemies: Array[CombatUnit] = []
	for id: String in enemy_ids:
		enemies.append(_enemy(id, level, "Normal"))
	var b := Battle.new()
	b.setup(heroes, enemies, 7)
	for u: CombatUnit in heroes + enemies:
		for key: Stats.Special in [Stats.Special.DODGE, Stats.Special.BLOCK, Stats.Special.COUNTER, Stats.Special.CRIT, Stats.Special.EFFECT_RESIST]:
			u.special[key] = 0
		u.passives.assign(u.passives.filter(func(p: PassiveData) -> bool: return p.conversions.is_empty()))
		u.cast_wait = 99
	for e in enemies:
		e.hp = 1000
		e.max_hp = 1000
	b.begin_round()
	return b


func _declare(b: Battle, enemy: int, skill: SkillData, hero: int) -> Intent:
	var n := Intent.new()
	n.id = b._new_id()
	n.enemy = b.enemies[enemy]
	n.skill = skill
	n.move = EnemyMove.new()
	n.round_declared = b.round_number
	n.targets.append(b.heroes[hero])
	b.intents.append(n)
	return n


func _finish(b: Battle) -> void:
	b.end_turn()
	while b.has_steps():
		b.resolve_step()


func _test_stats() -> void:
	var dez := _hero("CH001", "CB001", 20)
	equal([dez.max_hp, dez.stat(Stats.Primary.POWER), dez.stat(Stats.Primary.WILL), dez.stat(Stats.Primary.PERCEPTION), dez.stat(Stats.Primary.SPEED), dez.stat(Stats.Primary.SKILL)],
		[137, 43, 33, 19, 18, 27], "Dez at level 20 matches the design doc")
	var kit := _hero("CH003", "CB003", 20)
	equal([kit.max_hp, kit.stat(Stats.Primary.POWER), kit.stat(Stats.Primary.SPEED), kit.stat(Stats.Primary.SKILL)], [108, 24, 43, 32], "Kit at level 20")
	equal(kit.chance(Stats.Special.COUNTER), 25, "A Troll starts with 25% Counter")
	kit.stacks[SMUG] = 100
	equal(kit.chance(Stats.Special.COUNTER), 75, "Counter stops at 75%")
	var best_stats := {}
	for c: CharacterData in Database.list("CH"):
		var id := c.name
		var points := c.stats.values().map(func(x: int) -> int: return x - 10)
		equal(points.reduce(func(a, x): return a + x), 13, id + " has 13 points on top of 10 each")
		equal([points.max(), points.count(5)], [5, 1], id + " has +5 in one stat")
		check(points.min() == 1, id + " has +1 in another stat, and none lower")
		best_stats[points.find(5)] = true
		# With no class bonuses, everyone starts with the same special stats, and never grows.
		var first := _hero(c.id, "CB006", 1)
		var last := _hero(c.id, "CB006", 20)
		equal([last.max_hp, last.stats], [first.max_hp, first.stats], id + " doesn't grow as an Outcast")
		equal(first.skills, [NORMAL_ATTACK] as Array[SkillData], "An Outcast only has the normal attack")
		equal([Stats.Special.DODGE, Stats.Special.BLOCK, Stats.Special.COUNTER, Stats.Special.CRIT].map(first.chance), [5, 5, 5, 5], id + " has 5% in each roll")
		equal([first.crit_damage(), first.counter_damage()], [1.1, 1.1], id + "'s crits and counters deal 110%")
	equal(best_stats.size(), Stats.Primary.size(), "There is one archetype for each primary stat")


func _test_clash_and_unguarded() -> void:
	var b := _plain(["CB001", "CB002"], ["EN001"])
	b.intents.clear()
	var n := _declare(b, 0, STRIKE, 1)
	var dez := b.heroes[0]
	var wren := b.heroes[1]
	var e := b.enemies[0]
	b.queue_attack(dez, NORMAL_ATTACK, e)
	equal(n.claimed_by, b.queue[0].id, "An attack claims the enemy's declared attack")
	_finish(b)
	equal(wren.hp, wren.max_hp, "Matching pulls the attack off the ally")
	equal(dez.hp, dez.max_hp - e.stat(Stats.Primary.POWER), "The matching hero takes a guarded hit")
	equal(e.hp, 1000 - dez.stat(Stats.Primary.POWER), "A clash deals normal damage to the enemy")
	# Nothing declared: the enemy is unguarded.
	b = _plain(["CB001"], ["EN001"])
	b.intents.clear()
	b.queue_attack(b.heroes[0], NORMAL_ATTACK, b.enemies[0])
	_finish(b)
	equal(b.enemies[0].hp, 1000 - roundi(b.heroes[0].stat(Stats.Primary.POWER) * 1.5), "Unguarded enemies take 50% more")
	# Fast heroes double, and only against unguarded enemies.
	b = _plain(["CB003"], ["EN001"])
	b.intents.clear()
	b.heroes[0].stats[Stats.Primary.SPEED] = 100
	b.queue_attack(b.heroes[0], NORMAL_ATTACK, b.enemies[0])
	_finish(b)
	equal(b.enemies[0].hp, 1000 - 2 * roundi(b.heroes[0].stat(Stats.Primary.POWER) * 1.5), "A much faster hero doubles")
	# Unmatched attacks land after the queue, with the unguarded bonus.
	b = _plain(["CB001"], ["EN001"])
	b.intents.clear()
	b.enemies[0].stats[Stats.Primary.SPEED] = 10
	_declare(b, 0, STRIKE, 0)
	_finish(b)
	equal(b.heroes[0].hp, b.heroes[0].max_hp - roundi(b.enemies[0].stat(Stats.Primary.POWER) * 1.5), "Unmatched attacks hit harder")


func _test_shields_and_damage_types() -> void:
	var b := _plain(["CB001"], ["EN001"])
	var a := b.heroes[0]
	var d := b.enemies[0]
	d.shield = 30
	b._attack(a, d, _blow(40.0, 0), false, false)
	equal([d.shield, d.hp], [0, 990], "Normal damage: only the overflow reaches health")
	d.shield = 30
	b._attack(a, d, _blow(40.0, 0, {"damage_type": SkillData.DamageType.CRUSH}), false, false)
	equal([d.shield, d.hp], [0, 970], "Crush: half the hit reaches health")
	d.shield = 100
	d.stamina = 100
	b._attack(a, d, _blow(10.0, 25), false, false)
	equal(d.stamina, 100.0, "A full shield protects Stamina")
	b._attack(a, d, _blow(10.0, 70, {"drain_through_shield": 50}), false, false)
	equal(d.stamina, 65.0, "Half a Breaker gets through a full shield")
	a.stacks["ST043"] = 30
	equal(b._damage(10.0, a, d, 0.0, false, false), 13, "Damage Up adds 1% per stack")
	a.stacks["ST043"] = 300
	equal(b._damage(10.0, a, d, 0.0, false, false), 20, "Damage Up stops at +100%")
	a.stacks.erase("ST043")
	a.stacks["ST044"] = 99
	a.stacks[WEAKEN] = 99
	equal(b._damage(10.0, a, d, 0.0, false, false), 5, "Damage Down and Weaken stop at -50% together")
	a.stacks.clear()
	var power: int = a.stats[Stats.Primary.POWER]
	a.stacks[POWER_UP] = 7
	equal(b._attack_profile(a, NORMAL_ATTACK, d).raw, power + 7.0, "Power Up adds flat Power")
	a.stacks[POWER_UP] = 300
	equal(a.stat(Stats.Primary.POWER), power * 2, "Power Up at most doubles Power")
	a.stacks["ST013"] = 1
	equal(a.stat(Stats.Primary.POWER), power * 3, "Main Event raises the cap to three times Power")
	a.stacks.clear()
	equal(b._damage(10.0, a, d, 0.0, true, true), 16, "Crit and unguarded bonuses add together")


func _test_lock_and_opening() -> void:
	var b := _plain(["CB001", "CB004"], ["EB001"])
	b.intents.clear()
	for i in 3:
		_declare(b, 0, STRIKE, 0)
	var e := b.enemies[0]
	b.use_instant(b.heroes[1], SHADOWBAN, e)
	equal([b.live_intents().size(), e.openings], [2, 1], "Lock cancels one attack and leaves an Opening")
	var item := b.queue_attack(b.heroes[0], NORMAL_ATTACK, e)
	check(item.openings == [e], "An attack goes for the Opening first")
	b.end_turn()
	b.resolve_step()
	equal(e.hp, 1000 - roundi(b.heroes[0].stat(Stats.Primary.POWER) * 1.5), "An Opening counts as unguarded")
	equal(b.heroes[0].hp, b.heroes[0].max_hp, "An Opening draws no reply")
	equal(e.count(POISON), 5, "Paper Trail adds 5 Poison")
	b = _plain(["CB001", "CB004"], ["EB001"])
	var target := b.live_intents()[1]
	item = b.queue_attack(b.heroes[0], NORMAL_ATTACK, b.enemies[0], target)
	b.use_instant(b.heroes[1], LEFT_ON_READ, b.enemies[0], target)
	check(item.openings == [b.enemies[0]] and item.intents.is_empty(), "Locking a matched attack turns the match into an Opening strike")


func _test_stun() -> void:
	var b := _plain(["CB001"], ["EN001"])
	var e := b.enemies[0]
	e.stamina = 10
	b._attack(b.heroes[0], e, _blow(5.0, 25), false, false)
	equal(e.stun, CombatUnit.STUN_NOW, "Zero Stamina stuns")
	check(b.live_intents().is_empty(), "A stun cancels declared attacks")
	b.begin_round()
	equal(e.stun, CombatUnit.STUN_TURN, "A stunned unit misses its next turn")
	check(b.live_intents().is_empty(), "A stunned enemy declares nothing")
	b.begin_round()
	equal([e.stun, e.stamina], [CombatUnit.STUN_NONE, 60.0], "Then it recovers with full Stamina")


func _test_turn_flow() -> void:
	var b := _plain(["CB001"], ["EN001"])
	var e := b.enemies[0]
	e.stacks[POISON] = 15
	e.shield = 9
	e.stamina = 20
	e.stacks[WARNING] = 2
	b.heroes[0].stacks[POWER_UP] = 20
	b.heroes[0].stacks["ST013"] = 1
	b.intents.clear()
	e.stun = CombatUnit.STUN_TURN
	_finish(b)
	equal([e.hp, e.count(POISON), e.shield], [985, 7, 9], "End of combat: poison hurts a stunned enemy through its shield, then halves")
	equal(b.heroes[0].count(POWER_UP), 20, "Buffs last through combat")
	e.stun = CombatUnit.STUN_NONE
	b.begin_round()
	equal([e.hp, e.count(POISON), e.shield, e.stamina, e.count(WARNING)], [985, 7, 4, 30.0, 2],
		"Turn start: shields halve, Stamina returns, poison waits, Warnings stay")
	equal(b.heroes[0].count(POWER_UP), 0, "Main Event burns out all Power Up")
	# An enemy's debuff keeps its full value through the combat after it was cast.
	b = _plain(["CB001"], ["EN004"])
	var h := b.heroes[0]
	h.stacks[FORTIFY] = 10
	b.enemies[0].stacks[FORTIFY] = 10
	b.enemies[0].cast_wait = 0
	var events := b.begin_round()
	var debuffs: int = h.count(WEAKEN) + h.count(POISON)
	equal(debuffs, floori(b.enemies[0].stat(Stats.Primary.SKILL) / 2.0), "A fresh debuff isn't halved when the player's turn starts")
	equal([h.count(FORTIFY), b.enemies[0].count(FORTIFY)], [5, 5], "Both sides' buffs halve at their own turn start")
	var order := events.filter(func(ev: Dictionary) -> bool: return ev.type in ["phase", "stack"])
	equal(order.map(func(ev: Dictionary) -> String: return ev.text if ev.type == "phase" else "cast"),
		["Enemy turn", "cast", "Your turn"], "Enemies cast between their turn start and the player's")
	b.intents.clear()
	_finish(b)
	equal(h.count(WEAKEN) + h.count(POISON), floori(debuffs / 2.0), "Debuffs halve at the end of combat")


func _bleeds(events: Array[Dictionary], u: CombatUnit) -> Array:
	return events.filter(func(ev: Dictionary) -> bool: return ev.get("label") == "Bleed" and ev.dst == u) \
		.map(func(ev: Dictionary) -> int: return ev.amount)


func _all_steps(b: Battle) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	b.end_turn()
	while b.has_steps():
		events.append_array(b.resolve_step())
	return events


func _test_bleed() -> void:
	# Commander's example: 10 Bleed, a hit adds more, the enemy replies, then the total triggers.
	var b := _plain(["CB003"], ["EN001"])
	b.intents.clear()
	var h := b.heroes[0]
	var e := b.enemies[0]
	h.stats[Stats.Primary.SPEED] = 25
	e.stacks[BLEED] = 10
	e.shield = 500
	var total := 10 + floori(h.stat(Stats.Primary.SKILL) * 0.75)
	_declare(b, 0, STRIKE, 0)
	b.queue_attack(h, CHEAP_SHOT, e)
	var events := _all_steps(b)
	equal(_bleeds(events, e), [total], "New Bleed is added before the reply triggers it")
	equal([e.hp, e.count(BLEED)], [1000 - total, floori(total * 0.75)], "Bleed ignores shield and loses 25%")
	b.begin_round()
	equal(e.count(BLEED), floori(total * 0.75), "Bleed doesn't fade between rounds")
	# One enemy, several attacks: once each. An area attack counts once.
	b = _plain(["CB001", "CB003", "CB002"], ["EB001"])
	b.intents.clear()
	e = b.enemies[0]
	e.stats[Stats.Primary.SPEED] = 1
	e.stacks[BLEED] = 20
	for hero in b.heroes:
		hero.hp = 9999
	_declare(b, 0, STRIKE, 0)
	_declare(b, 0, AREA, 0).targets.assign(b.heroes)
	equal(_bleeds(_all_steps(b), e), [20, 15], "Each attack triggers Bleed, an area attack only once")
	# A multi-target hero attack is one action, and so are doubles and counters.
	b = _plain(["CB001"], ["EN001", "EN001", "EN001"])
	b.intents.clear()
	h = b.heroes[0]
	h.stacks[BLEED] = 8
	b.queue_attack(h, PURGE, b.enemies[0])
	equal(b.expected_pure_damage(h), 8, "The forecast counts Bleed from queued attacks")
	equal(_bleeds(_all_steps(b), h), [8], "Purge triggers Bleed once")
	for opening: bool in [true, false]:
		b = _plain(["CB003"], ["EN001"])
		b.intents.clear()
		h = b.heroes[0]
		h.stats[Stats.Primary.SPEED] = 100
		h.stacks[BLEED] = 8
		b.enemies[0].openings = int(opening)
		b.queue_attack(h, NORMAL_ATTACK, b.enemies[0])
		equal(_bleeds(_all_steps(b), h), [8, 6], "A double hit triggers Bleed again, opening: %s" % opening)
	b = _plain(["CB003"], ["EN001", "EN001"])
	b.intents.clear()
	h = b.heroes[0]
	h.stacks[BLEED] = 8
	_declare(b, 0, STRIKE, 0)
	_declare(b, 1, STRIKE, 0)
	b.queue_attack(h, FLAME_WAR, b.enemies[0])
	equal(_bleeds(_all_steps(b), h), [8], "Flame War triggers Bleed once")
	b = _plain(["CB003"], ["EN001"])
	h = b.heroes[0]
	h.stacks[BLEED] = 8
	h.special[Stats.Special.COUNTER] = 75
	var counters := 0
	for attempt in 50:
		if counters == 0:
			b._try_counter(h, b.enemies[0])
			counters = b._take_events().filter(func(ev: Dictionary) -> bool: return ev.get("text") == "Counter!").size()
	equal([counters, h.count(BLEED)], [1, 6], "A counter triggers Bleed once")
	# Bleeding out stops what comes next.
	b = _plain(["CB001"], ["EN001"])
	b.intents.clear()
	h = b.heroes[0]
	e = b.enemies[0]
	e.stats[Stats.Primary.SPEED] = 99
	e.hp = 5
	e.stacks[BLEED] = 5
	_declare(b, 0, STRIKE, 0)
	b.queue_attack(h, NORMAL_ATTACK, e)
	_all_steps(b)
	equal(b.outcome(), Battle.WON, "An enemy can bleed out after striking first")


func _test_queue_costs() -> void:
	var b := _plain(["CB001"], ["EB001"])
	var h := b.heroes[0]
	var e := b.enemies[0]
	var item := b.queue_attack(h, BAN_HAMMER, e)
	equal(h.ap, 2, "Ban Hammer costs 3")
	check(b.why_not(h, BAN_HAMMER) != "", "Skills work once per turn")
	b.unqueue(item.id)
	equal([h.ap, b.why_not(h, BAN_HAMMER)], [5, ""], "Removing an attack refunds it")
	b.queue_attack(h, NORMAL_ATTACK, e)
	b.queue_attack(h, NORMAL_ATTACK, e)
	equal([b.queue.size(), h.ap], [2, 1], "Normal attacks repeat")
	check(b.queue_attack(h, NORMAL_ATTACK, e).is_empty(), "No attack without enough points")
	b.unqueue(b.queue[0].id)
	b.unqueue(b.queue[0].id)
	b.queue_attack(h, BAN_HAMMER, e)
	h.max_hp = 9999
	h.hp = 9999
	h.max_stamina = 9999
	h.stamina = 9999
	_finish(b)
	b.begin_round()
	check(b.why_not(h, BAN_HAMMER) != "", "Ban Hammer rests a turn")
	b.begin_round()
	equal(b.why_not(h, BAN_HAMMER), "", "Ban Hammer returns every other turn")


func _test_class_skills() -> void:
	var b := _plain(["CB002", "CB001"], ["EN001", "EN001"])
	var wren := b.heroes[0]
	b.intents.clear()
	b.use_instant(wren, CLOSE_THE_DOOR, wren)
	equal([wren.shield, wren.count(PENT_UP)], [wren.stat(Stats.Primary.WILL), wren.stat(Stats.Primary.WILL)], "Close the Door shields and fills Pent Up")
	b.queue_attack(wren, OUTBURST, b.enemies[0])
	_finish(b)
	equal(b.enemies[0].hp, 1000 - roundi((wren.stat(Stats.Primary.POWER) + wren.stat(Stats.Primary.WILL)) * 1.5), "Outburst adds Pent Up")
	equal([wren.count(PENT_UP), wren.shield], [0, wren.stat(Stats.Primary.WILL)], "Outburst spends Pent Up and keeps the shield")
	b = _plain(["CB001"], ["EN001", "EN001"])
	b.intents.clear()
	b.enemies[0].stacks[WARNING] = 3
	b.enemies[0].hp = 5
	b.queue_attack(b.heroes[0], BAN_HAMMER, b.enemies[0])
	_finish(b)
	check(not b.enemies[0].alive(), "Ban Hammer lands")
	equal(b.enemies[1].count(WARNING), 1, "Made an Example warns the others")
	b = _plain(["CB004", "CB005"], ["EN001"])
	b.enemies[0].stacks[POISON] = 20
	b.use_instant(b.heroes[0], CALL_OUT, b.enemies[0])
	equal([b.enemies[0].hp, b.enemies[0].count(POISON)], [950, 0], "Call Out deals 2.5 times the poison")
	b.heroes[0].stacks[POWER_UP] = 10
	b.use_instant(b.heroes[1], MAIN_EVENT, null)
	equal(b.heroes[0].count(POWER_UP), 20, "Main Event doubles Power Up")


func _test_bait_and_multi_clash() -> void:
	var b := _plain(["CB003", "CB001"], ["EN001", "EN001", "EN001"])
	b.intents.clear()
	var kit := b.heroes[0]
	var first := _declare(b, 0, STRIKE, 1)
	_declare(b, 1, STRIKE, 1)
	_declare(b, 2, STRIKE, 1)
	b.use_instant(kit, BAIT, b.enemies[0], first)
	equal(first.targets[0], kit, "Bait pulls the attack")
	kit.used_this_turn.clear()
	b.queue_attack(kit, FLAME_WAR, b.enemies[0])
	equal(b.queue[0].intents.size(), 3, "Flame War claims three attacks")
	b.end_turn()
	b.resolve_step()
	check(b.live_intents().is_empty(), "Flame War clashes with all three")
	equal(b.heroes[1].hp, b.heroes[1].max_hp, "Nobody else gets hit")


func _test_picked_targets() -> void:
	var b := _plain(["CB001", "CB003"], ["EN001", "EN001", "EN001", "EN001", "EN001"])
	b.intents.clear()
	var last := _declare(b, 4, STRIKE, 1)
	var dez := b.heroes[0]
	var picks: Array[Dictionary] = []
	for i: int in [4, 1]:
		picks.append(b.make_pick(dez, PURGE, b.enemies[i], null, picks))
	check(b.make_pick(dez, PURGE, b.enemies[4], null, picks).is_empty(), "Purge can't pick an enemy twice")
	b.queue_picks(dez, PURGE, picks)
	equal([dez.ap, last.claimed_by], [2, b.queue[0].id], "Picked targets cost once and match the enemy's attack")
	_finish(b)
	equal(b.enemies.map(func(e: CombatUnit) -> int: return e.count(WARNING)), [0, 1, 0, 0, 1], "Purge hits only the picked enemies")
	b = _plain(["CB003", "CB001"], ["EN001", "EB001"])
	b.intents.clear()
	var kit := b.heroes[0]
	var skipped := _declare(b, 0, STRIKE, 1)
	var first := _declare(b, 1, STRIKE, 1)
	_declare(b, 1, STRIKE, 1)
	equal(b.max_picks(FLAME_WAR), 3, "Flame War offers three picks")
	picks.clear()
	picks.append(b.make_pick(kit, FLAME_WAR, b.enemies[1], first, picks))
	picks.append(b.make_pick(kit, FLAME_WAR, b.enemies[1], null, picks))
	check(b.make_pick(kit, FLAME_WAR, b.enemies[1], null, picks).is_empty(), "Flame War runs out of attacks to pick")
	b.queue_picks(kit, FLAME_WAR, picks)
	b.end_turn()
	b.resolve_step()
	equal(b.live_intents(), [skipped] as Array[Intent], "Flame War leaves the attack that wasn't picked")


## A hero stunned before their blow lands keeps what the attack would have spent, and applies nothing.
func _test_struck_first() -> void:
	for skill: SkillData in [BAN_HAMMER, WARN, OUTBURST]:
		var b := _plain(["CB002" if skill == OUTBURST else "CB001"], ["EN001"])
		b.intents.clear()
		var h := b.heroes[0]
		var e := b.enemies[0]
		e.stats[Stats.Primary.SPEED] = 99
		e.stacks[WARNING] = 2
		h.stamina = 1
		h.stacks[PENT_UP] = 30
		_declare(b, 0, STRIKE, 0)
		b.queue_attack(h, skill, e)
		b.end_turn()
		b.resolve_step()
		equal([e.hp, e.count(WARNING), h.count(PENT_UP)], [1000, 2, 30], skill.name + " does nothing if the hero is stunned first")


func _test_shared_targets() -> void:
	var b := _plain(["CB001", "CB004"], ["EN001", "EN001"])
	b.intents.clear()
	_declare(b, 0, STRIKE, 0)
	_declare(b, 1, STRIKE, 0)
	var picks: Array[Dictionary] = []
	for e in b.enemies:
		picks.append(b.make_pick(b.heroes[0], PURGE, e, null, picks))
	b.queue_picks(b.heroes[0], PURGE, picks)
	b.use_instant(b.heroes[1], LEFT_ON_READ, b.enemies[1])
	equal([b.free_openings(b.enemies[0]), b.free_openings(b.enemies[1])], [0, 0], "Purge reserves the Opening on its second target")
	# The first enemy's reply fells the only target of the attack that Purge was going to match next.
	b = _plain(["CB001", "CB004"], ["EN001", "EN001"])
	b.intents.clear()
	b.heroes[1].hp = 1
	_declare(b, 0, AREA, 0).targets.append(b.heroes[1])
	var gone := _declare(b, 1, STRIKE, 1)
	b.queue_attack(b.heroes[0], PURGE, b.enemies[0])
	_finish(b)
	equal([b.heroes[1].alive(), gone.live, b.enemies[1].count(WARNING)], [false, false, 1], "Purge goes on when a matched attack is gone")
	b = _plain(["CB001", "CB003"], ["EB001"])
	b.intents.clear()
	var matched := _declare(b, 0, STRIKE, 0)
	b.queue_attack(b.heroes[0], NORMAL_ATTACK, b.enemies[0], matched)
	b.queue_attack(b.heroes[1], NORMAL_ATTACK, b.enemies[0])
	var spare := _declare(b, 0, STRIKE, 0)
	b.move_in_queue(b.queue[1].id, -1)
	b.end_turn()
	b.resolve_step()
	equal([matched.live, spare.live], [true, false], "A spare attack is fought before one another hero is matching")


func _test_every_skill_runs() -> void:
	for job: ClassData in Database.list("CB"):
		for skill in job.starter_skills:
			var b := _plain([job.id, "CB001" if job.id != "CB001" else "CB003"], ["EN001", "EB001"])
			var h := b.heroes[0]
			b.intents.clear()
			_declare(b, 0, STRIKE, 1)
			var target: CombatUnit = b.enemies[0]
			match skill.target:
				SkillData.Target.SELF, SkillData.Target.ALLY: target = h
				SkillData.Target.OTHER_ALLY: target = b.heroes[1]
			if skill.is_attack():
				check(not b.queue_attack(h, skill, target).is_empty(), skill.name + " queues")
				_finish(b)
			else:
				check(not b.use_instant(h, skill, target).is_empty(), skill.name + " works")
			equal(h.ap, 5 - skill.cost, skill.name + " costs its action points")


func _test_dummies() -> void:
	var heroes: Array[CombatUnit] = [_hero("CH002", "CB002", 20)]
	var enemies: Array[CombatUnit] = []
	for data in (Database.find("FT002") as EncounterData).enemies:
		enemies.append(Roster.make_enemy(data, 1, "Easy"))
	var b := Battle.new()
	b.setup(heroes, enemies, 3)
	for round_index in 4:
		heroes[0].hp = heroes[0].max_hp
		enemies[0].stacks["ST011"] = 1
		b.begin_round()
		equal(b.intents.map(func(n: Intent) -> SkillData: return n.skill), [STRIKE, STRIKE, STRIKE, STRIKE, STRIKE],
				"Every dummy declares one single target attack")
		check(enemies[0].count("ST011") == 0, "Mute wears off a dummy")
		for u: CombatUnit in heroes + enemies:
			check(u.shield == 0 and u.stacks.is_empty(), "Dummies never buff or debuff")
		_finish(b)


## What a locked enemy may do on later turns.
func _test_lock_cooldown() -> void:
	var b := _plain(["CB001", "CB004"], ["EN001"])
	var e := b.enemies[0]
	var lurker := b.heroes[1]
	for h in b.heroes:
		h.hp = 9999
		h.max_hp = 9999
		h.stamina = 9999
		h.max_stamina = 9999
	var ready := func() -> void:
		lurker.ap = 5
		lurker.ready_round.clear()
	equal(b.intents[0].skill, STRIKE, "A Mannequin uses its own attack first")
	b.use_instant(lurker, SHADOWBAN, e)
	equal([b.live_intents().size(), e.openings], [0, 1], "Lock cancels the attack and leaves an Opening")
	for turn in 2:
		_finish(b)
		b.begin_round()
		ready.call()
		equal(b.intents[0].skill.id, "SE001", "A locked enemy falls back on its basic attack")
		check(not b.can_target(lurker, LEFT_ON_READ, e), "The basic attack can't be locked")
	_finish(b)
	b.begin_round()
	ready.call()
	equal(b.intents[0].skill, STRIKE, "A 2-turn Lock ends after 2 more turns")
	check(not b.can_target(lurker, LEFT_ON_READ, e), "A move can't be locked again before the enemy has used it")
	_finish(b)
	b.begin_round()
	ready.call()
	check(b.can_target(lurker, LEFT_ON_READ, e), "Once it has been used, it can be locked again")
	# A locked move's share of a random list goes to the basic attack, not to the other moves.
	b = _plain(["CB001"], ["EB001"])
	e = b.enemies[0]
	var strike: EnemyMove = (e.data as EnemyData).attacks[1]
	e.locked[strike] = 1
	e.ready_round[strike] = 999
	var counts := {}
	for i in 200:
		b.round_number += 1
		b.intents.clear()
		b._declare(e)
		for n in b.intents:
			counts[n.skill.id] = counts.get(n.skill.id, 0) + 1
	check(not counts.has("SE002") and counts.SE001 > counts.SE003 * 2 and counts.SE001 > counts.SE004 * 2, "Locking the common attack doesn't bring more of the rare ones: %s" % counts)
	equal(counts.SE005, 200, "The Breaker always comes first, once per round")


func _move(skill: SkillData, changes := {}) -> EnemyMove:
	var move := EnemyMove.new()
	move.skill = skill
	for key: String in changes:
		move.set(key, changes[key])
	return move


func _test_move_lists() -> void:
	var b := _plain(["CB001", "CB002", "CB003"], ["EN001"])
	var e := b.enemies[0]
	var data := e.data.duplicate() as EnemyData
	e.data = data
	var multi := Database.skill("SE003")
	var breaker := Database.skill("SE005")
	data.attacks.assign([
		_move(AREA, {"when": EnemyMove.When.EVERY_N_ROUNDS, "value": 3}),
		_move(breaker, {"when": EnemyMove.When.BELOW_HEALTH, "value": 50, "cooldown": 1}),
		_move(multi, {"when": EnemyMove.When.ROUND_ONE}),
		_move(STRIKE, {"aim": EnemyMove.Aim.LOWEST_HEALTH})])
	var got := []
	for turn in range(1, 8):
		b.round_number = turn
		e.hp = 1000 if turn < 4 else 400
		b.intents.clear()
		b._declare(e)
		got.append(b.intents[0].skill.name)
	equal(got, ["Multi", "Strike", "Area", "Breaker", "Strike", "Area", "Breaker"], "A move list is read from the top, and skips what isn't allowed")
	b.heroes[1].hp = 3
	b.round_number = 2
	b.intents.clear()
	e.hp = 1000
	b._declare(e)
	equal(b.intents[0].targets, [b.heroes[1]] as Array[CombatUnit], "A move can aim for the weakest hero")
	# Several attacks a round go down the list and start over.
	data.attack_count = 5
	data.attacks.assign([_move(AREA, {"uses_per_turn": 1}), _move(multi), _move(STRIKE)])
	b.intents.clear()
	b._declare(e)
	equal(b.intents.map(func(n: Intent) -> String: return n.skill.name), ["Area", "Multi", "Strike", "Multi", "Strike"], "A boss goes down its list until its attacks are filled")
	data.attacks.clear()
	b.intents.clear()
	b._declare(e)
	check(b.intents.all(func(n: Intent) -> bool: return n.skill == data.basic_attack), "An empty list leaves the basic attack")


func _test_hit_count() -> void:
	var b := _plain(["CB001"], ["EN001"])
	var h := b.heroes[0]
	var e := b.enemies[0]
	e.stamina = 60
	var poison := StatusEffect.new()
	poison.status = Database.status(POISON)
	poison.flat = 4
	var effects: Array[SkillEffect] = [poison]
	b._attack(h, e, _blow(30.0, 24, {"hit_count": 3, "effects": effects}), false, false)
	var events := b._take_events()
	equal(events.filter(func(ev: Dictionary) -> bool: return ev.type == "hit").map(func(ev: Dictionary) -> int: return ev.amount), [10, 10, 10], "Three hits split the damage")
	equal([e.hp, e.stamina, e.count(POISON)], [970, 36.0, 4], "They split the Stamina drain too, and add their effect once")
	equal(b._total_damage(_blow(30.0, 24, {"hit_count": 3}), h, e, true), 45, "The forecast adds up every hit")
	e.hp = 15
	b._attack(h, e, _blow(30.0, 24, {"hit_count": 3}), false, false)
	equal(b._take_events().filter(func(ev: Dictionary) -> bool: return ev.type == "hit").size(), 2, "The hits stop when the target falls")


func _test_boosts() -> void:
	var u := _hero("CH001", "CB006", 1) # 15 Power, 13 Will, 11 Perception, 12 Speed, 12 Skill
	u.stacks["ST014"] = 5
	equal(u.stat(Stats.Primary.WILL), 18, "Will Up adds flat points")
	u.stacks["ST014"] = 50
	equal(u.stat(Stats.Primary.WILL), 26, "Up boosts at most double a stat")
	u.stacks["ST019"] = 10
	equal(u.stat(Stats.Primary.WILL), 16, "Will Down takes them off again")
	u.stacks["ST018"] = 50
	equal(u.stat(Stats.Primary.POWER), 10, "Down boosts stop at 10")
	u.stats[Stats.Primary.SPEED] = 7
	u.stacks["ST021"] = 50
	equal(u.stat(Stats.Primary.SPEED), 7, "A stat already below 10 stays where it is")
	u.stacks["ST024"] = 90
	equal(u.chance(Stats.Special.DODGE), 75, "Dodge Up stops at 75% Dodge")
	u.stacks["ST034"] = 200
	equal(u.chance(Stats.Special.DODGE), 0, "Dodge Down can't go below 0%")
	u.stacks["ST023"] = 300
	equal(u.chance(Stats.Special.ACCURACY), 200, "Special boosts stop at +100%")
	# Skill decides how many stacks a skill gives, but Skill Up doesn't feed itself.
	var b := _plain(["CB005"], ["EN001"])
	var h := b.heroes[0]
	h.stacks["ST017"] = 10
	var base := h.stats[Stats.Primary.SKILL]
	var more := StatusEffect.new()
	more.scaling = {Stats.Primary.SKILL: 100}
	more.status = Database.status("ST017")
	b._apply_effect(h, h, more)
	equal(h.count("ST017"), 10 + base, "Skill Up doesn't boost Skill Up")
	h.stacks["ST017"] = 10
	more.status = Database.status("ST014")
	b._apply_effect(h, h, more)
	equal(h.count("ST014"), base + 10, "Skill Up does boost other statuses")


func _geared(items: Array, job := "CB006") -> CombatUnit:
	var c := Database.find("CH001").duplicate() as CharacterData
	for id: String in items:
		var item := Database.find(id)
		c.set({"IW": "weapon", "IA": "armor", "IX": "accessory"}[id.left(2)], item)
	return Roster.make_hero(c, Database.find(job) as ClassData, 1)


func _test_gear() -> void:
	var bare := _geared([])
	var heavy := _geared(["IA003"])
	equal([heavy.max_stamina, heavy.stat(Stats.Primary.SPEED)], [130, 7], "Heavy armor: +30 Stamina, and Speed can go below 10")
	heavy.stacks["ST024"] = 90
	equal(heavy.chance(Stats.Special.DODGE), 20, "Heavy armor stops Dodge at 20%")
	var medium := _geared(["IA002"])
	medium.stacks["ST024"] = 90
	equal([medium.max_stamina, medium.stat(Stats.Primary.SPEED), medium.chance(Stats.Special.DODGE)], [120, 12, 50], "Medium armor: +20 Stamina and 50% Dodge at most")
	equal(_geared(["IA003"], "CB003").gear.size(), 0, "A Troll can't wear heavy armor")
	# Commander's example: 100% of Power, plus 20% of Perception including the grimoire's own 5.
	var b := Battle.new()
	var reader := _geared(["IW003"])
	b.setup([reader], [_enemy("EN001", 10, "Normal")], 1)
	equal(b._attack_profile(reader, NORMAL_ATTACK, b.enemies[0]).raw, 15 + 0.2 * (11 + 5), "A grimoire adds 20% of Perception")
	equal(b._attack_profile(bare, NORMAL_ATTACK, b.enemies[0]).raw, 15.0, "No weapon adds nothing")
	# Each accessory triggers at its own moment.
	var wearer := func(id: String) -> Battle:
		var fight := Battle.new()
		fight.setup([_geared([id])], [_enemy("EN001", 10, "Normal")], 1)
		for u: CombatUnit in fight.heroes + fight.enemies:
			for key in u.special:
				u.special[key] = 0
			u.special[Stats.Special.ACCURACY] = 100
			u.special[Stats.Special.EFFECT_CHANCE] = 100
			u.special[Stats.Special.CRIT_DAMAGE] = 100
			u.cast_wait = 99
		fight.heroes[0].hp = 30
		fight.heroes[0].stamina = 50
		fight.begin_round()
		return fight
	b = wearer.call("IX001")
	equal(b.heroes[0].shield, 15, "Earring: a shield at the start of battle")
	b = wearer.call("IX002")
	equal(b.heroes[0].stamina, 55.0, "Necklace: Stamina at the start of your turn")
	b = wearer.call("IX003")
	b._attack(b.heroes[0], b.enemies[0], _blow(1.0, 0), false, false)
	equal(b.enemies[0].count(POISON), 2, "Ring: Poison when you hit")
	b = wearer.call("IX004")
	b._attack(b.enemies[0], b.heroes[0], _blow(1.0, 0), false, false)
	equal(b.heroes[0].chance(Stats.Special.COUNTER), 15, "Belt: Counter when you're hit")
	b = wearer.call("IX005")
	equal(b.heroes[0].hp, 30, "Backpack: nothing during the battle")
	b.enemies[0].hp = 1
	b._attack(b.heroes[0], b.enemies[0], _blow(5.0, 0), false, false)
	b._take_events()
	equal(b.heroes[0].hp, 40, "Backpack: healing after a win")


func _test_full_fights() -> void:
	var classes: Array = Database.list("CB").map(func(x: DbEntry) -> String: return x.id)
	var chars: Array = Database.list("CH").map(func(x: DbEntry) -> String: return x.id)
	var seed_value := 0
	for formation: EncounterData in Database.list("FT"):
		for i in 20:
			seed_value += 1
			var team := [[chars[i % 5], classes[(i + seed_value) % 6]], [chars[(i + 1) % 5], classes[(i * 2) % 6]], [chars[(i + 3) % 5], classes[(i * 3 + 1) % 6]]]
			var result := _auto_fight(team, formation, 1 + (i * 7) % 20, "Normal", seed_value)
			check(result.outcome != Battle.ONGOING, "Fight %d ends" % seed_value)


## A simple automatic player: random useful skills, then normal attacks.
func _auto_fight(team: Array, formation: EncounterData, level: int, difficulty: String, seed_value: int) -> Dictionary:
	var heroes: Array[CombatUnit] = []
	for pair: Array in team:
		heroes.append(_hero(pair[0], pair[1], level))
	var enemies: Array[CombatUnit] = []
	for data in formation.enemies:
		enemies.append(Roster.make_enemy(data, level, difficulty))
	var b := Battle.new()
	b.setup(heroes, enemies, seed_value)
	b.begin_round()
	while b.outcome() == Battle.ONGOING and b.round_number < 60:
		for h in heroes:
			for attempt in 12:
				if b.outcome() != Battle.ONGOING or not h.can_act():
					break
				var id := h.skills[b.rng.randi_range(0, h.skills.size() - 1)]
				if b.why_not(h, id) != "":
					continue
				var foes := b.living(enemies)
				var foe := _pick_enemy(b, foes)
				if id.is_attack():
					b.queue_attack(h, id, foe)
				else:
					var ally: CombatUnit = b.living(heroes).reduce(func(a, x): return a if a.hp <= x.hp else x)
					for t: CombatUnit in [ally, h, foe]:
						if b.can_target(h, id, t):
							b.use_instant(h, id, t)
							break
		_finish(b)
		for u: CombatUnit in heroes + enemies:
			if u.hp < 0 or u.hp > u.max_hp or u.shield < 0 or u.ap < 0 or u.stamina < 0 or u.stamina > u.max_stamina:
				check(false, "%s stays within limits" % u.display_name)
		if b.outcome() == Battle.ONGOING:
			b.begin_round()
	return {"outcome": b.outcome(), "rounds": b.round_number}


## Prefers weak enemies with an attack still to match, and doesn't pile onto one that should already fall.
func _pick_enemy(b: Battle, foes: Array[CombatUnit]) -> CombatUnit:
	var best := foes[0]
	var best_score := -INF
	for foe in foes:
		var planned := 0
		for item in b.queue:
			if item.enemy == foe:
				planned += b.forecast(item.hero, item.skill, foe).damage
		var score := -foe.hp + (50 if not b._unclaimed(foe).is_empty() else 0)
		if planned < foe.hp and score > best_score:
			best_score = score
			best = foe
	return best


func _report() -> void:
	var team := [["CH001", "CB001"], ["CH002", "CB002"], ["CH005", "CB005"]]
	for difficulty: String in Database.rules.difficulties:
		for formation: EncounterData in Database.list("FT"):
			for level: int in [1, 10, 20]:
				var wins := 0
				var rounds := 0
				for i in 60:
					var r := _auto_fight(team, formation, level, difficulty, 1000 + i)
					wins += int(r.outcome == Battle.WON)
					rounds += r.rounds
				print("%-7s %-8s level %-2d wins %3d%%  rounds %.1f" % [difficulty, formation.id, level, wins * 100 / 60, rounds / 60.0])
