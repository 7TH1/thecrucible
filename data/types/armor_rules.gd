class_name ArmorRules
extends Resource
## What one armor type does to whoever wears it.

@export var max_stamina := 10
@export var speed := 0
## Dodge can't go above this, whatever boosts it.
@export_range(0, 75, 1, "suffix:%") var dodge_limit := 75
