extends SceneTree
## Rule checks and automatic fights. Run with:
##   godot --headless --path . -s tests/test_combat.gd
## Add "-- report" to print win rates for a simple automatic player.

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


## A battle with no luck in it: nothing dodges, blocks, counters or crits, and enemies don't cast.
func _plain(classes: Array, enemy_ids: Array, level := 10) -> Battle:
	var heroes: Array[CombatUnit] = []
	var chars := ["dez", "wren", "kit", "odette", "sunny"]
	for i in classes.size():
		heroes.append(Roster.make_hero(chars[i], classes[i], level))
	var enemies: Array[CombatUnit] = []
	for id: String in enemy_ids:
		enemies.append(Roster.make_enemy(id, level, "normal"))
	var b := Battle.new()
	b.setup(heroes, enemies, 7)
	for u: CombatUnit in heroes + enemies:
		for key in ["dodge", "block", "counter", "crit", "effect_resist"]:
			u.special[key] = 0
		u.cast_wait = 99
	for e in enemies:
		e.hp = 1000
		e.max_hp = 1000
	b.begin_round()
	return b


func _declare(b: Battle, enemy: int, type: String, hero: int) -> Intent:
	var n := Intent.new()
	n.id = b._new_id()
	n.enemy = b.enemies[enemy]
	n.type = type
	n.targets.append(b.heroes[hero])
	b.intents.append(n)
	return n


func _finish(b: Battle) -> void:
	b.end_turn()
	while b.has_steps():
		b.resolve_step()


func _test_stats() -> void:
	var dez := Roster.make_hero("dez", "moderator", 20)
	equal([dez.max_hp, dez.stat("power"), dez.stat("will"), dez.stat("perception"), dez.stat("speed"), dez.stat("skill")],
		[137, 43, 33, 19, 18, 27], "Dez at level 20 matches the design doc")
	var kit := Roster.make_hero("kit", "troll", 20)
	equal([kit.max_hp, kit.stat("power"), kit.stat("speed"), kit.stat("skill")], [108, 24, 43, 32], "Kit at level 20")
	equal(kit.chance("counter"), 25, "A Troll starts with 25% Counter")
	kit.stacks.smug = 100
	equal(kit.chance("counter"), 75, "Counter stops at 75%")
	var best_stats := {}
	for id: String in Roster.CHARACTERS:
		var points: Array = Roster.CHARACTERS[id].base.map(func(x: int) -> int: return x - 10)
		equal(points.reduce(func(a, x): return a + x), 13, id + " has 13 points on top of 10 each")
		equal([points.max(), points.count(5)], [5, 1], id + " has +5 in one stat")
		check(points.min() == 1, id + " has +1 in another stat, and none lower")
		best_stats[points.find(5)] = true
		check(not Roster.CHARACTERS[id].has("growth"), id + " has no growths")
		# With no class bonuses, everyone starts with the same special stats, and never grows.
		var first := Roster.make_hero(id, "outcast", 1)
		var last := Roster.make_hero(id, "outcast", 20)
		equal([last.max_hp, last.stats], [first.max_hp, first.stats], id + " doesn't grow as an Outcast")
		equal(first.skills, [SkillDB.BASIC] as Array[String], "An Outcast only has the normal attack")
		equal(["dodge", "block", "counter", "crit"].map(first.chance), [5, 5, 5, 5], id + " has 5% in each roll")
		equal([first.crit_damage(), first.counter_damage()], [1.1, 1.1], id + "'s crits and counters deal 110%")
	equal(best_stats.size(), Roster.STATS.size(), "There is one archetype for each primary stat")


