extends CanvasLayer
## Plays visual novel scenes over whatever is on screen. Autoloaded as Cutscenes.
##
##   await Cutscenes.play("test_scene")   # Plays cutscene/scenes/test_scene.txt
##
## The game is paused while a scene plays. When it ends, play() returns and finished is sent.
## The player's choices are remembered for later scenes (@if in a scene file) and for scripts:
##
##   if Cutscenes.picked("test_scene/who"):   # Scene name / label of the option

signal started(id: String)
## Always sent once per play() that was accepted, so callers can safely wait for it.
signal finished(id: String, skipped: bool)
signal _closed

const LETTERS_PER_SECOND := 45.0
const SENTENCE_PAUSE := 0.28
const COMMA_PAUSE := 0.1
const FAST_LINE_TIME := 0.07 ## How long a line stays up during fast forward
const LOG_LIMIT := 200
const CHOICE_DELAY := 0.35 ## Stops a click meant for the text from picking an option
const ENDLESS := 10000 ## Steps without a pause before a scene counts as stuck in a loop

var is_playing := false
## Every option picked so far, as "scene/label". Lasts until the game closes; put it in the save file once there is one.
var remembered: Array[String] = []
var choices: Array[String] = [] ## Labels picked in this scene, or the last one
var chat_log: Array[Dictionary] = [] ## Every line so far, kept from scene to scene

var _steps: Array[Dictionary] = []
var _labels := {}
var _id := ""
var _next_step := 0
var _closing := false
var _skipped := false
var _typing := false
var _delay := 0.0 ## Seconds until the next letter or, after @wait, the next step
var _waiting := false
var _choosing := false
var _was_paused := false
var _cutouts := {} ## Actor id to CutsceneCutout

var _root := Control.new()
var _backdrop := Control.new()
var _stage := Control.new()
var _options := VBoxContainer.new()
var _name_tag := PanelContainer.new()
var _name := UiStyle.label("", 21)
var _text := RichTextLabel.new()
var _arrow := Polygon2D.new()
var _fast: Button
var _log_button: Button
var _skip: Button
var _log_panel := Control.new()
var _log_scroll := ScrollContainer.new()
var _log_lines := VBoxContainer.new()
var _log_close: Button


func _ready() -> void:
	layer = 5 # Above the game, below the options menu
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_scene()
	_build_log()


## Plays a scene and returns when it is over: true if the player saw it to the end, false if they skipped the end.
func play(id: String) -> bool:
	if is_playing:
		push_error("Cutscene %s was asked for while another one is playing" % id)
		return false
	var script := CutsceneScript.load_scene(id)
	for error in script.errors:
		push_error("Cutscene %s, %s" % [id, error])
	return await _play_script(id, script)


## Whether the player has picked this option, written as "scene/label".
func picked(option: String) -> bool:
	return option.to_lower() in remembered


## Jumps to the next choice, or to the end if there is none. The lines nobody saw still go in the chat log.
func skip() -> void:
	if is_playing and not _closing and not _choosing:
		_continue(true)


func _play_script(id: String, script: CutsceneScript) -> bool:
	is_playing = true
	_steps = script.steps
	_labels = script.labels
	_id = id
	choices.clear()
	_next_step = 0
	_closing = false
	_skipped = false
	_waiting = false
	_typing = false
	_clear_options()
	_fast.button_pressed = false
	_log_panel.visible = false
	_text.text = ""
	_name_tag.modulate.a = 0.0
	_arrow.visible = false
	_was_paused = get_tree().paused
	get_tree().paused = true
	visible = true
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.2)
	started.emit(id)
	_continue()
	# Closing takes a moment, so the click that ended the scene can't also interact with the map.
	await _closed
	var seen := not _skipped
	visible = false
	is_playing = false
	for cutout: CutsceneCutout in _cutouts.values():
		cutout.queue_free()
	_cutouts.clear()
	for image in _backdrop.get_children():
		image.queue_free()
	get_tree().paused = _was_paused
	finished.emit(id, not seen)
	return seen


func _close() -> void:
	_closing = true
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, 0.25)
	tween.tween_callback(_closed.emit)


## Runs steps until one needs time: a spoken line, a wait or a choice. Skipping only stops for choices.
func _continue(skipping := false) -> void:
	_waiting = false
	_arrow.visible = false
	var count := 0
	while _next_step < _steps.size():
		count += 1
		if count > ENDLESS:
			push_error("This cutscene jumps in circles without a choice to get out, so it was ended")
			break
		var step := _steps[_next_step]
		_next_step += 1
		match step.type:
			"show":
				_show_actor(step.actor, CutsceneScript.PLACES[step.place])
			"hide":
				for id: String in _cutouts.keys() if step.actor == "" else [step.actor]:
					if _cutouts.has(id):
						_cutouts[id].fold_away()
						_cutouts.erase(id)
			"background":
				_show_background(step.image)
			"jump":
				_next_step = _labels[step.label]
			"if":
				var option: String = step.option
				if picked(option if option.contains("/") else _id + "/" + option):
					_next_step = _labels[step.label]
			"end":
				break
			"wait":
				if not skipping:
					_waiting = true
					_delay = step.seconds
					return
			"choice":
				if not step.options.is_empty():
					_offer(step.options)
					return
			"say":
				_say(step)
				if not skipping:
					return
				_typing = false
				_text.visible_characters = -1
	_skipped = skipping
	_close()


