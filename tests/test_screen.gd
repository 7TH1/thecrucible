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
		root.push_input(event)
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
	var script: GDScript = load("res://combat/ui/battle_screen.gd")
	script._skip_setup = true
	script._speed = 2
	change_scene_to_file(Screen)
	await process_frame
	await process_frame
	var screen := current_scene
	await _until_idle(screen)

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
	print("%d failed" % _failures)
	quit(1 if _failures > 0 else 0)
