class_name EnemyMove
extends Resource
## One line of an enemy's move list: what it can do, when, and to whom.

enum When {
	ALWAYS,
	ROUND_ONE,
	EVERY_N_ROUNDS, ## Rounds 3, 6, 9 and so on when value is 3.
	BELOW_HEALTH, ## Below value percent of its maximum health.
}
enum Aim { RANDOM, LOWEST_HEALTH, HIGHEST_HEALTH, LOWEST_STAMINA, HIGHEST_POWER }

@export var skill: SkillData
@export var when := When.ALWAYS
## The number that "when" needs, if any.
@export var value := 0
## Rounds it rests after being used. Lock adds its own rest on top.
@export_range(0, 9) var cooldown := 0
## Most times per round. 0 means no limit.
@export_range(0, 5) var uses_per_turn := 0
@export var aim := Aim.RANDOM
## Comes before everything else whenever it's allowed, even in a random list. Give it a limit per turn.
@export var always_first := false
## How often a random list picks it, compared to the other moves.
@export_range(1, 20) var weight := 1
