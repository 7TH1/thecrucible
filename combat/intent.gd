class_name Intent
extends RefCounted
## One attack an enemy has declared for this round.

var id := 0
var enemy: CombatUnit
var skill: SkillData
var move: EnemyMove ## The line of the enemy's move list it came from. Null for its basic attack.
var round_declared := 0
var targets: Array[CombatUnit] = []
var live := true ## False once it has landed, been matched, locked or cancelled.
var claimed_by := -1 ## Id of the queued attack that will match it.


func hits_everyone() -> bool:
	return skill.hits_everyone()


## The basic attack can't be locked, nor can a move the enemy hasn't used since it was last locked.
func can_be_locked() -> bool:
	return live and skill.can_be_locked and move != null and not enemy.locked.has(move)


## How dangerous it looks, for picking one when the player clicks the enemy instead of an attack.
func threat() -> int:
	return (skill.stamina_drain + 1) * targets.size()
