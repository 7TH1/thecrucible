class_name EncounterData
extends DbEntry
## FT: a fight, with its enemies from left to right.

@export var enemies: Array[EnemyData] = []
## Where each enemy stands, as x and depth on the right page. Leave empty for the usual spots.
@export var spots: Array[Vector2] = []
