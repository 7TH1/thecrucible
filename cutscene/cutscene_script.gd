class_name CutsceneScript
extends RefCounted
## Turns a scene file into steps. The format is explained at the top of scenes/test_scene.txt.

const FOLDER := "res://cutscene/scenes/"
const PLACES := {"far_left": 0.12, "left": 0.3, "center": 0.5, "right": 0.7, "far_right": 0.88}

var steps: Array[Dictionary] = []
var errors: PackedStringArray = []


static func load_scene(id: String) -> CutsceneScript:
	var path := FOLDER + id + ".txt"
	if FileAccess.file_exists(path):
		return parse(FileAccess.get_file_as_string(path))
	var missing := CutsceneScript.new()
	missing.errors.append("%s does not exist. In an exported game, add *.txt to the export preset's non-resource files." % path)
	return missing


static func parse(text: String) -> CutsceneScript:
	var result := CutsceneScript.new()
	var speech := RegEx.create_from_string("^([^:()]+?)\\s*(?:\\(([^)]*)\\))?\\s*:\\s*(.*)$")
	var number := 0
	for raw in text.split("\n"):
		number += 1
		var line := raw.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		if line.begins_with("@"):
			result._command(line, number)
			continue
		var found := speech.search(line)
		var actor := CutsceneCast.find(found.get_string(1)) if found else ""
		if actor == "": # Narration may contain a colon too
			result.steps.append({"type": "say", "actor": "", "name": "", "text": line})
		elif found.get_string(3) == "":
			result._error(number, "%s has nothing to say" % found.get_string(1))
		else:
			var alias := found.get_string(2)
			result.steps.append({"type": "say", "actor": actor, "text": found.get_string(3),
				"name": alias if alias != "" else CutsceneCast.display_name(actor)})
	return result


func _command(line: String, number: int) -> void:
	var words := line.to_lower().split(" ", false)
	var target := words[1] if words.size() > 1 else ""
	var actor := CutsceneCast.find(target)
	match words[0]:
		"@show":
			var place := words[2] if words.size() > 2 else "center"
			if actor == "":
				_error(number, "nobody is called \"%s\"" % target)
			elif not PLACES.has(place):
				_error(number, "there is no place called \"%s\"" % place)
			else:
				steps.append({"type": "show", "actor": actor, "place": place})
		"@hide":
			if actor == "" and target != "all":
				_error(number, "nobody is called \"%s\"" % target)
			else:
				steps.append({"type": "hide", "actor": actor})
		"@wait":
			if not target.is_valid_float():
				_error(number, "@wait needs a number of seconds")
			else:
				steps.append({"type": "wait", "seconds": target.to_float()})
		_:
			_error(number, "there is no command %s" % words[0])


func _error(number: int, what: String) -> void:
	errors.append("line %d: %s" % [number, what])