func _test_clash_and_unguarded() -> void:
	var b := _plain(["moderator", "shut_in"], ["mannequin"])
	b.intents.clear()
	var n := _declare(b, 0, "single", 1)
	var dez := b.heroes[0]
	var wren := b.heroes[1]
	var e := b.enemies[0]
	b.queue_attack(dez, "normal_attack", e)
	equal(n.claimed_by, b.queue[0].id, "An attack claims the enemy's declared attack")
	_finish(b)
	equal(wren.hp, wren.max_hp, "Matching pulls the attack off the ally")
	equal(dez.hp, dez.max_hp - e.stat("power"), "The matching hero takes a guarded hit")
	equal(e.hp, 1000 - dez.stat("power"), "A clash deals normal damage to the enemy")
	# Nothing declared: the enemy is unguarded.
	b = _plain(["moderator"], ["mannequin"])
	b.intents.clear()
	b.queue_attack(b.heroes[0], "normal_attack", b.enemies[0])
	_finish(b)
	equal(b.enemies[0].hp, 1000 - roundi(b.heroes[0].stat("power") * 1.5), "Unguarded enemies take 50% more")
	# Fast heroes double, and only against unguarded enemies.
	b = _plain(["troll"], ["mannequin"])
	b.intents.clear()
	b.heroes[0].stats.speed = 100
	b.queue_attack(b.heroes[0], "normal_attack", b.enemies[0])
	_finish(b)
	equal(b.enemies[0].hp, 1000 - 2 * roundi(b.heroes[0].stat("power") * 1.5), "A much faster hero doubles")
	# Unmatched attacks land after the queue, with the unguarded bonus.
	b = _plain(["moderator"], ["mannequin"])
	b.intents.clear()
	b.enemies[0].stats.speed = 10
	_declare(b, 0, "single", 0)
	_finish(b)
	equal(b.heroes[0].hp, b.heroes[0].max_hp - roundi(b.enemies[0].stat("power") * 1.5), "Unmatched attacks hit harder")


func _test_shields_and_damage_types() -> void:
	var b := _plain(["moderator"], ["mannequin"])
	var a := b.heroes[0]
	var d := b.enemies[0]
	d.shield = 30
	b._hit(a, d, {"raw": 40.0, "extra": 0.0, "drain": 0.0, "crush": false, "breaker": false}, false, false)
	equal([d.shield, d.hp], [0, 990], "Normal damage: only the overflow reaches health")
	d.shield = 30
	b._hit(a, d, {"raw": 40.0, "extra": 0.0, "drain": 0.0, "crush": true, "breaker": false}, false, false)
	equal([d.shield, d.hp], [0, 970], "Crush: half the hit reaches health")
	d.shield = 100
	d.stamina = 100
	b._hit(a, d, {"raw": 10.0, "extra": 0.0, "drain": 25.0, "crush": false, "breaker": false}, false, false)
	equal(d.stamina, 100.0, "A full shield protects Stamina")
	b._hit(a, d, {"raw": 10.0, "extra": 0.0, "drain": 70.0, "crush": false, "breaker": true}, false, false)
	equal(d.stamina, 65.0, "Half a Breaker gets through a full shield")
	a.stacks.power_up = 100
	equal(b._damage(10.0, a, d, 0.0, false, false), 20, "Power Up stops at +100%")
	a.main_event = true
	equal(b._damage(10.0, a, d, 0.0, false, false), 30, "Main Event raises the cap to +200%")
	a.stacks.power_up = 0
	equal(b._damage(10.0, a, d, 0.0, true, true), 16, "Crit and unguarded bonuses add together")


