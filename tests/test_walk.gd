extends SceneTree
## Plays from the title screen through the lobby to the battle sim and back, with real clicks and keys. Run with:
##   godot --headless --path . -s tests/test_walk.gd
## Add "-- shots <folder>" and leave out --headless to save pictures.

var _failures := 0
var _shots := ""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "shots":
		_shots = args[1]
	_run()


func check(ok: bool, what: String) -> void:
	print("ok: " if ok else "FAILED: ", what)
	_failures += int(not ok)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _tap(code: Key) -> void:
	_key(code, true)
	await _frames(2)
	_key(code, false)
	await _frames(2)


func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = root.get_final_transform() * at
		event.global_position = event.position
		Input.parse_input_event(event)
	await _frames(2)


## Clicks the newest button with this text on the battle screen.
func _press_button(text: String) -> void:
	var found: Array = current_scene.ui.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == text)
	if found.is_empty():
		check(false, "There is a %s button" % text)
		return
	await _click(found[-1].get_global_rect().get_center())


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
	await process_frame


func _shot(file: String) -> void:
	if _shots != "":
		await _frames(30)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_shots.path_join(file + ".png"))


func _scene_is(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while (current_scene == null or current_scene.scene_file_path != path or root.get_node("Events")._fade.visible) \
			and Time.get_ticks_msec() < deadline:
		await process_frame
	return current_scene != null and current_scene.scene_file_path == path


## Holds a key until the character has gone far enough or a second and a half has passed.
func _hold(code: Key, frames: int) -> void:
	_key(code, true)
	await _frames(frames)
	_key(code, false)
	await _frames(12)


func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	var events := root.get_node("Events")
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://title/title_screen.tscn", "The game starts at the title")
	change_scene_to_file("res://title/title_screen.tscn")
	await _frames(3)
	var title := current_scene
	await _shot("title")
	await _click(title.options_button.get_global_rect().get_center())
	check(title.options.visible, "Options opens from the title")
	await _tap(KEY_ESCAPE)
	check(not title.options.visible, "Esc closes it")
	check(title.quit_button.pressed.get_connections().size() == 1, "Quit is connected")
	await _click(title.start_button.get_global_rect().get_center())
	check(await _scene_is("res://lobby/lobby.tscn"), "Start leads to the lobby")

	var lobby := current_scene
	var walker: CharacterBody3D = lobby.get_node("Walker")
	await _frames(20)
	check(walker.is_on_floor() and absf(walker.position.y) < 0.05, "The character stands on the floor")
	await _shot("lobby")
	await _tap(KEY_ENTER)
	check(not events.busy, "Interact does nothing away from the sphere")

	for move: Array in [[KEY_W, Vector3.FORWARD], [KEY_S, Vector3.BACK], [KEY_D, Vector3.RIGHT], [KEY_A, Vector3.LEFT]]:
		var from := walker.position
		await _hold(move[0], 20)
		check((walker.position - from).dot(move[1]) > 1.0, "%s moves the right way" % OS.get_keycode_string(move[0]))

	var top := 0.0
	var ticks := 0
	_key(KEY_SPACE, true)
	await _frames(2)
	while ticks < 120 and not walker.is_on_floor():
		top = maxf(top, walker.position.y)
		ticks += 1
		if ticks == 8:
			await _shot_now("jump")
		await physics_frame
	_key(KEY_SPACE, false)
	check(top > 1.1 and top < 1.6 and ticks < 30, "The jump is quick (%.2f m high, %d ticks)" % [top, ticks])

	for move: Array in [[KEY_D, 150], [KEY_S, 100], [KEY_W, 150]]:
		await _hold(move[0], move[1])
	check(absf(walker.position.x) < 8 and absf(walker.position.z) < 5 and walker.position.y > -0.1, "The walls hold")

	await _tap(KEY_ESCAPE)
	check(lobby.options.visible, "Esc opens the options in the lobby")
	var held := walker.position
	await _hold(KEY_A, 20)
	check(walker.position.is_equal_approx(held), "The character waits while the options are open")
	await _tap(KEY_ESCAPE)
	check(not lobby.options.visible and not paused, "Esc closes them and the game goes on")

	for use_mouse: bool in [false, true]:
		walker = current_scene.get_node("Walker")
		walker.position = Vector3(-2, 0, 0)
		await _hold(KEY_A, 60)
		check(events.spot != null and walker.position.x > -5, "The sphere offers itself up close and is solid")
		await _shot("sphere")
		if use_mouse:
			await _click(Vector2(900, 500))
		else:
			await _tap(KEY_ENTER)
		check(events.busy, "Interact by %s starts the event" % ("mouse" if use_mouse else "Enter"))
		check(await _scene_is("res://combat/ui/battle_screen.tscn") and not events.busy, "The sphere leads to the battle sim")
		await _shot("battle_sim")
		if not use_mouse:
			await _press_button("Back to lobby")
			check(await _scene_is("res://lobby/lobby.tscn"), "Back to lobby works")

	await _press_button("Start fight")
	check(current_scene.battle != null and current_scene.busy, "The fight starts")
	await _press_button("Back to lobby")
	check(await _scene_is("res://lobby/lobby.tscn"), "Back to lobby works in the middle of a fight")
	await _frames(90) # Long enough for anything the fight left waiting to go wrong

	events.change_map("res://combat/ui/battle_screen.tscn")
	await _scene_is("res://combat/ui/battle_screen.tscn")
	await _press_button("Start fight")
	var deadline := Time.get_ticks_msec() + 20000
	while current_scene.busy and Time.get_ticks_msec() < deadline:
		await process_frame
	await _shot("fight")
	for e: CombatUnit in current_scene.battle.enemies:
		e.hp = 0
	current_scene._finish()
	await _frames(2)
	await _shot("fight_over")
	await _press_button("Back to lobby")
	check(await _scene_is("res://lobby/lobby.tscn"), "Back to lobby works after a fight")

	print("%d failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _shot_now(file: String) -> void:
	if _shots != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_shots.path_join(file + ".png"))
