# The game databases

Every skill, enemy, item and so on is one file in this folder. Double-click it in Godot's FileSystem panel and change
it in the Inspector. Hover over any setting there to see what it does.

## ID cheatsheet

Two letters and three digits. An ID never changes and is never reused, even if the entry is deleted.

| Letters | What | Folder |
|---|---|---|
| `SH` | Skill, hero | `skills` |
| `SE` | Skill, enemy | `skills` |
| `PC` | Passive, class | `passives` |
| `PG` | Passive, generic | `passives` |
| `PI` | Passive, item | `passives` |
| `PH` | Passive, character (none yet) | `passives` |
| `PE` | Passive, enemy | `passives` |
| `ST` | Status | `statuses` |
| `CB` | Class, base | `classes` |
| `CP` | Class, prestige (none yet) | `classes` |
| `CH` | Character | `characters` |
| `EN` | Enemy, normal | `enemies` |
| `EE` | Enemy, elite | `enemies` |
| `EB` | Enemy, boss | `enemies` |
| `FT` | Encounter (fight) | `encounters` |
| `IC` | Item, consumable | `items` |
| `IW` | Item, weapon | `items` |
| `IA` | Item, armor | `items` |
| `IX` | Item, accessory | `items` |

`game_rules.tres` has no ID. It holds the numbers that apply to the whole game: caps, armor types, the stat each weapon
type uses, difficulties and so on.

## Adding an entry

1. Right-click the most similar file, choose Duplicate, and name it `ID_name.tres` with the next free number, such as
   `SH034_new_skill.tres`.
2. Open it and change `id`, `name` and the rest. Before you edit a list inside it (effects, moves), right-click its
   entries and choose Make Unique. Files such as a status or a skill are shared on purpose, so leave those alone.
3. Link it from where it's used, such as a class's `starter_skills`. Drag the file there, or pick it with Load.
4. Run the check: `godot --headless --path . -s tests/test_database.gd`. It names every missing or impossible value.

## Standards

- **Links are picked, never typed.** An enemy's move list holds the skill itself, not its name.
- **Scaling is a percentage of a stat.** 50% of Skill is `Skill: 50`.
- **No numbers in descriptions.** Write a token and the game fills it in (see below).
- **Readiness:** placeholder is made up to fill a gap, draft is waiting for review, final is approved.
- **Cooldown** counts the turns something rests: 0 works every turn, 1 every other turn.
- **New names go at the end.** Files store a stat, trigger or type as its position in the list in `data/types`, so
  adding one in the middle would change every file after it.

## Tokens for descriptions

| Token | Becomes | Works in |
|---|---|---|
| `{damage}` | "50% of Power plus 60% of Will" | skills |
| `{targets}` `{hits}` `{drain}` | the number of targets or hits, or the Stamina drain | skills |
| `{per_stack}` | what each spent stack adds, such as "50% of Power" | skills |
| `{e1}` `{e2}` | the amount of the first or second effect | skills, passives, consumables |
| `{status1}` `{status2}` | the description of the status that effect gives | skills, passives, consumables |
| `{convert1}` | "25% of Will" | passives |
| `{health}` `{stamina}` | bonus to the maximum | passives |
| `{per_stack}` `{limit}` `{lost}` `{max}` `{floor}` | the status's own numbers | statuses |

Weapons, armor and accessories describe themselves from their stats and passives, so their `text` can stay empty.

## How a few things work

**Enemy move lists.** An enemy uses the first move in `attacks` that's allowed: its condition holds, it isn't resting
and it's under its limit per turn. A boss carries on down the list, and starts over, until `attack_count` is filled. If
nothing is allowed, it uses `basic_attack`. Set `attack_order` to Random to draw from the list by `weight` instead.
`casts` works the same way for buffs and debuffs.

**Lock.** It cancels a declared attack, leaves an Opening this turn, and keeps the enemy from using that move for the
Lock's number of turns after this one. The basic attack can't be locked, and a move can't be locked again until the
enemy has used it. In a Random list, a locked move's share goes to the basic attack.

**Hit count.** Damage and Stamina drain are split evenly across the hits. Each hit rolls its own dodge, block and crit.
Effects, counters and Bleed still happen once per attack.

**Up and Down boosts.** Primary stats: 1 point per stack, at most doubling the stat, and never below 10 from Down
boosts. Special stats: 1% per stack, at most 100%. Dodge, Block and Counter still stop at 75%. Skill Up doesn't add to
how much Skill Up you give.
Damage Up and Damage Down change all damage dealt by 1% per stack, up to +100% and down to -50%. The -50% is shared with
Weaken.

**Weapons.** `damage_bonus` adds that percentage of the weapon type's stat to every attack, counting the weapon's own
stat bonus. Poison and Bleed don't get it.

**Accessories.** The type decides when the passives trigger: earring at the start of battle, necklace at the start of
your turn, ring when you hit, belt when you're hit, backpack after a win.

**Trying gear.** There is no gear menu yet. Open a character and pick something under Starting gear. Gear their class
doesn't allow is ignored in a fight.

**Not working in the game yet:** using consumables, shops, picking skills on level up, multiclassing, prestige classes
and generic passives. Their entries are ready for when those are built.
