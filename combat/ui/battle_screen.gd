extends Node
## The playable combat test. Turns clicks into Battle calls and plays back the events it returns.

const PANEL_HEIGHT := 206.0
const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
const LOBBY := "res://lobby/lobby.tscn"

static var _skip_setup := false
static var _speed := 0

var battle: Battle
var stage := Stage.new()
var ui := Control.new()
var views := {} ## CombatUnit -> UnitView
var hero: CombatUnit
var skill: SkillData ## The one picked, waiting for a target.
var picks: Array[Dictionary] = [] ## Targets chosen so far for a multi-target attack.
var busy := true
var options := OptionsMenu.new()

var _bottom := PanelContainer.new()
var _summary := UiStyle.label("", 13)
var _skills := GridContainer.new()
var _info := UiStyle.label("", 13)
var _end_turn: Button
var _options_button: Button
var _round_label := UiStyle.label("", 18)
var _queue_box := VBoxContainer.new()
var _queue_panel := PanelContainer.new()
var _log := RichTextLabel.new()
var _intent_boxes := {} ## Enemy -> VBoxContainer
var _popup_slots := {} ## CombatUnit -> popups still on screen, so they don't overlap


func _ready() -> void:
	add_child(stage)
	var layer := CanvasLayer.new()
	add_child(layer)
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.theme = UiStyle.make_theme()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	add_child(options)
	if _skip_setup:
		_skip_setup = false
		_start()
		return
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(center)
	var setup := SetupPanel.new()
	center.add_child(setup)
	setup.options_pressed.connect(options.open)
	setup.lobby_pressed.connect(Events.change_map.bind(LOBBY))
	setup.start.connect(func() -> void:
		center.queue_free()
		_start())


func _start() -> void:
	var config := SetupPanel.config
	var heroes: Array[CombatUnit] = []
	for pair: Array in config.team:
		heroes.append(Roster.make_hero(Database.find(pair[0]) as CharacterData, Database.find(pair[1]) as ClassData, config.level))
	var enemies: Array[CombatUnit] = []
	var encounter := Database.find(config.formation) as EncounterData
	for data in encounter.enemies:
		enemies.append(Roster.make_enemy(data, config.level, config.difficulty))
	for e in enemies: # Two of a kind become "Mannequin A" and "Mannequin B"
		var twins := enemies.filter(func(other: CombatUnit) -> bool: return other.data == e.data)
		if twins.size() > 1:
			e.display_name = "%s %s" % [e.data.name, "ABCDE"[twins.find(e)]]
	battle = Battle.new()
	battle.setup(heroes, enemies)
	stage.place(battle, encounter.spots)
	hero = heroes[0]
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_begin_round()


# --- Building the screen -----------------------------------------------------

func _build_ui() -> void:
	for u: CombatUnit in battle.heroes + battle.enemies:
		var view := UnitView.new()
		view.setup(u)
		view.clicked.connect(_unit_clicked)
		view.hovered.connect(_unit_hovered)
		view.unhovered.connect(_show_default_info)
		ui.add_child(view)
		views[u] = view
	for e in battle.enemies:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		ui.add_child(box)
		_intent_boxes[e] = box

	var top := HBoxContainer.new()
	top.position = Vector2(12, 8)
	top.add_theme_constant_override("separation", 8)
	ui.add_child(top)
	_round_label.add_theme_color_override("font_color", UiStyle.PAPER)
	top.add_child(_round_label)
	var speed := UiStyle.button("", func() -> void: pass)
	var show_speed := func() -> void: speed.text = "Speed x%d" % int(SPEEDS[_speed])
	speed.pressed.connect(func() -> void:
		_speed = (_speed + 1) % SPEEDS.size()
		show_speed.call())
	show_speed.call()
	top.add_child(speed)
	top.add_child(UiStyle.button("Log", func() -> void: _log.get_parent().visible = not _log.get_parent().visible))
	top.add_child(UiStyle.button("Change team", _leave.bind(false)))
	top.add_child(UiStyle.button("Back to lobby", Events.change_map.bind(LOBBY)))
	_options_button = UiStyle.button("Options", options.open)
	top.add_child(_options_button)

	_queue_panel.position = Vector2(12, 48)
	_queue_panel.custom_minimum_size.x = 340
	_queue_panel.add_theme_stylebox_override("panel", UiStyle.box(Color(UiStyle.PAPER, 0.93), UiStyle.INK, 1, 6))
	_queue_box.add_theme_constant_override("separation", 1)
	_queue_panel.add_child(_queue_box)
	ui.add_child(_queue_panel)

	ui.add_child(_bottom)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	_bottom.add_child(columns)
	_summary.custom_minimum_size.x = 176
	columns.add_child(_summary)
	_skills.columns = 4
	_skills.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	columns.add_child(_skills)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.clip_text = true
	_info.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_info.size_flags_vertical = Control.SIZE_FILL
	columns.add_child(_info)
	_end_turn = UiStyle.button("End Turn", _on_end_turn_pressed)
	_end_turn.custom_minimum_size = Vector2(112, 0)
	_end_turn.add_theme_font_size_override("font_size", 18)
	columns.add_child(_end_turn)

	var log_panel := PanelContainer.new()
	log_panel.visible = false
	log_panel.position = Vector2(12, 48)
	log_panel.size = Vector2(430, 420)
	log_panel.z_index = 5
	_log.scroll_following = true
	_log.add_theme_font_size_override("normal_font_size", 13)
	log_panel.add_child(_log)
	ui.add_child(log_panel)


