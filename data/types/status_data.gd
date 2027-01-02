class_name StatusData
extends DbEntry
## ST: a buff, debuff or other condition. Stacks of it sit on a fighter.

enum Kind { BUFF, DEBUFF, UNIQUE }
enum Affects { NOTHING, PRIMARY_STAT, SPECIAL_STAT, DAMAGE_DEALT, DAMAGE_TAKEN }
enum Unit { FLAT, PERCENT }
enum Hurts { NEVER, END_OF_COMBAT, AFTER_EACH_ACTION }
enum Fades { NEVER, START_OF_OWNERS_TURN, END_OF_COMBAT, WHEN_IT_TRIGGERS }
## Rules that numbers alone can't describe.
## CANT_CAST: the enemy loses its next casts. NEXT_COUNTER_CRITS: as it says.
## OVERCHARGE: doubles the limit of linked_status. When it fades, all of linked_status goes too.
enum Rule { NONE, CANT_CAST, NEXT_COUNTER_CRITS, OVERCHARGE }

@export var kind := Kind.BUFF
## Shown under a fighter, where space is tight.
@export var short_name := ""
@export var color := Color("5b5f80")
@export var icon: Texture2D
## 0 means no maximum. With 1, the status is simply on or off and shows no number.
@export_range(0, 99) var max_stacks := 0

@export_group("Changes a number")
@export var affects := Affects.NOTHING
@export var primary_stat := Stats.Primary.POWER
@export var special_stat := Stats.Special.ACCURACY
## Added for each stack. Negative numbers lower it.
@export var per_stack := 0
## Only matters for primary stats. Flat adds points, percent adds a share of the stat.
@export var unit := Unit.FLAT
## The most all stacks together can add or take away. 0 uses the caps in data/game_rules.tres.
@export var limit := 0

@export_group("Deals damage")
## Deals its stacks as Pure damage, which ignores shields.
@export var hurts := Hurts.NEVER

@export_group("Fades")
@export var fades := Fades.START_OF_OWNERS_TURN
## Share of the stacks left after fading, rounded down.
@export_range(0, 100, 1, "suffix:%") var kept := 50

@export_group("Special rule")
@export var rule := Rule.NONE
@export var linked_status: StatusData


func is_switch() -> bool:
	return max_stacks == 1


func after_fading(stacks: int) -> int:
	return floori(stacks * kept / 100.0)


## The primary stat boosts share one rule: Up is capped, and Down stops at a minimum.
func is_flat_boost() -> bool:
	return affects == Affects.PRIMARY_STAT and unit == Unit.FLAT


func cap() -> int:
	if limit > 0:
		return limit
	return Database.rules.primary_boost_cap if affects == Affects.PRIMARY_STAT else Database.rules.special_boost_cap


func _tokens() -> Dictionary:
	return {"per_stack": "%+d" % per_stack, "limit": "%+d" % (cap() * signi(per_stack)), "lost": "%d%%" % (100 - kept),
		"max": str(max_stacks), "floor": str(Database.rules.primary_down_floor)}