func _test_lock_and_opening() -> void:
	var b := _plain(["moderator", "lurker"], ["curator"])
	b.intents.clear()
	for i in 3:
		_declare(b, 0, "single", 0)
	var e := b.enemies[0]
	b.use_instant(b.heroes[1], "shadowban", e)
	equal([b.live_intents().size(), e.openings], [2, 1], "Lock cancels one attack and leaves an Opening")
	var item := b.queue_attack(b.heroes[0], "normal_attack", e)
	check(item.openings == [e], "An attack goes for the Opening first")
	b.end_turn()
	b.resolve_step()
	equal(e.hp, 1000 - roundi(b.heroes[0].stat("power") * 1.5), "An Opening counts as unguarded")
	equal(b.heroes[0].hp, b.heroes[0].max_hp, "An Opening draws no reply")
	equal(e.stacks.poison, 5, "Paper Trail adds 5 Poison")
	while b.has_steps():
		b.resolve_step()
	b.begin_round()
	equal([b.live_intents(e).size(), e.openings], [4, 1], "A 2-turn Lock removes an attack next round too")
	b = _plain(["moderator", "lurker"], ["curator"])
	var target := b.live_intents()[1]
	item = b.queue_attack(b.heroes[0], "normal_attack", b.enemies[0], target)
	b.use_instant(b.heroes[1], "left_on_read", b.enemies[0], target)
	check(item.openings == [b.enemies[0]] and item.intents.is_empty(), "Locking a matched attack turns the match into an Opening strike")


func _test_stun() -> void:
	var b := _plain(["moderator"], ["mannequin"])
	var e := b.enemies[0]
	e.stamina = 10
	b._hit(b.heroes[0], e, {"raw": 5.0, "extra": 0.0, "drain": 25.0, "crush": false, "breaker": false}, false, false)
	equal(e.stun, CombatUnit.STUN_NOW, "Zero Stamina stuns")
	check(b.live_intents().is_empty(), "A stun cancels declared attacks")
	b.begin_round()
	equal(e.stun, CombatUnit.STUN_TURN, "A stunned unit misses its next turn")
	check(b.live_intents().is_empty(), "A stunned enemy declares nothing")
	b.begin_round()
	equal([e.stun, e.stamina], [CombatUnit.STUN_NONE, 60.0], "Then it recovers with full Stamina")


