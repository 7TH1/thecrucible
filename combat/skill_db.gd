class_name SkillDB
extends RefCounted
## Every skill in the demo, as data. Numbers follow the design doc.
##
## kind:   "attack" is queued and fought on End Turn. "instant" resolves at once.
## target: what the player clicks. "enemy", "intent", "ally", "other_ally", "self", "all_allies", "all_enemies".
## every:  1 = every turn, 2 = every other turn, 3 = every third turn.
## power/will/speed/skill/perception: share of that stat added to an attack's damage.
## bleed:  share of Skill added as Bleed when an attack hits, unless it's resisted.

const BASIC := "normal_attack"

const SKILLS := {
	"normal_attack": {
		"name": "Normal Attack", "cost": 2, "kind": "attack", "target": "enemy", "power": 1.0, "drain": 25,
		"text": "Deal 100% of Power. The only skill you can use more than once per turn."},

	# --- Moderator ---
	"warn": {
		"name": "Warn", "cost": 2, "kind": "attack", "target": "enemy", "power": 1.0, "drain": 25, "warning": 1,
		"text": "Deal 100% of Power and give the target 1 Warning (3 at most)."},
	"ban_hammer": {
		"name": "Ban Hammer", "cost": 3, "kind": "attack", "target": "enemy", "power": 1.5, "per_warning": 0.5,
		"drain": 50, "crush": true, "every": 2,
		"text": "Crush. Deal 150% of Power, plus 50% per Warning, using them up. Drains double Stamina. If it defeats the target, every other enemy gets 1 Warning."},
	"purge": {
		"name": "Purge", "cost": 3, "kind": "attack", "target": "enemy", "power": 0.6, "drain": 15, "enemies": 3,
		"warning": 1, "every": 3,
		"text": "Attack up to 3 enemies of your choice for 60% of Power and give each 1 Warning."},
	"mute": {
		"name": "Mute", "cost": 2, "kind": "instant", "target": "enemy", "every": 2, "effect": "silence", "resistable": true,
		"text": "Silence an enemy: it can't cast its next buffs or debuffs."},
	"slow_mode": {
		"name": "Slow Mode", "cost": 2, "kind": "instant", "target": "enemy", "stack": "slow", "skill_share": 0.5, "resistable": true,
		"text": "Add Slow equal to 50% of Skill. Each stack lowers Speed by 2%."},
	"power_trip": {
		"name": "Power Trip", "cost": 2, "kind": "instant", "target": "self", "stack": "power_up", "skill_share": 0.5,
		"text": "Gain Power Up equal to 50% of Skill. Each stack adds 3% damage, up to 100%."},

	# --- Shut-In ---
	"close_the_door": {
		"name": "Close the Door", "cost": 2, "kind": "instant", "target": "self", "shield": 1.0, "pent_from_shield": true,
		"text": "Shield yourself for 100% of Will and gain as much Pent Up."},
	"thick_skin": {
		"name": "Thick Skin", "cost": 2, "kind": "instant", "target": "self", "stack": "fortify", "skill_share": 0.5, "pent_from_stack": true,
		"text": "Gain Fortify equal to 50% of Skill and as much Pent Up. Each Fortify means 2% less damage taken."},
	"share_the_wall": {
		"name": "Share the Wall", "cost": 2, "kind": "instant", "target": "other_ally", "shield": 0.8,
		"text": "Shield another hero for 80% of Will."},
	"door_slam": {
		"name": "Door Slam", "cost": 2, "kind": "attack", "target": "enemy", "power": 0.5, "will": 0.6, "drain": 25,
		"text": "Deal 50% of Power plus 60% of Will."},
	"deep_breath": {
		"name": "Deep Breath", "cost": 1, "kind": "instant", "target": "self", "stamina": 20,
		"text": "Restore 20 Stamina to yourself."},
	"outburst": {
		"name": "Outburst", "cost": 3, "kind": "attack", "target": "enemy", "power": 1.0, "uses_pent_up": true, "drain": 35,
		"text": "Deal 100% of Power plus all of your Pent Up, which is used up. Your shield stays."},

	# --- Troll ---
	"bait": {
		"name": "Bait", "cost": 1, "kind": "instant", "target": "intent", "effect": "bait",
		"text": "Pull one declared attack onto yourself without clashing. You are unguarded unless you match it."},
	"smug": {
		"name": "Smug", "cost": 2, "kind": "instant", "target": "self", "stack": "smug", "skill_share": 0.5,
		"text": "Gain Smug equal to 50% of Skill. Each stack adds 2% Counter (75% at most)."},
	"slippery": {
		"name": "Slippery", "cost": 2, "kind": "instant", "target": "self", "stack": "slippery", "skill_share": 0.5,
		"text": "Gain Slippery equal to 50% of Skill. Each stack adds 2% Dodge (75% at most)."},
	"hot_take": {
		"name": "Hot Take", "cost": 2, "kind": "attack", "target": "enemy", "power": 0.7, "speed": 0.3, "drain": 25,
		"text": "Deal 70% of Power plus 30% of Speed."},
	"cheap_shot": { # Placeholder, so there is a way to cause Bleed
		"name": "Cheap Shot", "cost": 2, "kind": "attack", "target": "enemy", "power": 0.5, "bleed": 0.75, "drain": 15,
		"text": "Deal 50% of Power and add Bleed equal to 75% of Skill. Bleed deals its stacks as Pure damage after each action in combat, then loses 25%."},
	"got_em": {
		"name": "Got 'Em", "cost": 1, "kind": "instant", "target": "self", "effect": "got_em",
		"text": "Your next counter this round is a critical hit."},
	"flame_war": {
		"name": "Flame War", "cost": 3, "kind": "attack", "target": "enemy", "power": 0.6, "drain": 15, "clashes": 3, "every": 3,
		"text": "Clash with up to 3 declared attacks of your choice for 60% of Power each."},

	# --- Lurker ---
	"toxic": {
		"name": "Toxic", "cost": 2, "kind": "instant", "target": "enemy", "stack": "poison", "skill_share": 0.75, "resistable": true,
		"text": "Add Poison equal to 75% of Skill. Poison deals its stacks as Pure damage at the end of combat, then halves."},
	"spread_the_word": {
		"name": "Spread the Word", "cost": 3, "kind": "instant", "target": "all_enemies", "stack": "poison", "skill_share": 0.4, "resistable": true,
		"text": "Add Poison equal to 40% of Skill to every enemy."},
	"call_out": {
		"name": "Call Out", "cost": 2, "kind": "instant", "target": "enemy", "effect": "detonate",
		"text": "Detonate an enemy's Poison: deal 2.5 times its stacks as Pure damage now, then remove it."},
	"left_on_read": {
		"name": "Left on Read", "cost": 3, "kind": "instant", "target": "intent", "effect": "lock", "turns": 1, "every": 2, "resistable": true,
		"text": "Lock one declared attack this turn. It is cancelled and leaves an Opening."},
	"shadowban": {
		"name": "Shadowban", "cost": 4, "kind": "instant", "target": "intent", "effect": "lock", "turns": 2, "every": 3, "resistable": true,
		"text": "Lock one declared attack, and one more next turn. Each leaves an Opening."},
	"subtweet": {
		"name": "Subtweet", "cost": 2, "kind": "attack", "target": "enemy", "power": 0.6, "skill": 0.4, "drain": 25,
		"text": "Deal 60% of Power plus 40% of Skill."},

	# --- Superfan ---
	"patch_up": {
		"name": "Patch Up", "cost": 2, "kind": "instant", "target": "ally", "heal": 1.0,
		"text": "Heal a hero for 100% of Perception. They gain 5 Power Up, and half of any excess becomes shield."},
	"group_hug": {
		"name": "Group Hug", "cost": 3, "kind": "instant", "target": "all_allies", "heal": 0.6,
		"text": "Heal every hero for 60% of Perception. They gain 5 Power Up."},
	"hype": {
		"name": "Hype", "cost": 2, "kind": "instant", "target": "ally", "stack": "power_up", "skill_share": 0.75,
		"text": "Give a hero Power Up equal to 75% of Skill. Each stack adds 3% damage, up to 100%."},
	"crowd_cheer": {
		"name": "Crowd Cheer", "cost": 3, "kind": "instant", "target": "all_allies", "stack": "power_up", "skill_share": 0.4,
		"text": "Give every hero Power Up equal to 40% of Skill."},
	"main_event": {
		"name": "Main Event", "cost": 2, "kind": "instant", "target": "all_allies", "effect": "main_event", "every": 3,
		"text": "Double every hero's Power Up this turn (up to 200% damage). When your next turn starts, all of it is gone."},
	"touch_grass": {
		"name": "Touch Grass", "cost": 1, "kind": "instant", "target": "ally", "effect": "cleanse", "stamina": 20,
		"text": "Halve a hero's Poison, Bleed and Weaken, and restore 20 Stamina."},
	"good_eye": {
		"name": "Good Eye", "cost": 2, "kind": "attack", "target": "enemy", "power": 0.4, "perception": 0.5, "drain": 25,
		"text": "Deal 40% of Power plus 50% of Perception."},
}

const STACK_NAMES := {
	"power_up": "Power Up", "weaken": "Weaken", "poison": "Poison", "fortify": "Fortify", "smug": "Smug",
	"slippery": "Slippery", "slow": "Slow", "pent_up": "Pent Up", "bleed": "Bleed",
}

const STACK_TEXT := {
	"power_up": "+3% damage per stack, up to +100%.",
	"weaken": "-2% damage dealt per stack, up to -50%.",
	"poison": "Deals its stacks as Pure damage at the end of combat, then halves.",
	"fortify": "-2% damage taken per stack, up to -50%.",
	"smug": "+2% Counter per stack.",
	"slippery": "+2% Dodge per stack.",
	"slow": "-2% Speed per stack, up to -50%.",
	"pent_up": "Fuel for Outburst.",
	"bleed": "Deals its stacks as Pure damage after each attack, reply, counter or double hit made, then loses 25%.",
}


static func get_skill(id: String) -> Dictionary:
	return SKILLS[id]


static func every(id: String) -> int:
	return int(SKILLS[id].get("every", 1))


static func is_attack(id: String) -> bool:
	return SKILLS[id].kind == "attack"