func _layout() -> void:
	var area := ui.get_viewport_rect().size
	_bottom.position = Vector2(0, area.y - PANEL_HEIGHT)
	_bottom.size = Vector2(area.x, PANEL_HEIGHT)
	for u: CombatUnit in views:
		var view: UnitView = views[u]
		view.fit(stage.screen_point(u), stage.screen_point(u, 1.0))
	for e in battle.enemies:
		var view: UnitView = views[e]
		var box: VBoxContainer = _intent_boxes[e]
		box.reset_size()
		if battle.enemies.size() == 1: # A boss has too many attacks to stack above its head
			box.position = Vector2(view.position.x + UnitView.WIDTH + 62, view.position.y + 60)
		else:
			box.position = Vector2(view.position.x + (UnitView.WIDTH - box.size.x) / 2, view.position.y - box.size.y - 4)


# --- Refreshing --------------------------------------------------------------

func _refresh() -> void:
	if hero == null or not hero.can_act():
		for h in battle.heroes:
			if h.can_act():
				hero = h
				break
	_round_label.text = "Round %d" % battle.round_number
	for u: CombatUnit in views:
		var view: UnitView = views[u]
		view.selected = u == hero and not busy
		view.targetable = _targetable(u)
		view.pick_text = _pick_numbers(func(pick: Dictionary) -> bool: return pick.enemy == u)
		view.incoming = 0
		if u.is_hero and not battle.resolving:
			var pure := battle.expected_pure_damage(u)
			var attacks := battle.expected_damage(u)
			view.incoming = attacks + pure
			view.lethal = pure + maxi(0, attacks - u.shield) >= u.hp
		view.show_state(u.snapshot())
	_refresh_intents()
	_refresh_queue()
	_refresh_skills()
	_end_turn.disabled = busy
	_end_turn.text = "Confirm\n%d of %d" % [picks.size(), battle.max_picks(skill)] if not picks.is_empty() else "End Turn"
	_layout()
	_show_default_info()


func _targetable(u: CombatUnit) -> bool:
	if busy or skill == null or not battle.can_target(hero, skill, u):
		return false
	if skill.clashes(): # Only enemies with an attack left to pick, or already picked
		return not battle.make_pick(hero, skill, u, null, picks).is_empty() \
				or picks.any(func(pick: Dictionary) -> bool: return pick.enemy == u)
	return true


func _is_multi() -> bool:
	return skill != null and skill.is_multi()


func _pick_numbers(matches: Callable) -> String:
	var numbers := PackedStringArray()
	for i in picks.size():
		if matches.call(picks[i]):
			numbers.append(str(i + 1))
	return ", ".join(numbers)


func _refresh_intents() -> void:
	for e: CombatUnit in _intent_boxes:
		var box: VBoxContainer = _intent_boxes[e]
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
		for n in battle.live_intents(e):
			box.add_child(_intent_chip(n))


