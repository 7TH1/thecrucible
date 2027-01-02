class_name Stats
## The names of every stat. Data files store these as numbers, so only ever add new ones at the end of a list.

enum Primary { POWER, WILL, PERCEPTION, SPEED, SKILL }
enum Special { ACCURACY, DODGE, COUNTER, COUNTER_DAMAGE, BLOCK, CRIT, CRIT_AVOID, CRIT_DAMAGE, EFFECT_CHANCE, EFFECT_RESIST }

const PRIMARY_NAMES: Array[String] = ["Power", "Will", "Perception", "Speed", "Skill"]
const SPECIAL_NAMES: Array[String] = ["Accuracy", "Dodge", "Counter", "Counter Damage", "Block", "Crit Chance",
	"Crit Avoid", "Crit Damage", "Effect Chance", "Effect Resist"]


## {POWER: 50, WILL: 60} becomes "50% of Power plus 60% of Will".
static func shares_text(scaling: Dictionary[Primary, int]) -> String:
	var parts := PackedStringArray()
	for key in scaling:
		parts.append("%d%% of %s" % [scaling[key], PRIMARY_NAMES[key]])
	return " plus ".join(parts)
