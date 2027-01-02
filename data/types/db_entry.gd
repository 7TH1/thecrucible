class_name DbEntry
extends Resource
## What every database entry has in common. See data/README.md for the ID letters and the standards.

enum Readiness { PLACEHOLDER, DRAFT, FINAL }

## Two letters and three digits, such as SH001. Never change it and never reuse it.
@export var id := ""
@export var name := ""
## What the player reads. Numbers are written as tokens such as {damage}, so they can't go out of date.
## data/README.md lists the tokens.
@export_multiline var text := ""
## Placeholder: made up to fill the gap. Draft: waiting for review. Final: approved.
@export var readiness := Readiness.PLACEHOLDER
## Notes for ourselves. The player never sees them.
@export_multiline var notes := ""


## The text with its numbers filled in.
func describe() -> String:
	return text.format(_tokens())


func _tokens() -> Dictionary:
	return {}


## Tokens for a list of effects: {e1} is the amount of the first one, and {status1} explains the status it gives.
static func _effect_tokens(effects: Array[SkillEffect]) -> Dictionary:
	var tokens := {}
	for i in effects.size():
		if effects[i] == null:
			continue
		tokens["e%d" % (i + 1)] = effects[i].amount_text()
		if effects[i] is StatusEffect and (effects[i] as StatusEffect).status != null:
			tokens["status%d" % (i + 1)] = (effects[i] as StatusEffect).status.describe()
	return tokens
