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


func _test_reading(parser: GDScript) -> void:
	var steps: Array[Dictionary] = parser.parse("@show dez left\nDez: First, a line.\n@show dez right\nKit: %s\n@hide dez\nEnd." % "Long words. ".repeat(60)).steps
	_player._play_steps("reading", steps)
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
	check(await _until(_over) and _ends[-1] == ["test_scene", false], "Holding Ctrl fast forwards to the end")
	ctrl = ctrl.duplicate()
	ctrl.pressed = false
	Input.parse_input_event(ctrl)
	check(_ends.size() == 3, "Every scene ended exactly once")
