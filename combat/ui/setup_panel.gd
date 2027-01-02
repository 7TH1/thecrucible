class_name SetupPanel
extends PanelContainer
## Pick three characters, a class for each, and the fight.

signal start
signal options_pressed
signal lobby_pressed

const HELP := "Enemies declare their attacks first. Queue your own attacks to match them: the enemy you strike must fight you instead of its target. Anyone hit without a match is unguarded and takes 50% more damage, enemies included. Buffs, heals and debuffs work at once. Press End Turn to play out your queue in order."

## Kept between fights. Everything but the level and difficulty is a database ID.
static var config := {
	"team": [["CH001", "CB001"], ["CH004", "CB004"], ["CH005", "CB005"]],
	"level": 10, "formation": "FT001", "difficulty": "Easy",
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
	options.add_child(_picker(_ids("FT"), _names("FT"), config.formation, _set_option.bind("formation")))
	options.add_child(UiStyle.label("Difficulty"))
	options.add_child(_picker(Database.rules.difficulty_names(), Database.rules.difficulty_names(), config.difficulty, _set_option.bind("difficulty")))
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
	var character := _picker(_ids("CH"), _names("CH"), config.team[slot][0], _set_character.bind(slot))
	var job := _picker(_ids("CB"), _names("CB"), config.team[slot][1], _set_class.bind(slot))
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


func _ids(letters: String) -> Array:
	return Database.list(letters).map(func(entry: DbEntry) -> String: return entry.id)


func _names(letters: String) -> Array:
	return Database.list(letters).map(func(entry: DbEntry) -> String: return entry.name)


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
		_characters[slot].select(_ids("CH").find(pair[0]))
		_classes[slot].select(_ids("CB").find(pair[1]))
		var c := Database.find(pair[0]) as CharacterData
		var job := Database.find(pair[1]) as ClassData
		var u := Roster.make_hero(c, job, config.level)
		_details[slot].text = "%s: %s\n\nHealth %d   Power %d   Will %d\nPerception %d   Speed %d   Skill %d\n\n%s\n%s" % [
			c.archetype, c.describe(), u.max_hp, u.stat(Stats.Primary.POWER), u.stat(Stats.Primary.WILL), u.stat(Stats.Primary.PERCEPTION),
			u.stat(Stats.Primary.SPEED), u.stat(Stats.Primary.SKILL), job.describe(), job.passives_text()]
		if not u.gear.is_empty():
			_details[slot].text += "\nGear: " + ", ".join(u.gear.map(func(item: EquipmentData) -> String: return item.name))