func _test_turn_flow() -> void:
	var b := _plain(["moderator"], ["mannequin"])
	var e := b.enemies[0]
	e.stacks.poison = 15
	e.shield = 9
	e.stamina = 20
	e.warnings = 2
	b.heroes[0].stacks.power_up = 20
	b.heroes[0].main_event = true
	b.intents.clear()
	e.stun = CombatUnit.STUN_TURN
	_finish(b)
	equal([e.hp, e.stacks.poison, e.shield], [985, 7, 9], "End of combat: poison hurts a stunned enemy through its shield, then halves")
	equal(b.heroes[0].stacks.power_up, 20, "Buffs last through combat")
	e.stun = CombatUnit.STUN_NONE
	b.begin_round()
	equal([e.hp, e.stacks.poison, e.shield, e.stamina, e.warnings], [985, 7, 4, 30.0, 2],
		"Turn start: shields halve, Stamina returns, poison waits, Warnings stay")
	equal(b.heroes[0].stacks.power_up, 0, "Main Event burns out all Power Up")
	# An enemy's debuff keeps its full value through the combat after it was cast.
	b = _plain(["moderator"], ["hex_doll"])
	var h := b.heroes[0]
	h.stacks.fortify = 10
	b.enemies[0].stacks.fortify = 10
	b.enemies[0].cast_wait = 0
	var events := b.begin_round()
	var debuffs: int = h.stacks.weaken + h.stacks.poison
	equal(debuffs, floori(b.enemies[0].stat("skill") / 2.0), "A fresh debuff isn't halved when the player's turn starts")
	equal([h.stacks.fortify, b.enemies[0].stacks.fortify], [5, 5], "Both sides' buffs halve at their own turn start")
	var order := events.filter(func(ev: Dictionary) -> bool: return ev.type in ["phase", "stack"])
	equal(order.map(func(ev: Dictionary) -> String: return ev.text if ev.type == "phase" else "cast"),
		["Enemy turn", "cast", "Your turn"], "Enemies cast between their turn start and the player's")
	b.intents.clear()
	_finish(b)
	equal(h.stacks.weaken + h.stacks.poison, floori(debuffs / 2.0), "Debuffs halve at the end of combat")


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
	var b := _plain(["troll"], ["mannequin"])
	b.intents.clear()
	var h := b.heroes[0]
	var e := b.enemies[0]
	h.stats.speed = 25
	e.stacks.bleed = 10
	e.shield = 500
	var total := 10 + floori(h.stat("skill") * 0.75)
	_declare(b, 0, "single", 0)
	b.queue_attack(h, "cheap_shot", e)
	var events := _all_steps(b)
	equal(_bleeds(events, e), [total], "New Bleed is added before the reply triggers it")
	equal([e.hp, e.stacks.bleed], [1000 - total, floori(total * 0.75)], "Bleed ignores shield and loses 25%")
	b.begin_round()
	equal(e.stacks.bleed, floori(total * 0.75), "Bleed doesn't fade between rounds")
	# One enemy, several attacks: once each. An area attack counts once.
	b = _plain(["moderator", "troll", "shut_in"], ["curator"])
	b.intents.clear()
	e = b.enemies[0]
	e.stats.speed = 1
	e.stacks.bleed = 20
	for hero in b.heroes:
		hero.hp = 9999
	_declare(b, 0, "single", 0)
	_declare(b, 0, "area", 0).targets.assign(b.heroes)
	equal(_bleeds(_all_steps(b), e), [20, 15], "Each attack triggers Bleed, an area attack only once")
	# A multi-target hero attack is one action, and so are doubles and counters.
	b = _plain(["moderator"], ["mannequin", "mannequin", "mannequin"])
	b.intents.clear()
	h = b.heroes[0]
	h.stacks.bleed = 8
	b.queue_attack(h, "purge", b.enemies[0])
	equal(b.expected_pure_damage(h), 8, "The forecast counts Bleed from queued attacks")
	equal(_bleeds(_all_steps(b), h), [8], "Purge triggers Bleed once")
	for opening: bool in [true, false]:
		b = _plain(["troll"], ["mannequin"])
		b.intents.clear()
		h = b.heroes[0]
		h.stats.speed = 100
		h.stacks.bleed = 8
		b.enemies[0].openings = int(opening)
		b.queue_attack(h, "normal_attack", b.enemies[0])
		equal(_bleeds(_all_steps(b), h), [8, 6], "A double hit triggers Bleed again, opening: %s" % opening)
	b = _plain(["troll"], ["mannequin", "mannequin"])
	b.intents.clear()
	h = b.heroes[0]
	h.stacks.bleed = 8
	_declare(b, 0, "single", 0)
	_declare(b, 1, "single", 0)
	b.queue_attack(h, "flame_war", b.enemies[0])
	equal(_bleeds(_all_steps(b), h), [8], "Flame War triggers Bleed once")
	b = _plain(["troll"], ["mannequin"])
	h = b.heroes[0]
	h.stacks.bleed = 8
	h.special.counter = 75
	var counters := 0
	for attempt in 50:
		if counters == 0:
			b._try_counter(h, b.enemies[0])
			counters = b._take_events().filter(func(ev: Dictionary) -> bool: return ev.get("text") == "Counter!").size()
	equal([counters, h.stacks.bleed], [1, 6], "A counter triggers Bleed once")
	# Bleeding out stops what comes next.
	b = _plain(["moderator"], ["mannequin"])
	b.intents.clear()
	h = b.heroes[0]
	e = b.enemies[0]
	e.stats.speed = 99
	e.hp = 5
	e.stacks.bleed = 5
	_declare(b, 0, "single", 0)
	b.queue_attack(h, "normal_attack", e)
	_all_steps(b)
	equal(b.outcome(), Battle.WON, "An enemy can bleed out after striking first")


