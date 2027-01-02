extends SceneTree
## Reads every database entry and reports missing, impossible or unused values. Run with:
##   godot --headless --path . -s tests/test_database.gd

static var TYPES := {"SH": SkillData, "SE": SkillData, "P": PassiveData, "ST": StatusData, "C": ClassData, "CH": CharacterData,
	"E": EnemyData, "FT": EncounterData, "IC": ConsumableData, "IW": WeaponData, "IA": ArmorData, "IX": AccessoryData}

var _problems: PackedStringArray = []
var _at := "" ## The entry being checked.


func _init() -> void:
	var seen := {}
	var readiness := [0, 0, 0]
	for path in Database.files():
		_at = path.get_file()
		var entry := load(path) as DbEntry
		if entry == null:
			_bad("can't be read as a database entry")
			continue
		if seen.has(entry.id):
			_bad("uses the same ID as %s" % seen[entry.id])
		seen[entry.id] = _at
		var folder := path.get_base_dir().get_file()
		_need(path.get_file().begins_with(entry.id + "_"), "the file name must start with the ID %s" % entry.id)
		if Database.GROUPS.has(entry.id.left(2)):
			_need(folder == Database.GROUPS[entry.id.left(2)][1], "belongs in data/%s" % Database.GROUPS[entry.id.left(2)][1])
		readiness[entry.readiness] += 1
		_check_entry(entry)
	_check_folders()
	_at = "game_rules.tres"
	_check_rules(Database.rules)
	for problem in _problems:
		printerr("PROBLEM: ", problem)
	var broken := _test_the_checks()
	print("%d entries: %d placeholder, %d draft, %d final" % [seen.size(), readiness[0], readiness[1], readiness[2]])
	print("%d problems" % (_problems.size() + broken))
	quit(1 if _problems.size() + broken > 0 else 0)


func _bad(what: String) -> void:
	_problems.append("%s: %s" % [_at, what])


func _need(ok: bool, what: String) -> void:
	if not ok:
		_bad(what)


## Files outside the known folders would never be loaded.
func _check_folders() -> void:
	var known := Database.GROUPS.values().map(func(group: Array) -> String: return group[1] + "/") + ["types/"]
	for item in ResourceLoader.list_directory(Database.ROOT):
		if item.ends_with("/") and not known.has(item):
			_problems.append("data/%s isn't a database folder" % item)


func _check_entry(e: DbEntry) -> void:
	var digits := e.id.substr(2)
	if not Database.GROUPS.has(e.id.left(2)) or digits.length() != 3 or not digits.is_valid_int():
		_bad("\"%s\" isn't a valid ID" % e.id)
		return
	var letters := e.id.left(2)
	var type: Script = TYPES.get(letters, TYPES.get(letters.left(1)))
	if not is_instance_of(e, type):
		_bad("the letters %s don't fit this type of entry" % letters)
		return
	_need(e.name.strip_edges() != "", "has no name")
	_check_text(e)
	if e is SkillData: _check_skill(e as SkillData)
	elif e is PassiveData: _check_passive(e as PassiveData)
	elif e is StatusData: _check_status(e as StatusData)
	elif e is ClassData: _check_class(e as ClassData)
	elif e is CharacterData: _check_character(e as CharacterData)
	elif e is EnemyData: _check_enemy(e as EnemyData)
	elif e is EncounterData: _check_encounter(e as EncounterData)
	elif e is ItemData: _check_item(e as ItemData)


func _check_text(e: DbEntry) -> void:
	_need(e.text != "" or e is EquipmentData or e is EnemyData or e is EncounterData, "has no text")
	var filled := e.describe()
	_need(not filled.contains("{") and not filled.contains("}"), "the text has a token that can't be filled: %s" % filled)
	var bare := RegEx.create_from_string("\\{\\w+\\}").sub(e.text, "", true)
	_need(RegEx.create_from_string("\\d").search(bare) == null, "the text has a typed number. Use a token instead")


func _check_effects(effects: Array[SkillEffect]) -> void:
	for effect in effects:
		if effect == null:
			_bad("has an empty effect")
		elif effect is StatusEffect:
			var s := effect as StatusEffect
			_need(s.status != null, "an effect has no status")
			_need(s.flat > 0 or not s.scaling.is_empty(), "a status effect adds nothing")
		elif effect is ShieldEffect:
			var s := effect as ShieldEffect
			_need(s.flat > 0 or not s.scaling.is_empty() or s.of_excess_healing > 0, "a shield effect adds nothing")
		elif effect is HealEffect:
			_need((effect as HealEffect).flat > 0 or not (effect as HealEffect).scaling.is_empty(), "a heal effect heals nothing")
		elif effect is StaminaEffect:
			_need((effect as StaminaEffect).amount > 0, "a Stamina effect restores nothing")
		elif effect is ScaleStatusEffect:
			var s := effect as ScaleStatusEffect
			_need(not s.statuses.is_empty() and not s.statuses.has(null), "an effect has no status")
			_need(s.message != "", "an effect needs a message to show")
		elif effect is DetonateEffect:
			_need((effect as DetonateEffect).status != null, "an effect has no status")


