class_name Intent
extends RefCounted
## One attack an enemy has declared for this round.

const TYPES := {
	"single": {"name": "Attack", "share": 1.0, "drain": 25, "count": 1},
	"multi": {"name": "Multi", "share": 0.75, "drain": 18, "count": 2},
	"area": {"name": "Area", "share": 0.5, "drain": 12, "count": 3},
	"breaker": {"name": "Breaker", "share": 0.6, "drain": 70, "count": 1},
}

var id := 0
var enemy: CombatUnit
var type := "single"
var targets: Array[CombatUnit] = []
var live := true ## False once it has landed, been matched, locked or cancelled.
var locked := false
var claimed_by := -1 ## Id of the queued attack that will match it.


func share() -> float:
	return TYPES[type].share


func drain() -> float:
	return TYPES[type].drain


func hits_everyone() -> bool:
	return type == "area"
