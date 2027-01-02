class_name Roster
extends RefCounted
## Characters, classes, enemies and formations. Numbers follow the design doc.
## Enemy numbers are placeholders at reference strength 1.0 and scale with level and difficulty.

const STATS: Array[String] = ["power", "will", "perception", "speed", "skill"]
const MAX_LEVEL := 20

## Characters only have bases, in the order of STATS: 10 each plus 13 points, with +5 in one stat and +1 in another.
const CHARACTERS := {
	"dez": {"name": "Dez", "archetype": "Powerhouse", "bio": "Raid leader who yelled through every wipe.", "class": "moderator",
		"hp": 54.0, "base": [15, 13, 11, 12, 12],
		"colors": ["b5483a", "3a2a2a", "e0b089"]},
	"wren": {"name": "Wren", "archetype": "Protector", "bio": "Shut the door one winter and never logged off.", "class": "shut_in",
		"hp": 56.0, "base": [11, 15, 11, 12, 14],
		"colors": ["4b6a8f", "6b4a34", "f0cfb0"]},
	"kit": {"name": "Kit", "archetype": "Speedster", "bio": "Duelist who lived for the rematch and the argument.", "class": "troll",
		"hp": 44.0, "base": [12, 11, 12, 15, 13],
		"colors": ["5f8f4b", "d9a441", "c98f66"]},
	"odette": {"name": "Odette", "archetype": "Trickster", "bio": "Read every thread, posted in none.", "class": "lurker",
		"hp": 48.0, "base": [11, 11, 12, 14, 15],
		"colors": ["6a4b8f", "1f1f2e", "8a5a3c"]},
	"sunny": {"name": "Sunny", "archetype": "Healer", "bio": "Guild healer who knew everyone's birthday.", "class": "superfan",
		"hp": 48.0, "base": [11, 13, 15, 12, 12],
		"colors": ["e08aa8", "f2d16b", "f3d2b3"]},
}

## All growths come from the class: percent per level, so 150 adds 1.5.
const CLASSES := {
	"moderator": {"name": "Moderator", "text": "Stacks Warnings, then drops the Ban Hammer.",
		"hp_growth": 4.4, "growth": [150, 110, 45, 35, 80], "special": {"crit": 5},
		"skills": ["warn", "ban_hammer", "purge", "mute", "slow_mode", "power_trip"],
		"passives": "Made an Example: a Ban Hammer kill warns every other enemy.\nThick-Skinned: 25% of Will is added to Block."},
	"shut_in": {"name": "Shut-In", "text": "Builds walls and Pent Up, then lets it all out.",
		"hp_growth": 4.6, "growth": [45, 150, 60, 30, 135], "special": {},
		"skills": ["close_the_door", "thick_skin", "share_the_wall", "door_slam", "deep_breath", "outburst"],
		"passives": "Padded Room: gain 3 Fortify when a shield absorbs a whole hit.\nUnbothered: 25% of Will is added to Effect Resist."},
	"troll": {"name": "Troll", "text": "Baits enemies into attacking, then counters.",
		"hp_growth": 3.4, "growth": [65, 40, 65, 150, 100], "special": {"dodge": 15, "counter": 20, "counter_damage": 30, "crit": 5},
		"skills": ["bait", "smug", "slippery", "hot_take", "cheap_shot", "got_em", "flame_war"],
		"passives": "Can't Touch This: can still counter after dodging.\nToo Fast: 25% of Speed is added to Dodge."},
	"lurker": {"name": "Lurker", "text": "Poisons, locks attacks and opens gaps for the team.",
		"hp_growth": 3.8, "growth": [30, 60, 65, 115, 150], "special": {},
		"skills": ["toxic", "spread_the_word", "call_out", "left_on_read", "shadowban", "subtweet"],
		"passives": "Paper Trail: an enemy hit through an Opening gains 5 Poison.\nHard to Ignore: 25% of Skill is added to Effect Chance."},
	"superfan": {"name": "Superfan", "text": "Heals and hypes the team for one huge turn.",
		"hp_growth": 3.8, "growth": [20, 105, 150, 60, 85], "special": {},
		"skills": ["patch_up", "group_hug", "hype", "crowd_cheer", "main_event", "touch_grass", "good_eye"],
		"passives": "Good Vibes: every hero you heal gains 5 Power Up.\nOverflowing Support: half of Patch Up's excess healing becomes shield."},
	"outcast": {"name": "Outcast", "text": "No growths and no tricks. For testing.",
		"hp_growth": 0.0, "growth": [0, 0, 0, 0, 0], "special": {}, "skills": [], "passives": ""},
}

## Starting special stats for every unit, in percent.
const BASE_SPECIAL := {
	"accuracy": 100, "dodge": 5, "counter": 5, "counter_damage": 110, "block": 5, "crit": 5, "crit_avoid": 0,
	"crit_damage": 110, "effect_chance": 100, "effect_resist": 0,
}