## Fades to another picture, or back to the game for "".
func _show_background(path: String) -> void:
	var old := _backdrop.get_children()
	var tween := create_tween()
	if path == "":
		for image in old:
			tween.parallel().tween_property(image, "modulate:a", 0.0, 0.4)
	else:
		var image := TextureRect.new()
		image.texture = load(path)
		image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		image.set_anchors_preset(Control.PRESET_FULL_RECT)
		image.modulate.a = 0.0
		_backdrop.add_child(image)
		tween.tween_property(image, "modulate:a", 1.0, 0.4)
	for image in old:
		tween.tween_callback(image.queue_free)


func _offer(options: Array) -> void:
	_choosing = true
	_delay = CHOICE_DELAY
	_fast.button_pressed = false
	_skip.disabled = true
	for i in options.size():
		var b := UiStyle.button("%d.  %s" % [i + 1, options[i].text], _choose.bind(options[i], options))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(620, 52)
		b.add_theme_font_size_override("font_size", 20)
		_options.add_child(b)
	_options.modulate.a = 0.0
	create_tween().tween_property(_options, "modulate:a", 1.0, CHOICE_DELAY)


func _choose(option: Dictionary, all: Array) -> void:
	if not _choosing or _delay > 0.0 or _log_panel.visible:
		return
	for other: Dictionary in all: # When a scene is played again, the new answer replaces the old one
		if not choices.has(other.label):
			remembered.erase((_id + "/" + other.label).to_lower())
	if not choices.has(option.label):
		choices.append(option.label)
		remembered.append((_id + "/" + option.label).to_lower())
	_add_to_log({"actor": "", "text": "[i]> %s[/i]" % option.text})
	_clear_options()
	_next_step = _labels[option.label]
	_continue()


func _clear_options() -> void:
	_choosing = false
	_skip.disabled = false
	for b in _options.get_children():
		_options.remove_child(b)
		b.queue_free()


func _show_actor(id: String, x: float) -> void:
	if _cutouts.has(id):
		_cutouts[id].slide_to(x)
		return
	var cutout := CutsceneCutout.new(CutsceneCast.portrait(id), x)
	_stage.add_child(cutout)
	_cutouts[id] = cutout
	cutout.unfold()


func _say(step: Dictionary) -> void:
	_add_to_log(step)
	_name_tag.modulate.a = 0.0 if step.actor == "" else 1.0 # Stays in the layout, so nothing jumps
	if step.actor != "":
		_name.text = step.name
		_name_tag.add_theme_stylebox_override("panel", _tag_box(CutsceneCast.color(step.actor)))
	for id: String in _cutouts:
		_cutouts[id].set_talking(id == step.actor)
	_text.text = step.text
	_text.visible_characters = 0
	_typing = true
	_delay = 0.0


func _process(delta: float) -> void:
	if not is_playing or _closing or _log_panel.visible:
		return
	var fast := _fast.button_pressed or Input.is_key_pressed(KEY_CTRL)
	_delay -= delta
	if _choosing:
		return
	if _waiting:
		if fast or _delay <= 0.0:
			_continue()
	elif _typing:
		if fast:
			_finish_typing()
		while _typing and _delay <= 0.0:
			_type_letter()
	elif fast and _delay <= 0.0:
		_continue()


func _type_letter() -> void:
	var letters := _text.get_parsed_text()
	var i := _text.visible_characters
	if i + 1 >= letters.length():
		_finish_typing()
		return
	_text.visible_characters = i + 1
	_delay += 1.0 / LETTERS_PER_SECOND
	if letters[i + 1] == " ": # Not inside "..." or 3.5
		if letters[i] in ".!?":
			_delay += SENTENCE_PAUSE
		elif letters[i] in ",;:":
			_delay += COMMA_PAUSE


func _finish_typing() -> void:
	_typing = false
	_text.visible_characters = -1
	_arrow.visible = true
	_delay = FAST_LINE_TIME
	if _next_step < _steps.size() and _steps[_next_step].type == "choice":
		_continue() # The options belong with the line before them


## A click or key press: finish the line, or go to the next one.
func _advance() -> void:
	if _closing or _log_panel.visible:
		return
	if _fast.button_pressed:
		_fast.button_pressed = false
	elif _typing:
		_finish_typing()
	elif not _waiting and not _choosing:
		_continue()


func _input(event: InputEvent) -> void:
	if not is_playing or not event is InputEventKey:
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			_advance()
		KEY_L:
			if _log_panel.visible:
				_close_log()
			else:
				_open_log()
		KEY_ESCAPE:
			_close_log()
		_:
			var i: int = event.keycode - KEY_1
			if i >= 0 and i < mini(_options.get_child_count(), 9):
				_options.get_child(i).pressed.emit()


func _on_screen_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_advance()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_open_log()


