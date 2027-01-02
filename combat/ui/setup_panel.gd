class_name SetupPanel
extends PanelContainer
## Pick three characters, a class for each, and the fight.

signal start
signal options_pressed
signal lobby_pressed

const HELP := "Enemies declare their attacks first. Queue your own attacks to match them: the enemy you strike must fight you instead of its target. Anyone hit without a match is unguarded and takes 50% more damage, enemies included. Buffs, heals and debuffs work at once. Press End Turn to play out your queue in order."

## Kept between fights.
static var config := {
	"team": [["dez", "moderator"], ["odette", "lurker"], ["sunny", "superfan"]],
	"level": 10, "formation": "normals", "difficulty": "easy",
}

var _characters: Array[OptionButton] = []
var _classes: Array[OptionButton] = []
var _details: Array[Label] = []


func _ready() -> void:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	add_child(rows)
	rows.add_child(UiStyle.label("The Crucible: combat test", 26))
	var help := UiStyle.label(HELP)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = 960
	rows.add_child(help)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	rows.add_child(columns)
	for slot in 3:
		columns.add_child(_hero_column(slot))
	var options := HBoxContainer.new()
	options.add_theme_constant_override("separation", 10)
	rows.add_child(options)
	options.add_child(UiStyle.label("Level"))
	options.add_child(_picker([1, 5, 10, 15, 20], ["1", "5", "10", "15", "20"], config.level, _set_option.bind("level")))
	options.add_child(UiStyle.label("Enemies"))
	options.add_child(_picker(Roster.FORMATIONS.keys(), _names(Roster.FORMATIONS), config.formation, _set_option.bind("formation")))
	options.add_child(UiStyle.label("Difficulty"))
	options.add_child(_picker(Roster.DIFFICULTIES.keys(), _names(Roster.DIFFICULTIES), config.difficulty, _set_option.bind("difficulty")))
	var lobby := UiStyle.button("Back to lobby", lobby_pressed.emit)
	lobby.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	lobby.custom_minimum_size = Vector2(130, 42)
	options.add_child(lobby)
	var more := UiStyle.button("Options", options_pressed.emit)
	more.custom_minimum_size = Vector2(110, 42)
	options.add_child(more)
	var go := UiStyle.button("Start fight", start.emit)
	go.custom_minimum_size = Vector2(170, 42)
	options.add_child(go)
	_refresh()


func _hero_column(slot: int) -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 311
	column.add_child(UiStyle.label("Hero %d" % (slot + 1), 17))
	var character := _picker(Roster.CHARACTERS.keys(), _names(Roster.CHARACTERS), config.team[slot][0], _set_character.bind(slot))
	var job := _picker(Roster.CLASSES.keys(), _names(Roster.CLASSES), config.team[slot][1], _set_class.bind(slot))
	_characters.append(character)
	_classes.append(job)
	column.add_child(character)
	column.add_child(job)
	var details := UiStyle.label("", 13)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.custom_minimum_size.y = 218
	_details.append(details)
	column.add_child(details)
	return column


func _picker(values: Array, names: Array, current: Variant, action: Callable) -> OptionButton:
	var node := OptionButton.new()
	for text: String in names:
		node.add_item(text)
	node.select(values.find(current))
	node.item_selected.connect(func(i: int) -> void: action.call(values[i]))
	return node


func _names(table: Dictionary) -> Array:
	return table.values().map(func(entry: Dictionary) -> String: return entry.name)


func _set_option(value: Variant, key: String) -> void:
	config[key] = value
	_refresh()


## Each character fights once, so picking someone already on the team swaps the two.
func _set_character(id: String, slot: int) -> void:
	for other in 3:
		if other != slot and config.team[other][0] == id:
			config.team[other][0] = config.team[slot][0]
	config.team[slot][0] = id
	_refresh()


func _set_class(id: String, slot: int) -> void:
	config.team[slot][1] = id
	_refresh()


func _refresh() -> void:
	for slot in 3:
		var pair: Array = config.team[slot]
		_characters[slot].select(Roster.CHARACTERS.keys().find(pair[0]))
		_classes[slot].select(Roster.CLASSES.keys().find(pair[1]))
		var u := Roster.make_hero(pair[0], pair[1], config.level)
		_details[slot].text = "%s: %s\n\nHealth %d   Power %d   Will %d\nPerception %d   Speed %d   Skill %d\n\n%s\n%s" % [
			Roster.CHARACTERS[pair[0]].archetype, Roster.CHARACTERS[pair[0]].bio, u.max_hp, u.stat("power"), u.stat("will"), u.stat("perception"),
			u.stat("speed"), u.stat("skill"), Roster.CLASSES[pair[1]].text, Roster.CLASSES[pair[1]].passives]
