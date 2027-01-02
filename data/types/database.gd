class_name Database
## Finds database entries. Database.find("SH002") is Warn, Database.list("CH") is every character.

const ROOT := "res://data/"
## What the letters of an ID mean, and the folder each group lives in.
const GROUPS := {
	"SH": ["Hero skill", "skills"], "SE": ["Enemy skill", "skills"],
	"PC": ["Class passive", "passives"], "PG": ["Generic passive", "passives"], "PI": ["Item passive", "passives"],
	"PH": ["Character passive", "passives"], "PE": ["Enemy passive", "passives"],
	"ST": ["Status", "statuses"],
	"CB": ["Base class", "classes"], "CP": ["Prestige class", "classes"],
	"CH": ["Character", "characters"],
	"EN": ["Normal enemy", "enemies"], "EE": ["Elite enemy", "enemies"], "EB": ["Boss", "enemies"],
	"FT": ["Encounter", "encounters"],
	"IC": ["Consumable", "items"], "IW": ["Weapon", "items"], "IA": ["Armor", "items"], "IX": ["Accessory", "items"],
}

static var rules: GameRules:
	get:
		if rules == null:
			rules = load(ROOT + "game_rules.tres")
		return rules

static var _entries := {}


static func find(id: String) -> DbEntry:
	_load_all()
	if not _entries.has(id):
		push_error("There is no database entry %s." % id)
	return _entries.get(id)


static func status(id: String) -> StatusData:
	return find(id) as StatusData


static func skill(id: String) -> SkillData:
	return find(id) as SkillData


## Every entry whose ID starts with these letters, in ID order.
static func list(letters: String) -> Array[DbEntry]:
	_load_all()
	var result: Array[DbEntry] = []
	for id: String in _entries:
		if id.begins_with(letters):
			result.append(_entries[id])
	return result


static func _load_all() -> void:
	if not _entries.is_empty():
		return
	var found := {}
	for path in files():
		var entry := load(path) as DbEntry
		if entry != null:
			found[entry.id] = entry
	var ids := found.keys()
	ids.sort()
	for id: String in ids:
		_entries[id] = found[id]


## Every file in the database folders. Works in an exported game too.
static func files() -> PackedStringArray:
	var result := PackedStringArray()
	var folders := {}
	for group: Array in GROUPS.values():
		folders[group[1]] = true
	for folder: String in folders:
		for file in ResourceLoader.list_directory(ROOT + folder):
			if file.ends_with(".tres"):
				result.append("%s%s/%s" % [ROOT, folder, file])
	return result
