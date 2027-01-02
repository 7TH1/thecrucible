class_name SkillData
extends DbEntry
## SH: a hero's active skill. SE: an enemy's attack, buff or debuff.

## Attacks are queued and fought on End Turn. Instants work at once.
enum Kind { ATTACK, INSTANT }
## Seen from whoever uses it, so an enemy's foes are the heroes.
enum Target { FOE, DECLARED_ATTACK, ALLY, OTHER_ALLY, SELF, ALL_ALLIES, ALL_FOES }
enum DamageType { NORMAL, CRUSH }

@export var kind := Kind.ATTACK
## What the player clicks. An attack on a DECLARED_ATTACK clashes with it.
@export var target := Target.FOE
## How many targets can be picked. Only attacks can have more than 1.
@export_range(1, 5) var max_targets := 1
## Action points. Enemies don't pay any, so leave it at 0 for them.
@export_range(0, 5) var cost := 2
## Turns it rests after use: 0 works every turn, 1 every other turn. An enemy's cooldown is in its move list instead.
@export_range(0, 9) var cooldown := 0
@export var icon: Texture2D

@export_group("Attack")
## Percent of each stat added to the damage.
@export var scaling: Dictionary[Stats.Primary, int] = {}
## Damage and Stamina drain are split evenly across the hits. Each hit rolls its own dodge, block and crit.
@export_range(1, 10) var hit_count := 1
## Crush also breaks through shields: health takes half the hit or the overflow, whichever is more.
@export var damage_type := DamageType.NORMAL
@export var stamina_drain := 25
## Share of the Stamina drain that gets through a full shield.
@export_range(0, 100, 1, "suffix:%") var drain_through_shield := 0
## Stamina drain against an unguarded target.
@export_range(100, 300, 1, "suffix:%") var unguarded_drain := 100

@export_group("Spends stacks for damage")
@export var spends: StatusData
## On: spends the target's stacks. Off: spends the user's own.
@export var spends_targets_stacks := false
## Damage added per stack, as percent of each stat.
@export var per_stack_scaling: Dictionary[Stats.Primary, int] = {}
## Flat damage added per stack.
@export var per_stack_damage := 0

@export_group("Effects")
## An instant does these to each target, in order. An attack does them to whoever it hits.
@export var effects: Array[SkillEffect] = []

@export_group("Learning and locking")
## Level in the class needed to pick this skill.
@export_range(1, 10) var class_level := 1
## Every enemy's basic attack has this off, so Lock can never leave it with nothing to do.
@export var can_be_locked := true


func is_attack() -> bool:
	return kind == Kind.ATTACK


func is_hero_skill() -> bool:
	return id.begins_with("SH")


## Clashes with declared attacks the player picks, such as Flame War.
func clashes() -> bool:
	return is_attack() and target == Target.DECLARED_ATTACK


func is_multi() -> bool:
	return is_attack() and (max_targets > 1 or target == Target.DECLARED_ATTACK)


func hits_everyone() -> bool:
	return target == Target.ALL_FOES


func is_breaker() -> bool:
	return drain_through_shield > 0


func _tokens() -> Dictionary:
	var tokens := _effect_tokens(effects)
	tokens.merge({"damage": Stats.shares_text(scaling), "targets": str(max_targets), "hits": str(hit_count),
		"drain": str(stamina_drain), "per_stack": Stats.shares_text(per_stack_scaling)})
	if spends != null:
		tokens["max_stacks"] = str(spends.max_stacks)
	return tokens