func _intent_chip(n: Intent) -> Button:
	var names := PackedStringArray()
	for t in n.targets:
		names.append(t.display_name)
	var who := "all" if n.targets.size() == battle.living(battle.heroes).size() and n.targets.size() > 1 else ", ".join(names)
	var text := "%s %d > %s" % [n.skill.name, battle.incoming_damage(n, n.targets[0]), who]
	var item := battle.queue_item(n.claimed_by)
	if not item.is_empty():
		text = "%s %d vs %s" % [n.skill.name, battle.incoming_damage(n, item.hero, false), item.hero.display_name]
	var picked := _pick_numbers(func(pick: Dictionary) -> bool: return pick.intent == n)
	if picked != "":
		text = "[%s] %s" % [picked, text]
	var chip := UiStyle.button(text, _intent_clicked.bind(n))
	chip.add_theme_font_size_override("font_size", 12)
	var color := Color("f3e9d3")
	if n.skill.is_breaker():
		color = Color("f0b45c")
	if not item.is_empty():
		color = Color("a9c9a4")
	elif picked != "":
		color = Color("e9a596")
	for state: String in ["normal", "pressed"]:
		chip.add_theme_stylebox_override(state, UiStyle.box(color, UiStyle.INK, 1, 3))
	chip.add_theme_stylebox_override("hover", UiStyle.box(color.lightened(0.4), UiStyle.ACCENT, 2, 3))
	chip.mouse_entered.connect(_intent_hovered.bind(n))
	chip.mouse_exited.connect(_show_default_info)
	return chip


