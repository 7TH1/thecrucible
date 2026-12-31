extends SceneTree
## Clicks the real battle screen. Run with:
##   godot --headless --path . -s tests/test_screen.gd

const Screen := "res://combat/ui/battle_screen.tscn"

var _failures := 0


func _init() -> void:
	_run()


func check(ok: bool, what: String) -> void:
	print("ok: " if ok else "FAILED: ", what)
	_failures += int(not ok)


func _click(node: Control, button := MOUSE_BUTTON_LEFT) -> void:
	var at := node.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.position = at
		event.global_position = at
		root.push_input(event, true) # In UI coordinates, whatever the window size
	await process_frame


func _until_idle(screen: Node) -> void:
	var deadline := Time.get_ticks_msec() + 40000
	while screen.busy and Time.get_ticks_msec() < deadline:
		await process_frame
	await process_frame


func _skill_button(screen: Node, id: String) -> Control:
	return screen._skills.get_child(screen.hero.skills.find(id))


func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	var settings := root.get_node("Settings")
	settings.path = "user://settings_test.cfg" # Leave the player's own options alone
	var script: GDScript = load("res://combat/ui/battle_screen.gd")
	script._skip_setup = true
	script._speed = 2
	change_scene_to_file(Screen)
	await process_frame
	await process_frame
	var screen := current_scene
	await _until_idle(screen)

	var middle := root.get_visible_rect().size.x / 2
	check(screen.battle.heroes.all(func(u: CombatUnit) -> bool: return screen.views[u].get_rect().end.x <= middle)
			and screen.battle.enemies.all(func(u: CombatUnit) -> bool: return screen.views[u].position.x >= middle),
			"Each team keeps to its own page")
	await _click(_skill_button(screen, "normal_attack"))
	check(screen.skill_id == "normal_attack", "Clicking a skill selects it")
	await _click(screen.views[screen.battle.enemies[0]], MOUSE_BUTTON_RIGHT)
	check(screen.skill_id == "", "Right click on a fighter cancels")

	# End Turn while a skill is still playing used to start the turn twice over.
	await _click(_skill_button(screen, "power_trip"))
	check(screen.busy, "The skill is playing")
	await _click(screen._end_turn)
	check(not screen.battle.resolving, "End Turn waits for the skill to finish")
	await _until_idle(screen)
	check(screen.hero.stacks.power_up > 0 and screen.battle.round_number == 1, "The skill worked and the turn goes on")

	await _click(screen._end_turn)
	check(screen.battle.resolving, "End Turn starts the fights")
	await _until_idle(screen)
	check(screen.battle.round_number == 2 and not screen.battle.resolving, "The next round begins")

	await _test_options(screen, settings)
	print("%d failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	await process_frame


func _test_options(screen: Node, settings: Node) -> void:
	var menu: CanvasLayer = screen.options
	await _click(screen._options_button)
	check(menu.visible, "The Options button opens the menu")
	await _press(KEY_SPACE)
	await _click(screen._end_turn)
	check(not screen.battle.resolving, "The fight behind the menu ignores keys and clicks")

	for i in [1, 2, 0]:
		await _click(menu._resolutions[i])
		check(root.size == settings.RESOLUTIONS[i] and menu._resolutions[i].button_pressed,
				"The window changes to %s" % settings.RESOLUTIONS[i])

	var bus := AudioServer.get_bus_index("SFX")
	await _click(menu._slider) # The middle of the slider
	check(is_equal_approx(AudioServer.get_bus_volume_linear(bus), 0.5) and menu._blip.bus == &"SFX", "The slider sets the SFX volume")
	menu._slider.value = 0
	check(AudioServer.is_bus_mute(bus), "Zero is silent")
	menu._slider.value = 30
	settings.resolution = settings.RESOLUTIONS[2]
	settings.sfx_volume = 1.0
	settings.load_file()
	check(is_equal_approx(settings.sfx_volume, 0.3) and settings.resolution == settings.RESOLUTIONS[0], "The options are saved")
	DirAccess.remove_absolute(settings.path)

	await _press(KEY_ESCAPE)
	check(not menu.visible, "Esc closes the menu")
	await _click(_skill_button(screen, "normal_attack"))
	await _press(KEY_ESCAPE)
	check(screen.skill_id == "" and not menu.visible, "Esc cancels a skill first")
	await _press(KEY_ESCAPE)
	check(menu.visible, "Esc opens the menu")
	check(menu._quit.pressed.get_connections().size() == 1, "Quit is connected")