func _add_to_log(step: Dictionary) -> void:
	chat_log.append(step)
	if chat_log.size() > LOG_LIMIT:
		chat_log.pop_front()


func _open_log() -> void:
	if _closing or _log_panel.visible:
		return
	_fast.button_pressed = false
	if _typing: # The log shows the whole line anyway
		_finish_typing()
	for old in _log_lines.get_children():
		old.free()
	for line in chat_log:
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		if line.actor != "":
			var who := UiStyle.label(line.name, 17)
			who.add_theme_color_override("font_color", CutsceneCast.color(line.actor).darkened(0.3))
			row.add_child(who)
		var words := RichTextLabel.new()
		_setup_text(words, 17)
		words.text = line.text
		row.add_child(words)
		_log_lines.add_child(row)
	_log_panel.visible = true
	# The newest line is at the bottom. Heights settle over two frames.
	await get_tree().process_frame
	await get_tree().process_frame
	_log_scroll.scroll_vertical = roundi(_log_scroll.get_v_scroll_bar().max_value)


func _close_log() -> void:
	_log_panel.visible = false


func _setup_text(node: RichTextLabel, font_size: int) -> void:
	node.bbcode_enabled = true
	node.fit_content = true
	node.scroll_active = false
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING # Words don't hop lines while typing
	for key: String in ["normal", "bold", "italics", "bold_italics"]:
		node.add_theme_font_size_override(key + "_font_size", font_size)


func _tag_box(color: Color) -> StyleBoxFlat:
	var style := UiStyle.box(color.darkened(0.25), UiStyle.INK, 2, 5)
	style.content_margin_left = 18
	style.content_margin_right = 18
	return style


func _build_scene() -> void:
	_root.theme = UiStyle.make_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.gui_input.connect(_on_screen_input)
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(UiStyle.INK, 0.45)
	_stage.clip_contents = true
	for node: Control in [shade, _backdrop, _stage]:
		node.set_anchors_preset(Control.PRESET_FULL_RECT)
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(node)

	var rows := VBoxContainer.new()
	rows.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	rows.offset_left = 90
	rows.offset_right = -90
	rows.offset_bottom = -22
	rows.grow_vertical = Control.GROW_DIRECTION_BEGIN # Long lines make the box taller, not cut off
	rows.add_theme_constant_override("separation", 4)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rows)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(top)
	_name.add_theme_color_override("font_color", UiStyle.PAPER)
	_name_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_tag.add_child(_name)
	top.add_child(_name_tag)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(gap)
	_log_button = UiStyle.button("Log (L)", _open_log)
	_fast = UiStyle.button("Fast forward (hold Ctrl)", func() -> void: pass) # _process reads the toggle
	_fast.toggle_mode = true
	_skip = UiStyle.button("Skip scene", skip)
	for b: Button in [_log_button, _fast, _skip]:
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		top.add_child(b)

	var box := PanelContainer.new()
	box.custom_minimum_size.y = 136
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := UiStyle.box(UiStyle.PAPER, UiStyle.INK, 2, 18)
	paper.content_margin_left = 26
	paper.content_margin_right = 44
	paper.shadow_color = Color(0, 0, 0, 0.35)
	paper.shadow_size = 6
	paper.shadow_offset = Vector2(3, 4)
	box.add_theme_stylebox_override("panel", paper)
	rows.add_child(box)
	_setup_text(_text, 22)
	box.add_child(_text)

	var middle := CenterContainer.new() # Choices, above the text box
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.offset_bottom = -190
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(middle)
	_options.add_theme_constant_override("separation", 12)
	_options.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(_options)

	var corner := Control.new() # Holds the arrow that says the line is done
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_root.add_child(corner)
	_arrow.polygon = PackedVector2Array([Vector2(-9, 0), Vector2(9, 0), Vector2(0, 11)])
	_arrow.position = Vector2(-116, -48)
	_arrow.color = UiStyle.ACCENT
	corner.add_child(_arrow)
	var bob := create_tween().set_loops()
	bob.tween_property(_arrow, "position:y", -43.0, 0.45).set_trans(Tween.TRANS_SINE)
	bob.tween_property(_arrow, "position:y", -48.0, 0.45).set_trans(Tween.TRANS_SINE)


func _build_log() -> void:
	_log_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_log_panel.visible = false
	_root.add_child(_log_panel)
	var shade := ColorRect.new()
	shade.color = Color(UiStyle.INK, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_log_panel.add_child(shade)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PAPER, UiStyle.INK, 2, 22))
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 200
	panel.offset_right = -200
	panel.offset_top = 50
	panel.offset_bottom = -50
	_log_panel.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	panel.add_child(rows)
	var top := HBoxContainer.new()
	rows.add_child(top)
	var title := UiStyle.label("Chat log", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_log_close = UiStyle.button("Back", _close_log)
	_log_close.custom_minimum_size.x = 90
	top.add_child(_log_close)
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rows.add_child(_log_scroll)
	_log_lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_lines.add_theme_constant_override("separation", 12)
	_log_scroll.add_child(_log_lines)