## attacks: the types this enemy can declare. casts: what it can cast at the start of the round.
const ENEMIES := {
	"mannequin": {"name": "Mannequin", "hp": 50, "power": 16, "skill": 16, "speed": 20, "stamina": 60, "intents": 1,
		"attacks": ["single"], "casts": ["power_up", "weaken"], "cast_count": 1, "cast_every": 3, "color": "d8c7a8"},
	"marionette": {"name": "Marionette", "hp": 42, "power": 14, "skill": 14, "speed": 28, "stamina": 60, "intents": 1,
		"attacks": ["single"], "casts": ["power_up", "bleed"], "cast_count": 1, "cast_every": 3, "color": "c9785f"},
	"hammerhand": {"name": "Hammerhand", "hp": 58, "power": 17, "skill": 14, "speed": 12, "stamina": 60, "intents": 1,
		"attacks": ["breaker"], "casts": ["shield"], "cast_count": 1, "cast_every": 3, "color": "8a8f98"},
	"hex_doll": {"name": "Hex Doll", "hp": 42, "power": 14, "skill": 18, "speed": 18, "stamina": 60, "intents": 1,
		"attacks": ["single", "area"], "casts": ["poison", "weaken"], "cast_count": 1, "cast_every": 2, "color": "7d5a94"},
	# For testing: the Mannequin's numbers, but it never casts.
	"dummy": {"name": "Dummy", "hp": 50, "power": 16, "skill": 16, "speed": 20, "stamina": 60, "intents": 1,
		"attacks": ["single"], "casts": [], "cast_count": 0, "cast_every": 1, "color": "c2a36b"},
	"seamstress": {"name": "The Seamstress", "hp": 110, "power": 18, "skill": 16, "speed": 21, "stamina": 120, "intents": 2,
		"attacks": ["single", "multi"], "breaker_each_round": true, "casts": ["shield", "poison", "power_up"], "cast_count": 1, "cast_every": 2,
		"special": {"effect_resist": 10}, "color": "b03a5b", "scale": 1.25},
	"curator": {"name": "The Curator", "hp": 260, "power": 17, "skill": 16, "speed": 20, "stamina": 200, "intents": 5,
		"attacks": ["single", "single", "single", "multi", "area"], "breaker_each_round": true,
		"casts": ["shield", "poison", "power_up", "weaken"], "cast_count": 2, "cast_every": 1,
		"special": {"effect_resist": 20}, "color": "c9a227", "scale": 1.6},
}

const FORMATIONS := {
	"normals": {"name": "Five normal enemies", "enemies": ["mannequin", "marionette", "hammerhand", "hex_doll", "mannequin"]},
	"dummies": {"name": "Five dummies", "enemies": ["dummy", "dummy", "dummy", "dummy", "dummy"]},
	"elite": {"name": "Elite and three normals", "enemies": ["seamstress", "mannequin", "marionette", "hex_doll"]},
	"boss": {"name": "Boss: The Curator", "enemies": ["curator"]},
}

const DIFFICULTIES := {
	"easy": {"name": "Easy", "scale": 0.5},
	"normal": {"name": "Normal", "scale": 0.65},
	"hard": {"name": "Hard", "scale": 0.85},
}


## How strong enemies are at this level, where 1.0 suits heroes with an average stat of about 20.
## The start of 11.5 keeps simulated win rates close to what they were before all growths came from classes.
static func level_scale(level: int) -> float:
	return (11.5 + 0.8 * (level - 1)) / 20.0


static func make_hero(char_id: String, class_id: String, level: int) -> CombatUnit:
	var c: Dictionary = CHARACTERS[char_id]
	var k: Dictionary = CLASSES[class_id]
	var u := CombatUnit.new()
	u.is_hero = true
	u.type_id = char_id
	u.class_id = class_id
	u.display_name = c.name
	u.level = level
	var ups := level - 1
	u.max_hp = floori(c.hp + ups * k.hp_growth + 0.0001)
	for i in STATS.size():
		var growth: float = k.growth[i] / 100.0
		u.stats[STATS[i]] = floori(c.base[i] + ups * growth + 0.0001)
	u.special = BASE_SPECIAL.duplicate()
	for key: String in k.special:
		u.special[key] += k.special[key]
	match class_id:
		"moderator": u.special.block += floori(u.stats.will * 0.25)
		"shut_in": u.special.effect_resist += floori(u.stats.will * 0.25)
		"troll": u.special.dodge += floori(u.stats.speed * 0.25)
		"lurker": u.special.effect_chance += floori(u.stats.skill * 0.25)
	u.skills = [SkillDB.BASIC]
	for id: String in k.skills:
		u.skills.append(id)
	u.max_stamina = 100
	u.reset()
	return u


static func make_enemy(enemy_id: String, level: int, difficulty: String) -> CombatUnit:
	var e: Dictionary = ENEMIES[enemy_id]
	# 1.53 is where simulated teams won about half their fights, so difficulty 1.0 is an even match.
	var avg := level_scale(level)
	var strength: float = avg * 1.53 * DIFFICULTIES[difficulty].scale
	var u := CombatUnit.new()
	u.type_id = enemy_id
	u.display_name = e.name
	u.level = level
	u.max_hp = roundi(e.hp * strength)
	u.stats = {"power": roundi(e.power * strength), "will": roundi(e.skill * strength), "perception": 0,
		"speed": roundi(e.speed * avg), "skill": roundi(e.skill * strength)}
	u.special = BASE_SPECIAL.duplicate()
	var bonus: Dictionary = e.get("special", {})
	for key: String in bonus:
		u.special[key] += bonus[key]
	u.max_stamina = e.stamina
	u.reset()
	return u
