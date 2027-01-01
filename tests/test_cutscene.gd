extends SceneTree
## Plays a cutscene with real clicks and keys. Run with:
##   godot --headless --path . -s tests/test_cutscene.gd

const FOLDER := "res://cutscene/scenes/"

var _failures := 0
var _ends: Array = []
var _player: Node


func _init() -> void:
	_run()


func check(ok: bool, what: String) -> void:
	print("ok: " if ok else "FAILED: ", what)
	_failures += int(not ok)


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.position = at
		event.global_position = at
		root.push_input(event, true)
	await process_frame


func _click_on(node: Control) -> void:
	await _click(node.get_global_rect().get_center())


func _key(key: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	event.echo = echo
	root.push_input(event)
	await process_frame


func _until(done: Callable, seconds := 5.0) -> bool:
	var deadline := Time.get_ticks_msec() + seconds * 1000
	while not done.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return done.call()


func _over() -> bool:
	return not _player.is_playing


func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	_player = root.get_node("Cutscenes")
	_player.finished.connect(func(id: String, skipped: bool) -> void: _ends.append([id, skipped]))
	var parser: GDScript = load("res://cutscene/cutscene_script.gd")
	_test_files(parser)
	await _test_reading(parser)
	await _test_log_and_skip()
	await _test_fast_forward()
	await _test_choices(parser)
	await _test_memory(parser)
	print("%d failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _test_files(parser: GDScript) -> void:
	for file in DirAccess.get_files_at(FOLDER):
		if file.ends_with(".txt"):
			var errors: PackedStringArray = parser.load_scene(file.get_basename()).errors
			check(errors.is_empty(), "%s has no mistakes %s" % [file, errors])
	var good: Array = parser.parse("Dez: Hi: you\r\nprimordia (???): Yes\nOne rule: run.\n# note\n\n@show Kit\n@hide all").steps
	check(good.size() == 5 and good[0].text == "Hi: you" and good[0].name == "Dez" and good[1].name == "???"
			and good[2].actor == "" and good[2].text == "One rule: run." and good[3].place == "center", "Scene files are read right")
	check(parser.parse("@show bob\n@show dez up\n@hide bob\n@wait x\n@dance\nDez:").errors.size() == 6, "Every mistake is reported")
	var broken: PackedStringArray = parser.parse("@choice\n- no arrow\n- A -> nowhere\n@choice\n@jump gone\n@background moon\n@label a\n@label a").errors
	check(broken.size() == 6, "Mistakes in choices, labels and backgrounds are reported")
	broken = parser.parse("@label a\n@if test_scene/who -> a\n@if test_scene/parlor -> a\n@if a -> a\n@if nowhere/b -> a\n@if who\n@if test_scene/who -> gone").errors
	check(broken.size() == 5, "Asking about a choice that does not exist is reported")


func _test_reading(parser: GDScript) -> void:
	var script: RefCounted = parser.parse("@show dez left\nDez: First, a line.\n@show dez right\nKit: %s\n@hide dez\nEnd." % "Long words. ".repeat(60))
	_player._play_script("reading", script)
	check(paused and _player.visible and _player.is_playing, "The game is paused while a scene plays")
	await _until(func() -> bool: return _player._text.visible_characters > 3)
	check(_player._typing and _player._text.visible_characters < 18, "Text types out letter by letter")
	check(_player._name.text == "Dez" and _player._cutouts.has("dez"), "The speaker has a name tag and a cutout")
	await _click(Vector2(640, 200))
	check(not _player._typing and _player._next_step == 2, "A click finishes the line")
	await _key(KEY_ENTER, true)
	check(_player._next_step == 2, "Holding a key does not run through lines")
	await _click(_player._text.get_global_rect().get_center())
	await create_timer(0.6).timeout
	var slid: Rect2 = _player._cutouts.dez.get_global_rect()
	check(absf(slid.get_center().x - 1280 * 0.7) < 1 and absf(slid.size.x - 360) < 1, "Cutouts slide into place and keep their shape")
	check(_player._next_step == 4 and _player._cutouts.size() == 1, "A click on the text box goes on")
	await _key(KEY_SPACE)
	await process_frame
	var box: Rect2 = _player._text.get_global_rect()
	check(box.position.y > 0 and box.end.y < 720 and _player._text.get_content_height() <= box.size.y + 1, "A very long line still fits")
	await _key(KEY_ENTER)
	check(_player._cutouts.is_empty() and _player._name_tag.modulate.a == 0.0, "Narration has no name tag")
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	check(_player.is_playing and paused, "The last click can't reach the game")
	await _until(_over)
	check(not paused and not _player.visible and _ends == [["reading", false]], "The end is reported once and the game goes on")


func _test_log_and_skip() -> void:
	_player.chat_log.clear()
	var result := []
	var caller := func() -> void: result.append(await _player.play("test_scene"))
	caller.call()
	await process_frame
	await _click_on(_player._log_button)
	check(_player._log_panel.visible and _player._log_lines.get_child_count() == 1, "The Log button shows what was said")
	var step: int = _player._next_step
	await _click(Vector2(640, 400))
	await _key(KEY_SPACE)
	check(_player._next_step == step, "The scene waits behind the log")
	await _click_on(_player._log_close)
	check(not _player._log_panel.visible, "Back closes the log")
	await _click(Vector2(640, 200), MOUSE_BUTTON_WHEEL_UP)
	check(_player._log_panel.visible, "Scrolling up opens the log")
	await _key(KEY_ESCAPE)
	check(not _player._log_panel.visible and _player.is_playing, "Esc closes the log")
	await _click_on(_player._skip)
	check(_player._choosing and _player.is_playing, "Skip stops at a choice")
	await create_timer(0.5).timeout
	await _key(KEY_2)
	check(_player.choices == ["where"], "Number keys pick an option")
	await _click_on(_player._skip)
	check(await _until(_over) and _ends[-1] == ["test_scene", true] and result == [false], "Skip ends the scene and tells the caller")
	check(_player.chat_log[-1].text.begins_with("Great.") and not paused, "Skipped lines are in the log")


func _test_fast_forward() -> void:
	_player.play("test_scene")
	await _click_on(_player._fast)
	await _until(func() -> bool: return _player._next_step > 4)
	check(_player._next_step > 4, "Fast forward runs through lines")
	await _click(Vector2(640, 200))
	check(not _player._fast.button_pressed and _player.is_playing, "A click stops fast forward")
	var ctrl := InputEventKey.new()
	ctrl.keycode = KEY_CTRL
	ctrl.pressed = true
	Input.parse_input_event(ctrl)
	check(await _until(func() -> bool: return _player._choosing), "Fast forward stops at a choice")
	await create_timer(0.5).timeout
	await _key(KEY_1)
	check(await _until(_over) and _ends[-1] == ["test_scene", false], "Holding Ctrl fast forwards to the end")
	ctrl = ctrl.duplicate()
	ctrl.pressed = false
	Input.parse_input_event(ctrl)
	check(_ends.size() == 3, "Every scene ended exactly once")


func _test_choices(parser: GDScript) -> void:
	_player.chat_log.clear()
	_player._play_script("choices", parser.parse("@background corridor\nDez: Well?\n@choice\n- Left -> a\n- Right -> b\n"
			+ "@label a\nDez: Left.\n@end\n@label b\n@background parlor\nDez: Right.\n@background none\nDone."))
	await _click(Vector2(640, 60))
	check(_player._choosing and _player._options.get_child_count() == 2, "Options appear when the line is done")
	var right: Control = _player._options.get_child(1)
	await process_frame
	await _click_on(right)
	check(_player._choosing, "A hasty click picks nothing")
	await create_timer(0.5).timeout
	await _click(Vector2(640, 60))
	await _key(KEY_ENTER)
	check(_player._choosing, "Clicking elsewhere or Enter picks nothing")
	await _click_on(right)
	check(not _player._choosing and _player._text.text == "Right." and _player.choices == ["b"], "Clicking an option goes to its branch")
	check(_player.chat_log[1].text.contains("Right"), "The chat log shows what was picked")
	await create_timer(0.6).timeout
	var images: Array = _player._backdrop.get_children()
	check(images.size() == 1 and images[0].texture.resource_path.ends_with("parlor.png") and images[0].size == root.get_visible_rect().size,
			"The new background replaces the old one and fills the screen")
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	await create_timer(0.6).timeout
	check(_player._backdrop.get_child_count() == 0, "No background shows the game again")
	_player.skip()
	await _until(_over)

	_player._play_script("end", parser.parse("@choice\n- Left -> a\n@label a\nDez: Left.\n@end\nNever."))
	await create_timer(0.5).timeout
	await _key(KEY_1)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	check(await _until(_over) and _player.chat_log[-1].text == "Left.", "@end ends the scene")

	_player._play_script("circle", parser.parse("@label a\nDez: Again.\n@jump a"))
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	check(_player.is_playing and not _player._closing, "A scene may loop back to an earlier label")
	_player.skip()
	check(await _until(_over), "Skipping a scene that never ends still ends it (one error above is expected)")


func _pick(key: Key) -> void:
	await _until(func() -> bool: return _player._choosing)
	await create_timer(0.5).timeout
	await _key(key)


func _said(text: String) -> bool:
	return _player.chat_log.any(func(line: Dictionary) -> bool: return line.text.contains(text))


func _test_memory(parser: GDScript) -> void:
	for round: Array in [[KEY_1, "who", "where you were. I rather"], [KEY_3, "quiet", "The quiet ones"]]:
		_player.play("test_scene")
		_player.skip()
		await _pick(round[0])
		_player.skip()
		await _until(_over)
		_player.chat_log.clear()
		_player.play("test_scene_later")
		_player.skip()
		await _until(_over)
		check(_player.picked("test_scene/" + round[1]) and _said(round[2]) and not _said("Have we met"),
				"A later scene remembers \"%s\"" % round[1])
	check(not _player.picked("test_scene/who"), "Playing a scene again replaces the old answer")

	# Asking everything in one scene: each answer counts, and the scene can check its own.
	_player.chat_log.clear()
	_player._play_script("hub", parser.parse("@label menu\n@choice\n- A -> a\n- B -> b\n@label a\n@jump menu\n@label b\n@if a -> both\nOnly B.\n@end\n@label both\nBoth."))
	await _pick(KEY_1)
	await _pick(KEY_2)
	check(_player.picked("hub/a") and _player.picked("hub/b") and _said("Both."), "Several picks in one scene are all remembered")
	_player.skip()
	await _until(_over)