func _test_queue_costs() -> void:
	var b := _plain(["moderator"], ["curator"])
	var h := b.heroes[0]
	var e := b.enemies[0]
	var item := b.queue_attack(h, "ban_hammer", e)
	equal(h.ap, 2, "Ban Hammer costs 3")
	check(b.why_not(h, "ban_hammer") != "", "Skills work once per turn")
	b.unqueue(item.id)
	equal([h.ap, b.why_not(h, "ban_hammer")], [5, ""], "Removing an attack refunds it")
	b.queue_attack(h, "normal_attack", e)
	b.queue_attack(h, "normal_attack", e)
	equal([b.queue.size(), h.ap], [2, 1], "Normal attacks repeat")
	check(b.queue_attack(h, "normal_attack", e).is_empty(), "No attack without enough points")
	b.unqueue(b.queue[0].id)
	b.unqueue(b.queue[0].id)
	b.queue_attack(h, "ban_hammer", e)
	h.max_hp = 9999
	h.hp = 9999
	h.max_stamina = 9999
	h.stamina = 9999
	_finish(b)
	b.begin_round()
	check(b.why_not(h, "ban_hammer") != "", "Ban Hammer rests a turn")
	b.begin_round()
	equal(b.why_not(h, "ban_hammer"), "", "Ban Hammer returns every other turn")


func _test_class_skills() -> void:
	var b := _plain(["shut_in", "moderator"], ["mannequin", "mannequin"])
	var wren := b.heroes[0]
	b.intents.clear()
	b.use_instant(wren, "close_the_door", wren)
	equal([wren.shield, wren.stacks.pent_up], [wren.stat("will"), wren.stat("will")], "Close the Door shields and fills Pent Up")
	b.queue_attack(wren, "outburst", b.enemies[0])
	_finish(b)
	equal(b.enemies[0].hp, 1000 - roundi((wren.stat("power") + wren.stat("will")) * 1.5), "Outburst adds Pent Up")
	equal([wren.stacks.pent_up, wren.shield], [0, wren.stat("will")], "Outburst spends Pent Up and keeps the shield")
	b = _plain(["moderator"], ["mannequin", "mannequin"])
	b.intents.clear()
	b.enemies[0].warnings = 3
	b.enemies[0].hp = 5
	b.queue_attack(b.heroes[0], "ban_hammer", b.enemies[0])
	_finish(b)
	check(not b.enemies[0].alive(), "Ban Hammer lands")
	equal(b.enemies[1].warnings, 1, "Made an Example warns the others")
	b = _plain(["lurker", "superfan"], ["mannequin"])
	b.enemies[0].stacks.poison = 20
	b.use_instant(b.heroes[0], "call_out", b.enemies[0])
	equal([b.enemies[0].hp, b.enemies[0].stacks.poison], [950, 0], "Call Out deals 2.5 times the poison")
	b.heroes[0].stacks.power_up = 10
	b.use_instant(b.heroes[1], "main_event", null)
	equal(b.heroes[0].stacks.power_up, 20, "Main Event doubles Power Up")


func _test_bait_and_multi_clash() -> void:
	var b := _plain(["troll", "moderator"], ["mannequin", "mannequin", "mannequin"])
	b.intents.clear()
	var kit := b.heroes[0]
	var first := _declare(b, 0, "single", 1)
	_declare(b, 1, "single", 1)
	_declare(b, 2, "single", 1)
	b.use_instant(kit, "bait", b.enemies[0], first)
	equal(first.targets[0], kit, "Bait pulls the attack")
	kit.used_this_turn.clear()
	b.queue_attack(kit, "flame_war", b.enemies[0])
	equal(b.queue[0].intents.size(), 3, "Flame War claims three attacks")
	b.end_turn()
	b.resolve_step()
	check(b.live_intents().is_empty(), "Flame War clashes with all three")
	equal(b.heroes[1].hp, b.heroes[1].max_hp, "Nobody else gets hit")


