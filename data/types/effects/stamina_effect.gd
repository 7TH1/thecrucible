class_name StaminaEffect
extends SkillEffect
## Restores Stamina.

@export var amount := 20


func amount_text() -> String:
	return str(amount)
