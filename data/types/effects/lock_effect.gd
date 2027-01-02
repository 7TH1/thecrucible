class_name LockEffect
extends SkillEffect
## Cancels a declared attack, leaving an Opening this turn, then keeps the enemy from using that move again.
## The same move can't be locked again until the enemy has used it. The skill must target a DECLARED_ATTACK.

## Turns after this one that the move stays locked.
@export_range(0, 9) var turns := 1


func amount_text() -> String:
	return "1 turn" if turns == 1 else "%d turns" % turns