func _has_effect(effects: Array[SkillEffect], type: Script) -> bool:
	return effects.any(func(x: SkillEffect) -> bool: return is_instance_of(x, type))


func _check_skill(s: SkillData) -> void:
	_check_effects(s.effects)
	if s.is_hero_skill():
		_need(s.cost >= 1 and s.cost <= Database.rules.action_points, "costs %d action points" % s.cost)
	else:
		_need(s.cost == 0 and s.cooldown == 0, "enemies don't pay action points, and their cooldown goes in the move list")
	if s.is_attack():
		_need(s.target in [SkillData.Target.FOE, SkillData.Target.DECLARED_ATTACK] or (s.target == SkillData.Target.ALL_FOES and not s.is_hero_skill()),
				"heroes' attacks must target a FOE or a DECLARED_ATTACK, and enemies' attacks a FOE or ALL_FOES")
		_need(s.is_hero_skill() or s.target != SkillData.Target.DECLARED_ATTACK, "enemies can't target declared attacks")
		_need(not s.scaling.is_empty() or s.spends != null or s.stamina_drain > 0, "the attack does nothing")
		_need(not _has_effect(s.effects, LockEffect) and not _has_effect(s.effects, BaitEffect), "only instants can lock or bait")
	else:
		_need(not s.effects.is_empty(), "the instant has no effects")
		_need(s.max_targets == 1 and s.hit_count == 1 and s.scaling.is_empty() and s.spends == null, "has attack settings, but it's an instant")
		if _has_effect(s.effects, LockEffect) or _has_effect(s.effects, BaitEffect):
			_need(s.target == SkillData.Target.DECLARED_ATTACK and s.is_hero_skill(), "Lock and Bait must target a DECLARED_ATTACK")
	_need(s.scaling.values().all(func(x: int) -> bool: return x > 0 and x <= 500), "a damage share isn't between 1 and 500%")
	_need(s.spends != null or (s.per_stack_scaling.is_empty() and s.per_stack_damage == 0), "adds damage per stack, but not of what")


func _check_passive(p: PassiveData) -> void:
	_check_effects(p.effects)
	_need(not _has_effect(p.effects, LockEffect) and not _has_effect(p.effects, BaitEffect), "passives can't lock or bait")
	var always := p.max_health != 0 or p.max_stamina != 0 or p.rule != PassiveData.Rule.NONE \
			or not (p.primary_mods.is_empty() and p.special_mods.is_empty() and p.conversions.is_empty())
	if p.trigger == PassiveData.Trigger.ALWAYS:
		_need(p.effects.is_empty(), "has effects, but no trigger for them")
		_need(always, "does nothing")
	else:
		_need(not p.effects.is_empty(), "has a trigger, but no effects")
	_need(not p.conversions.has(null), "has an empty conversion")
	_need(p.who != PassiveData.Who.OTHER or not p.trigger in [PassiveData.Trigger.START_OF_BATTLE, PassiveData.Trigger.START_OF_TURN, PassiveData.Trigger.END_OF_BATTLE],
			"targets OTHER, but nobody else is involved in that trigger")
	_need((p.needs_type >= 0) == (p.needs_type_levels > 0), "needs both a class type and a number of levels, or neither")
	_need(p.needs_type < 0 or p.id.begins_with("PG"), "only generic passives need levels of a class type")


func _check_status(s: StatusData) -> void:
	_need(s.short_name != "", "has no short name")
	_need((s.affects != StatusData.Affects.NOTHING) == (s.per_stack != 0), "says what it changes or by how much, but not both")
	if s.affects in [StatusData.Affects.DAMAGE_DEALT, StatusData.Affects.DAMAGE_TAKEN]:
		_need(s.limit > 0, "changes damage, so it needs its own limit")
	_need(s.fades != StatusData.Fades.WHEN_IT_TRIGGERS or s.hurts == StatusData.Hurts.AFTER_EACH_ACTION or s.rule != StatusData.Rule.NONE, "never triggers, so it never fades")
	_need(s.rule != StatusData.Rule.OVERCHARGE or s.linked_status != null, "OVERCHARGE needs a linked status")


func _check_class(c: ClassData) -> void:
	_need(c.type >= 0 or c.id == "CB006", "has no type")
	_need((not c.requirements.is_empty()) == c.id.begins_with("CP"), "prestige classes need requirements, and base classes have none")
	_need(c.growths.values().all(func(x: int) -> bool: return x >= 0 and x <= 300), "a growth isn't between 0 and 300%")
	_need(not c.weapon_types.is_empty() and not c.armor_types.is_empty(), "allows no weapons or no armor")
	for s: SkillData in c.starter_skills + c.skill_pool:
		_need(s != null and s.is_hero_skill(), "its skills must all be SH skills")
	for p: PassiveData in c.starter_passives + c.passive_pool:
		_need(p != null and p.id.begins_with("PC"), "its passives must all be PC passives")