func _test_picked_targets() -> void:
	var b := _plain(["moderator", "troll"], ["mannequin", "mannequin", "mannequin", "mannequin", "mannequin"])
	b.intents.clear()
	var last := _declare(b, 4, "single", 1)
	var dez := b.heroes[0]
	var picks: Array[Dictionary] = []
	for i: int in [4, 1]:
		picks.append(b.make_pick(dez, "purge", b.enemies[i], null, picks))
	check(b.make_pick(dez, "purge", b.enemies[4], null, picks).is_empty(), "Purge can't pick an enemy twice")
	b.queue_picks(dez, "purge", picks)
	equal([dez.ap, last.claimed_by], [2, b.queue[0].id], "Picked targets cost once and match the enemy's attack")
	_finish(b)
	equal(b.enemies.map(func(e: CombatUnit) -> int: return e.warnings), [0, 1, 0, 0, 1], "Purge hits only the picked enemies")
	b = _plain(["troll", "moderator"], ["mannequin", "curator"])
	b.intents.clear()
	var kit := b.heroes[0]
	var skipped := _declare(b, 0, "single", 1)
	var first := _declare(b, 1, "single", 1)
	_declare(b, 1, "single", 1)
	equal(b.max_picks("flame_war"), 3, "Flame War offers three picks")
	picks.clear()
	picks.append(b.make_pick(kit, "flame_war", b.enemies[1], first, picks))
	picks.append(b.make_pick(kit, "flame_war", b.enemies[1], null, picks))
	check(b.make_pick(kit, "flame_war", b.enemies[1], null, picks).is_empty(), "Flame War runs out of attacks to pick")
	b.queue_picks(kit, "flame_war", picks)
	b.end_turn()
	b.resolve_step()
	equal(b.live_intents(), [skipped] as Array[Intent], "Flame War leaves the attack that wasn't picked")


## A hero stunned before their blow lands keeps what the attack would have spent, and applies nothing.
func _test_struck_first() -> void:
	for skill: String in ["ban_hammer", "warn", "outburst"]:
		var b := _plain(["shut_in" if skill == "outburst" else "moderator"], ["mannequin"])
		b.intents.clear()
		var h := b.heroes[0]
		var e := b.enemies[0]
		e.stats.speed = 99
		e.warnings = 2
		h.stamina = 1
		h.stacks.pent_up = 30
		_declare(b, 0, "single", 0)
		b.queue_attack(h, skill, e)
		b.end_turn()
		b.resolve_step()
		equal([e.hp, e.warnings, h.stacks.pent_up], [1000, 2, 30], skill + " does nothing if the hero is stunned first")


func _test_shared_targets() -> void:
	var b := _plain(["moderator", "lurker"], ["mannequin", "mannequin"])
	b.intents.clear()
	_declare(b, 0, "single", 0)
	_declare(b, 1, "single", 0)
	var picks: Array[Dictionary] = []
	for e in b.enemies:
		picks.append(b.make_pick(b.heroes[0], "purge", e, null, picks))
	b.queue_picks(b.heroes[0], "purge", picks)
	b.use_instant(b.heroes[1], "left_on_read", b.enemies[1])
	equal([b.free_openings(b.enemies[0]), b.free_openings(b.enemies[1])], [0, 0], "Purge reserves the Opening on its second target")
	b = _plain(["moderator", "troll"], ["curator"])
	b.intents.clear()
	var matched := _declare(b, 0, "single", 0)
	b.queue_attack(b.heroes[0], "normal_attack", b.enemies[0], matched)
	b.queue_attack(b.heroes[1], "normal_attack", b.enemies[0])
	var spare := _declare(b, 0, "single", 0)
	b.move_in_queue(b.queue[1].id, -1)
	b.end_turn()
	b.resolve_step()
	equal([matched.live, spare.live], [true, false], "A spare attack is fought before one another hero is matching")


