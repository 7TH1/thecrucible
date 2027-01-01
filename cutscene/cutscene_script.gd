class_name CutsceneScript
extends RefCounted
## Turns a scene file into steps. The format is explained at the top of scenes/test_scene.txt.

const FOLDER := "res://cutscene/scenes/"
const BACKGROUNDS := "res://cutscene/backgrounds/"
const PLACES := {"far_left": 0.12, "left": 0.3, "center": 0.5, "right": 0.7, "far_right": 0.88}

var steps: Array[Dictionary] = []
var labels := {} ## Label to the number of the step after it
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
	var option := RegEx.create_from_string("^-\\s*(.+?)\\s*->\\s*(\\S+)$")
	var condition := RegEx.create_from_string("(?i)^@if\\s+(\\S+)\\s*->\\s*(\\S+)$")
	var number := 0
	var choice := {} # The @choice whose options are being read
	for raw in text.split("\n"):
		number += 1
		var line := raw.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		if not choice.is_empty() and line.begins_with("-"):
			var parts := option.search(line)
			if parts:
				choice.options.append({"text": parts.get_string(1), "label": parts.get_string(2).to_lower(), "line": number})
			else:
				result._error(number, "a choice looks like: - What the player picks -> label")
			continue
		choice = {}
		if line.to_lower().begins_with("@if"):
			var parts := condition.search(line)
			if parts:
				result.steps.append({"type": "if", "option": parts.get_string(1).to_lower(),
					"label": parts.get_string(2).to_lower(), "line": number})
			else:
				result._error(number, "@if looks like: @if scene/label -> label")
			continue
		if line.begins_with("@"):
			result._command(line, number)
			if line.to_lower() == "@choice":
				choice = result.steps[-1]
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
	result._check_labels()
	return result


## The image for a background, or "" if there is none with that name.
static func background_path(id: String) -> String:
	for ending: String in [".png", ".jpg", ".webp"]:
		if ResourceLoader.exists(BACKGROUNDS + id + ending):
			return BACKGROUNDS + id + ending
	return ""


## Labels may come after the line that uses them, so this waits until everything is read.
func _check_labels() -> void:
	for step in steps:
		if step.type == "if" and not _is_offered(step.option):
			_error(step.line, "no choice leads to %s, so this can never happen" % step.option)
		if step.type in ["jump", "if"] and not labels.has(step.label):
			_error(step.line, "there is no @label %s" % step.label)
			labels[step.label] = steps.size() # Ends the scene
		elif step.type == "choice":
			for option: Dictionary in step.options:
				if not labels.has(option.label):
					_error(option.line, "there is no @label %s" % option.label)
					labels[option.label] = steps.size()
			if step.options.is_empty():
				_error(step.line, "@choice needs at least one option under it")


## Whether some choice has this option: "label" in this scene, or "scene/label" in another.
func _is_offered(option: String) -> bool:
	if not option.contains("/"):
		return steps.any(func(step: Dictionary) -> bool:
			return step.type == "choice" and step.options.any(func(o: Dictionary) -> bool: return o.label == option))
	# Only looks at the other file's option lines: two scenes may ask about each other.
	var wanted := option.get_slice("/", 1)
	for line in FileAccess.get_file_as_string(FOLDER + option.get_slice("/", 0) + ".txt").to_lower().split("\n"):
		if line.strip_edges().begins_with("-") and line.get_slice("->", line.get_slice_count("->") - 1).strip_edges() == wanted:
			return true
	return false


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
		"@background":
			if target != "none" and background_path(target) == "":
				_error(number, "there is no image called \"%s\" in %s" % [target, BACKGROUNDS])
			else:
				steps.append({"type": "background", "image": "" if target == "none" else background_path(target)})
		"@choice":
			steps.append({"type": "choice", "options": [], "line": number})
		"@label":
			if target == "" or labels.has(target):
				_error(number, "a label needs a name of its own")
			else:
				labels[target] = steps.size()
		"@jump":
			steps.append({"type": "jump", "label": target, "line": number})
		"@end":
			steps.append({"type": "end"})
		_:
			_error(number, "there is no command %s" % words[0])


func _error(number: int, what: String) -> void:
	errors.append("line %d: %s" % [number, what])