func _check_character(c: CharacterData) -> void:
	_need(c.stats.size() == Stats.Primary.size(), "needs all 5 primary stats")
	_need(c.health > 0 and c.stats.values().all(func(x: int) -> bool: return x > 0), "has a stat of 0")
	_need(c.colors.size() == 3, "needs 3 colors")
	if c.starting_class == null:
		_bad("has no starting class")
		return
	for p in c.passives:
		_need(p != null and p.id.begins_with("PH"), "its passives must all be PH passives")
	for item in c.gear():
		_need(c.starting_class.allows(item), "its class can't use %s" % item.name)


func _check_enemy(e: EnemyData) -> void:
	_need(e.health > 0 and e.stamina > 0, "has no health or Stamina")
	_need(e.stats.get(Stats.Primary.POWER, 0) > 0 and e.stats.get(Stats.Primary.SPEED, 0) > 0, "needs Power and Speed")
	_need(e.basic_attack != null and e.basic_attack.is_attack() and not e.basic_attack.can_be_locked, "needs a basic attack that can't be locked")
	_need(e.casts.size() >= e.cast_count and (e.cast_count > 0 or e.casts.is_empty()), "casts %d at a time from a list of %d" % [e.cast_count, e.casts.size()])
	for p in e.passives:
		_need(p != null and p.id.begins_with("PE"), "its passives must all be PE passives")
	for move: EnemyMove in e.attacks + e.casts:
		if move == null or move.skill == null:
			_bad("has a move without a skill")
			continue
		_need(move.skill.id.begins_with("SE"), "%s isn't an enemy skill" % move.skill.name)
		_need(move.skill.is_attack() == e.attacks.has(move), "%s is in the wrong list" % move.skill.name)
		_need(not move.always_first or move.uses_per_turn > 0, "%s is always first, so it needs a limit per turn" % move.skill.name)
		_need(move.value > 0 or move.when in [EnemyMove.When.ALWAYS, EnemyMove.When.ROUND_ONE], "%s needs a value for its condition" % move.skill.name)


func _check_encounter(f: EncounterData) -> void:
	_need(f.enemies.size() >= 1 and f.enemies.size() <= 5 and not f.enemies.has(null), "needs 1 to 5 enemies")
	_need(f.spots.is_empty() or f.spots.size() == f.enemies.size(), "needs one spot per enemy, or none at all")


func _check_item(item: ItemData) -> void:
	_need(item.flavor != "", "has no flavor text")
	_need(item.cost > 0, "has no shop cost")
	if item is ConsumableData:
		var c := item as ConsumableData
		_check_effects(c.effects)
		_need(not c.effects.is_empty(), "does nothing")
		return
	for p in (item as EquipmentData).passives:
		if p == null or not p.id.begins_with("PI"):
			_bad("its passives must all be PI passives")
		elif item is AccessoryData:
			_need(p.trigger == AccessoryData.TRIGGERS[(item as AccessoryData).type], "%s doesn't trigger when this accessory type should" % p.name)
	_need(not item is AccessoryData or not (item as AccessoryData).passives.is_empty(), "an accessory needs a passive")


func _check_rules(r: GameRules) -> void:
	_need(r.normal_attack != null and r.normal_attack.id == "SH001", "the normal attack must be SH001")
	_need(r.base_special.size() == Stats.Special.size(), "needs a starting value for every special stat")
	_need(r.weapon_stats.size() == WeaponData.Type.size(), "needs a stat for every weapon type")
	_need(r.armor.size() == ArmorData.Type.size(), "needs rules for every armor type")
	_need(not r.difficulties.is_empty(), "has no difficulties")


## Makes sure broken entries are caught. Returns how many weren't.
func _test_the_checks() -> int:
	var missed := 0
	var breaks := {
		"SH002": {"cost": 9}, "SH003": {"text": "Deal 150% of Power."}, "SH007": {"text": "Gain {e7}."}, "SE002": {"cost": 2},
		"PC001": {"trigger": PassiveData.Trigger.ALWAYS}, "ST001": {"per_stack": 0}, "CB001": {"type": -1}, "CH001": {"starting_class": null},
		"EN001": {"basic_attack": Database.find("SE002")}, "FT001": {"enemies": [] as Array[EnemyData]}, "IW001": {"cost": 0},
		"IX003": {"type": AccessoryData.Type.BELT}, "EN002": {"id": "XX001"}, "EN003": {"id": "SH099"},
	}
	var real := _problems
	for id: String in breaks:
		var copy := Database.find(id).duplicate() as DbEntry
		for key: String in breaks[id]:
			copy.set(key, breaks[id][key])
		_problems = []
		_at = id
		_check_entry(copy)
		if _problems.is_empty():
			printerr("PROBLEM: the checks missed a broken %s" % id)
			missed += 1
	_problems = real
	return missed