func _test_every_skill_runs() -> void:
	for class_id: String in Roster.CLASSES:
		for skill_id: String in Roster.CLASSES[class_id].skills:
			var b := _plain([class_id, "moderator" if class_id != "moderator" else "troll"], ["mannequin", "curator"])
			var h := b.heroes[0]
			b.intents.clear()
			_declare(b, 0, "single", 1)
			var target: CombatUnit = b.enemies[0]
			match String(SkillDB.get_skill(skill_id).target):
				"self", "ally": target = h
				"other_ally": target = b.heroes[1]
			if SkillDB.is_attack(skill_id):
				check(not b.queue_attack(h, skill_id, target).is_empty(), skill_id + " queues")
				_finish(b)
			else:
				check(not b.use_instant(h, skill_id, target).is_empty(), skill_id + " works")
			equal(h.ap, 5 - int(SkillDB.get_skill(skill_id).cost), skill_id + " costs its action points")


func _test_dummies() -> void:
	var heroes: Array[CombatUnit] = [Roster.make_hero("wren", "shut_in", 20)]
	var enemies: Array[CombatUnit] = []
	for id: String in Roster.FORMATIONS.dummies.enemies:
		enemies.append(Roster.make_enemy(id, 1, "easy"))
	var b := Battle.new()
	b.setup(heroes, enemies, 3)
	for round_index in 4:
		heroes[0].hp = heroes[0].max_hp
		enemies[0].silenced = true
		b.begin_round()
		equal(b.intents.map(func(n: Intent) -> String: return n.type), ["single", "single", "single", "single", "single"],
				"Every dummy declares one single target attack")
		check(not enemies[0].silenced, "Mute wears off a dummy")
		for u: CombatUnit in heroes + enemies:
			check(u.shield == 0 and u.stacks.values().all(func(n: int) -> bool: return n == 0), "Dummies never buff or debuff")
		_finish(b)


func _test_full_fights() -> void:
	var classes: Array = Roster.CLASSES.keys()
	var chars: Array = Roster.CHARACTERS.keys()
	var seed_value := 0
	for formation: String in Roster.FORMATIONS:
		for i in 20:
			seed_value += 1
			var team := [[chars[i % 5], classes[(i + seed_value) % 6]], [chars[(i + 1) % 5], classes[(i * 2) % 6]], [chars[(i + 3) % 5], classes[(i * 3 + 1) % 6]]]
			var result := _auto_fight(team, formation, 1 + (i * 7) % 20, "normal", seed_value)
			check(result.outcome != Battle.ONGOING, "Fight %d ends" % seed_value)


## A simple automatic player: random useful skills, then normal attacks.
func _auto_fight(team: Array, formation: String, level: int, difficulty: String, seed_value: int) -> Dictionary:
	var heroes: Array[CombatUnit] = []
	for pair: Array in team:
		heroes.append(Roster.make_hero(pair[0], pair[1], level))
	var enemies: Array[CombatUnit] = []
	for id: String in Roster.FORMATIONS[formation].enemies:
		enemies.append(Roster.make_enemy(id, level, difficulty))
	var b := Battle.new()
	b.setup(heroes, enemies, seed_value)
	b.begin_round()
	while b.outcome() == Battle.ONGOING and b.round_number < 60:
		for h in heroes:
			for attempt in 12:
				if b.outcome() != Battle.ONGOING or not h.can_act():
					break
				var id: String = h.skills[b.rng.randi_range(0, h.skills.size() - 1)]
				if b.why_not(h, id) != "":
					continue
				var foes := b.living(enemies)
				var foe := _pick_enemy(b, foes)
				if SkillDB.is_attack(id):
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
	var team := [["dez", "moderator"], ["wren", "shut_in"], ["sunny", "superfan"]]
	for difficulty: String in Roster.DIFFICULTIES:
		for formation: String in Roster.FORMATIONS:
			for level: int in [1, 10, 20]:
				var wins := 0
				var rounds := 0
				for i in 60:
					var r := _auto_fight(team, formation, level, difficulty, 1000 + i)
					wins += int(r.outcome == Battle.WON)
					rounds += r.rounds
				print("%-7s %-8s level %-2d wins %3d%%  rounds %.1f" % [difficulty, formation, level, wins * 100 / 60, rounds / 60.0])