func _refresh_queue() -> void:
	for child in _queue_box.get_children():
		_queue_box.remove_child(child)
		child.queue_free()
	_queue_panel.visible = not battle.queue.is_empty()
	for i in battle.queue.size():
		var item := battle.queue[i]
		var row := HBoxContainer.new()
		var where: String = ", ".join(item.enemies.map(func(e: CombatUnit) -> String: return e.display_name))
		if not item.openings.is_empty():
			where += " (Opening)"
		elif item.intents.is_empty():
			where += " (no match)"
		elif (item.skill as SkillData).clashes():
			where += " (%d clashes)" % item.intents.size() if item.intents.size() > 1 else " (1 clash)"
		var text := UiStyle.label("%d. %s: %s > %s" % [i + 1, item.hero.display_name, item.skill.name, where], 12)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		if not battle.resolving:
			var up := UiStyle.button("Up", func() -> void:
				if not busy:
					battle.move_in_queue(item.id, -1)
					_refresh())
			up.disabled = i == 0
			var remove := UiStyle.button("X", func() -> void:
				if not busy:
					battle.unqueue(item.id)
					_refresh())
			for b: Button in [up, remove]:
				b.add_theme_font_size_override("font_size", 11)
				for state: String in ["normal", "hover", "pressed", "disabled"]:
					var style := (ui.theme.get_stylebox(state, "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
					style.set_content_margin_all(2)
					style.content_margin_left = 6
					style.content_margin_right = 6
					b.add_theme_stylebox_override(state, style)
				row.add_child(b)
		_queue_box.add_child(row)
	_queue_panel.reset_size()


func _refresh_skills() -> void:
	for child in _skills.get_children():
		_skills.remove_child(child)
		child.queue_free()
	_summary.text = "%s, %s\nAction points %d/%d\n\nPower %d   Will %d\nPerception %d   Speed %d\nSkill %d\nDodge %d%%  Counter %d%%\nBlock %d%%  Crit %d%%" % [
		hero.display_name, hero.job.name, hero.ap, Database.rules.action_points, hero.stat(Stats.Primary.POWER), hero.stat(Stats.Primary.WILL),
		hero.stat(Stats.Primary.PERCEPTION), roundi(hero.speed()), hero.stat(Stats.Primary.SKILL), hero.chance(Stats.Special.DODGE), hero.chance(Stats.Special.COUNTER),
		hero.chance(Stats.Special.BLOCK), hero.chance(Stats.Special.CRIT)]
	for i in hero.skills.size():
		var option := hero.skills[i]
		var reason := battle.why_not(hero, option)
		var b := UiStyle.button("%s\n%d AP  %s" % [option.name, option.cost, "Attack" if option.is_attack() else "Instant"], _skill_clicked.bind(option))
		b.add_theme_font_size_override("font_size", 13)
		b.custom_minimum_size = Vector2(132, 86)
		b.disabled = busy or reason != ""
		b.toggle_mode = true
		b.button_pressed = option == skill
		b.mouse_entered.connect(func() -> void: _info.text = _skill_text(option))
		b.mouse_exited.connect(_show_default_info)
		_skills.add_child(b)


# --- Information panel -------------------------------------------------------

func _skill_text(option: SkillData) -> String:
	var text := "%s (%d AP)\n%s" % [option.name, option.cost, option.describe()]
	if option.hit_count > 1:
		text += " Split over %d hits." % option.hit_count
	if option.cooldown > 0:
		text += " Usable every %d turns." % (option.cooldown + 1)
	var reason := battle.why_not(hero, option)
	if reason != "" and not busy:
		text += "\n" + reason
	return text


func _show_default_info() -> void:
	if busy:
		_info.text = ""
	elif _is_multi():
		var what := "declared attacks" if skill.clashes() else "enemies"
		_info.text = _skill_text(skill) + "\nPick up to %d %s, in order (%d picked). Click one again to remove it. Confirm or Enter uses fewer. Esc cancels." % [
			battle.max_picks(skill), what, picks.size()]
	elif skill != null:
		_info.text = _skill_text(skill) + "\nPick a target. Esc cancels."
	else:
		_info.text = "Pick a skill, then a target. Click an enemy's declared attack to match that one.\n\nKeys: 1 to 8 skills, Tab next hero, Space end turn, Esc options."


func _intent_hovered(n: Intent) -> void:
	if skill != null and skill.is_attack() and _targetable(n.enemy):
		_show_forecast(n.enemy, n if n.claimed_by < 0 else null)
		return
	var text := "%s from %s" % [n.skill.name, n.enemy.display_name]
	for t in n.targets:
		text += "\n%s takes %d if unguarded" % [t.display_name, battle.incoming_damage(n, t)]
	if n.skill.is_breaker():
		text += "\nDrains %d Stamina, or %d if unguarded. %d%% of that goes through a full shield." % [
			n.skill.stamina_drain, n.skill.stamina_drain * n.skill.unguarded_drain / 100.0, n.skill.drain_through_shield]
	if not n.skill.can_be_locked:
		text += "\nCan't be locked."
	elif not n.can_be_locked():
		text += "\nCan't be locked again until it has been used."
	if skill != null and battle.can_target(hero, skill, n.enemy, n):
		text += "\nClick to use %s." % skill.name
	_info.text = text


func _unit_hovered(u: CombatUnit) -> void:
	if skill != null and skill.is_attack() and _targetable(u):
		_show_forecast(u, null)
		return
	var text := "%s: Power %d, Speed %d, Skill %d, Stamina %d/%d" % [u.display_name, u.stat(Stats.Primary.POWER), roundi(u.speed()), u.stat(Stats.Primary.SKILL), u.stamina, u.max_stamina]
	if not u.is_hero and u.alive() and u.stun == CombatUnit.STUN_NONE:
		if (u.data as EnemyData).casts.is_empty():
			text += "\nNever casts"
		else:
			text += "\nNext cast: %s" % ("this coming round" if u.cast_wait <= 1 else "in %d rounds" % u.cast_wait)
		for move: EnemyMove in u.locked:
			var left: int = u.ready_round[move] - battle.round_number - 1
			if left > 0:
				text += "\nLocked: no %s next turn" % move.skill.name if left == 1 else "\nLocked: no %s for the next %d turns" % [move.skill.name, left]
	for id: String in u.stacks:
		var s := Database.status(id)
		text += "\n%s%s: %s" % [s.name, "" if s.is_switch() else " %d" % u.stacks[id], s.describe()]
	_info.text = text


func _show_forecast(e: CombatUnit, n: Intent) -> void:
	var f := battle.forecast(hero, skill, e, n)
	var text := "%s > %s\n%d damage, %d%% to hit, %d%% crit" % [skill.name, e.display_name, f.damage, f.hit, f.crit]
	if f.opening:
		text += "\nStrikes an Opening: 50% more damage and no reply."
	elif f.unguarded:
		text += "\nUnguarded: 50% more damage."
	else:
		text += "\n%s strikes first.\n%s's reply: %d damage, %d%% to hit" % [hero.display_name if f.first else e.display_name, e.display_name, f.reply, f.reply_hit]
	if f.double:
		text += "\nFast enough to double with a Normal Attack."
	_info.text = text


# --- Input -------------------------------------------------------------------

## Right click cancels anywhere. Fighters and panels keep mouse clicks from reaching _unhandled_input().
func _input(event: InputEvent) -> void:
	if battle != null and not busy and not options.visible and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_cancel()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_ESCAPE: # Backs out of one thing at a time, then opens the options
		if skill != null:
			_cancel()
		else:
			options.open()
		return
	if battle == null or busy or options.visible:
		return
	match event.keycode:
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			if not picks.is_empty():
				_confirm_picks()
			elif event.keycode == KEY_SPACE:
				_on_end_turn()
		KEY_TAB:
			for step in range(1, 4):
				var next := battle.heroes[(hero.index + step) % battle.heroes.size()]
				if next.can_act():
					_select_hero(next)
					break
		_:
			var i: int = event.keycode - KEY_1
			if i >= 0 and i < hero.skills.size() and battle.why_not(hero, hero.skills[i]) == "":
				_skill_clicked(hero.skills[i])


func _cancel() -> void:
	skill = null
	picks.clear()
	_refresh()


func _select_hero(h: CombatUnit) -> void:
	hero = h
	skill = null
	picks.clear()
	_refresh()


func _skill_clicked(option: SkillData) -> void:
	if busy:
		return
	if option == skill:
		_cancel()
		return
	skill = option
	picks.clear()
	match skill.target:
		SkillData.Target.SELF, SkillData.Target.ALL_ALLIES, SkillData.Target.ALL_FOES: _use(hero, null)
		_: _refresh()


func _unit_clicked(u: CombatUnit) -> void:
	if busy:
		return
	if _targetable(u):
		_use(u, null)
	elif u.is_hero and u.can_act():
		_select_hero(u)


func _intent_clicked(n: Intent) -> void:
	if not busy and skill != null and battle.can_target(hero, skill, n.enemy, n):
		_use(n.enemy, n)


## Adds a target to a multi-target attack, or removes it if it was already picked.
func _pick(target: CombatUnit, n: Intent) -> void:
	var clashes := skill.clashes()
	for i in picks.size():
		if (picks[i].intent == n) if clashes and n != null else (not clashes and picks[i].enemy == target):
			var moved: bool = not clashes and n != null and n.claimed_by < 0 and picks[i].intent != n
			if moved: # Same enemy, but a different one of its attacks
				picks[i].intent = n
			else:
				picks.remove_at(i)
			_refresh()
			return
	var pick := battle.make_pick(hero, skill, target, n, picks)
	if not pick.is_empty():
		picks.append(pick)
	elif clashes: # Every attack of this enemy is picked, so clicking it again clears them
		picks.assign(picks.filter(func(p: Dictionary) -> bool: return p.enemy != target))
	if picks.size() >= battle.max_picks(skill):
		_confirm_picks()
	else:
		_refresh()


func _confirm_picks() -> void:
	battle.queue_picks(hero, skill, picks)
	_cancel()


func _use(target: CombatUnit, n: Intent) -> void:
	if _is_multi():
		_pick(target, n)
		return
	var used := skill
	skill = null
	if used.is_attack():
		battle.queue_attack(hero, used, target, n)
		_refresh()
		return
	busy = true
	_end_turn.disabled = true
	await _play(battle.use_instant(hero, used, target, n))
	if battle.outcome() != Battle.ONGOING:
		_finish()
		return
	busy = false
	_refresh()


# --- Playing rounds ----------------------------------------------------------

func _begin_round() -> void:
	busy = true
	await _wait(0.5)
	await _play(battle.begin_round())
	if battle.outcome() != Battle.ONGOING:
		_finish()
		return
	if battle.living(battle.heroes).all(func(h: CombatUnit) -> bool: return not h.can_act()):
		_on_end_turn()
		return
	busy = false
	_refresh()


## The button ends the turn, or confirms the picks of a multi-target attack.
func _on_end_turn_pressed() -> void:
	if busy:
		return
	if picks.is_empty():
		_on_end_turn()
	else:
		_confirm_picks()


func _on_end_turn() -> void:
	busy = true
	skill = null
	picks.clear()
	battle.end_turn()
	_refresh()
	while battle.has_steps():
		await _play(battle.resolve_step())
		_refresh()
		await _wait(0.2)
	if battle.outcome() != Battle.ONGOING:
		_finish()
	else:
		_begin_round()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds / SPEEDS[_speed]).timeout


func _play(events: Array[Dictionary]) -> void:
	for event in events:
		var src: CombatUnit = event.get("src")
		var dst: CombatUnit = event.get("dst")
		for u: CombatUnit in views:
			(views[u] as UnitView).show_state(event.state[u])
			stage.pose(u, event.state[u])
		var pause := 0.28
		match String(event.type):
			"round":
				_log_line("\n[b]Round %d[/b]" % event.round)
				_round_label.text = "Round %d" % event.round
				pause = 0.1
			"phase":
				_log_line("[i]%s[/i]" % event.text)
				pause = 0.15
			"death": pause = 0.15
			"cast":
				_log_line("%s uses %s." % [src.display_name, event.text])
				_popup(src, event.text, UiStyle.PAPER)
			"attack":
				_log_line("%s: %s on %s." % [src.display_name, event.text, dst.display_name])
				_popup(src, event.text, UiStyle.PAPER)
			"clash": pause = 0.05
			"hit":
				stage.lunge(src, 0.35 / SPEEDS[_speed])
				await _wait(0.12)
				stage.shake(dst, 0.4 / SPEEDS[_speed])
				var tags := ""
				for tag: String in ["crit", "blocked", "counter", "unguarded"]:
					if event[tag]:
						tags += " " + tag
				var amount: String = "-%d" % event.amount
				if event.absorbed > 0:
					amount += " (%d shield)" % event.absorbed
				_popup(dst, amount + ("!" if event.crit else ""), Color("ffd45c") if event.crit else Color("ff8f86"), 24 if event.crit else 20)
				_log_line("  %s hits %s: %s%s" % [src.display_name, dst.display_name, amount, tags])
				pause = 0.42
			"dodge":
				stage.lunge(src, 0.35 / SPEEDS[_speed])
				_popup(dst, "Dodged", Color.WHITE)
				_log_line("  %s dodges %s." % [dst.display_name, src.display_name])
				pause = 0.42
			"damage":
				stage.shake(dst, 0.4 / SPEEDS[_speed])
				_popup(dst, "-%d %s" % [event.amount, event.label], Color("ff6f7d") if event.label == Database.status("ST009").name else Color("9fdc7a"), 20)
				_log_line("  %s takes %d from %s." % [dst.display_name, event.amount, event.label])
			"heal":
				_popup(dst, "+%d" % event.amount, Color("9ff0b0"), 20)
				_log_line("  %s heals %d." % [dst.display_name, event.amount])
			_: # buff, stack, note, stun
				_popup(dst, event.text, Color("ffd45c") if event.type == "stun" else UiStyle.PAPER)
				_log_line("  %s: %s" % [dst.display_name, event.text])
		if event.type == "death":
			_log_line("  %s falls." % dst.display_name)
		await _wait(pause)


func _log_line(text: String) -> void:
	_log.append_text(text + "\n")


func _popup(u: CombatUnit, text: String, color: Color, size := 16) -> void:
	var label := UiStyle.label(text, size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", UiStyle.INK)
	label.add_theme_constant_override("outline_size", 7)
	label.z_index = 3
	ui.add_child(label)
	var slot: int = _popup_slots.get(u, 0)
	_popup_slots[u] = slot + 1
	var at := stage.screen_point(u, 0.72) + Vector2(-label.get_minimum_size().x / 2, (slot % 4) * 22)
	label.position = at
	var tween := create_tween()
	var time := 1.1 / sqrt(SPEEDS[_speed])
	tween.tween_property(label, "position:y", at.y - 36, time)
	tween.parallel().tween_property(label, "modulate:a", 0.0, time * 0.4).set_delay(time * 0.6)
	tween.tween_callback(func() -> void:
		_popup_slots[u] -= 1
		label.queue_free())


func _finish() -> void:
	busy = true
	battle.queue.clear()
	_refresh()
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.z_index = 10
	ui.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	panel.add_child(rows)
	var won := battle.outcome() == Battle.WON
	rows.add_child(UiStyle.label("You won in %d rounds" % battle.round_number if won else "Your team fell in round %d" % battle.round_number, 26))
	var buttons := HBoxContainer.new()
	buttons.add_child(UiStyle.button("Fight again", _leave.bind(true)))
	buttons.add_child(UiStyle.button("Change team", _leave.bind(false)))
	buttons.add_child(UiStyle.button("Back to lobby", Events.change_map.bind(LOBBY)))
	rows.add_child(buttons)


func _leave(again: bool) -> void:
	_skip_setup = again
	get_tree().reload_current_scene()
