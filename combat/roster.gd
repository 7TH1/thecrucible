class_name Roster
extends RefCounted
## Turns database entries into fighters.


static func make_hero(c: CharacterData, job: ClassData, level: int) -> CombatUnit:
	var rules := Database.rules
	var u := CombatUnit.new()
	u.is_hero = true
	u.data = c
	u.job = job
	u.display_name = c.name
	u.level = level
	var ups := level - 1
	u.max_hp = floori(c.health + ups * job.health_growth + 0.0001)
	for key: Stats.Primary in Stats.Primary.values():
		u.stats[key] = floori(c.stats.get(key, 0) + ups * job.growths.get(key, 0) / 100.0 + 0.0001)
	u.special = rules.base_special.duplicate()
	_add(u.special, job.special_mods)
	u.max_stamina = rules.hero_stamina
	u.normal_attack = rules.normal_attack
	u.skills = [rules.normal_attack]
	u.skills.append_array(job.starter_skills)
	u.passives.append_array(job.starter_passives)
	u.passives.append_array(c.passives)
	for item in c.gear():
		if job.allows(item):
			_equip(u, item)
	_finish(u)
	return u


static func _equip(u: CombatUnit, item: EquipmentData) -> void:
	u.gear.append(item)
	_add(u.stats, item.primary_mods)
	_add(u.special, item.special_mods)
	u.passives.append_array(item.passives)
	if item is ArmorData:
		var armor := (item as ArmorData).rules()
		u.max_stamina += armor.max_stamina
		u.stats[Stats.Primary.SPEED] += armor.speed
		u.dodge_limit = armor.dodge_limit


static func make_enemy(e: EnemyData, level: int, difficulty: String) -> CombatUnit:
	var rules := Database.rules
	var average := rules.level_scale(level)
	var strength: float = average * rules.even_match * rules.difficulties[difficulty] / 100.0
	var u := CombatUnit.new()
	u.data = e
	u.display_name = e.name
	u.level = level
	u.max_hp = roundi(e.health * strength)
	for key: Stats.Primary in Stats.Primary.values(): # Speed ignores difficulty, so who strikes first stays the same
		u.stats[key] = roundi(e.stats.get(key, 0) * (average if key == Stats.Primary.SPEED else strength))
	u.special = rules.base_special.duplicate()
	_add(u.special, e.special_mods)
	u.max_stamina = e.stamina
	u.normal_attack = e.basic_attack
	u.passives.append_array(e.passives)
	_finish(u)
	return u


## Applies what passives always add, then fills everything up.
static func _finish(u: CombatUnit) -> void:
	for p in u.passives:
		_add(u.stats, p.primary_mods)
		_add(u.special, p.special_mods)
		u.max_hp += p.max_health
		u.max_stamina += p.max_stamina
	u.max_hp = maxi(1, u.max_hp)
	for key in u.stats: # Gear can lower a stat, but not past 0
		u.stats[key] = maxi(0, u.stats[key])
	u.reset()


static func _add(to: Dictionary, mods: Dictionary) -> void:
	for key: int in mods:
		to[key] += mods[key]
