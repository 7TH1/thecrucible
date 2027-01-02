class_name UnitView
extends Control
## The clickable area over a fighter, with their name, bars and stacks drawn under their feet.

signal clicked(unit: CombatUnit)
signal hovered(unit: CombatUnit)
signal unhovered

const WIDTH := 138.0
const PLATE := 84.0

var unit: CombatUnit
var state := {}
var selected := false
var targetable := false
var pick_text := "" ## Order in which this fighter was picked, such as "1" or "1, 3".
var incoming := 0
var lethal := false ## The incoming damage would defeat this fighter.


func setup(u: CombatUnit) -> void:
	unit = u
	state = u.snapshot()
	mouse_entered.connect(func() -> void: hovered.emit(unit))
	mouse_exited.connect(func() -> void: unhovered.emit())


## Fit over the paper doll, given the screen positions of its feet and head.
func fit(feet: Vector2, head: Vector2) -> void:
	position = Vector2(feet.x - WIDTH / 2, head.y)
	size = Vector2(WIDTH, feet.y - head.y + PLATE)


func show_state(new_state: Dictionary) -> void:
	state = new_state
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(unit)


func _draw() -> void:
	var font := get_theme_default_font()
	var top := size.y - PLATE
	var alive: bool = state.hp > 0
	if selected or targetable:
		var color := UiStyle.ACCENT if targetable else Color("f7d774")
		draw_rect(Rect2(1, 0, size.x - 2, size.y - 2), Color(color, 0.12))
		draw_rect(Rect2(1, 0, size.x - 2, size.y - 2), color, false, 2.0)
	var paper := Color(UiStyle.PAPER, 0.94 if alive else 0.5)
	draw_rect(Rect2(3, top + 4, size.x - 6, 47), paper)
	draw_string(font, Vector2(7, top + 17), unit.display_name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 14, 13, UiStyle.INK)
	if unit.is_hero and alive:
		for i in CombatUnit.MAX_AP:
			var at := Vector2(size.x - 13 - (CombatUnit.MAX_AP - 1 - i) * 10, top + 12)
			draw_circle(at, 3.6, UiStyle.ACCENT if i < state.ap else Color(UiStyle.INK, 0.2))
	var bar := Rect2(7, top + 22, size.x - 14, 14)
	draw_rect(bar, Color(UiStyle.INK, 0.8))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * state.hp / unit.max_hp, bar.size.y)), UiStyle.HEALTH)
	if state.shield > 0:
		var part := minf(1.0, float(state.shield) / unit.max_hp)
		draw_rect(Rect2(bar.position + Vector2(0, 10), Vector2(bar.size.x * part, 4)), UiStyle.SHIELD.lightened(0.25))
	var text := "%d/%d" % [state.hp, unit.max_hp]
	if state.shield > 0:
		text += "  +%d shield" % state.shield
	draw_string_outline(font, Vector2(bar.position.x, top + 33), text, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 11, 4, UiStyle.INK)
	draw_string(font, Vector2(bar.position.x, top + 33), text, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 11, Color.WHITE)
	draw_rect(Rect2(7, top + 40, size.x - 14, 6), Color(UiStyle.INK, 0.8))
	draw_rect(Rect2(7, top + 40, (size.x - 14) * state.stamina / unit.max_stamina, 6), UiStyle.STAMINA)
	if pick_text != "":
		draw_rect(Rect2(1, 0, 14 + 9 * pick_text.length(), 24), UiStyle.ACCENT)
		draw_string(font, Vector2(8, 18), pick_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
	if alive:
		_draw_chips(font, top + 53)
		if incoming > 0:
			draw_rect(Rect2(20, -2, size.x - 40, 18), UiStyle.ACCENT if lethal else UiStyle.INK)
			draw_string(font, Vector2(20, 12), "Incoming %d" % incoming, HORIZONTAL_ALIGNMENT_CENTER, size.x - 40, 12, Color.WHITE)


func _draw_chips(font: Font, y: float) -> void:
	var chips: Array[Array] = []
	if state.stun != CombatUnit.STUN_NONE:
		chips.append(["Stunned", UiStyle.INK])
	if state.openings > 0:
		chips.append(["Opening %d" % state.openings if state.openings > 1 else "Opening", UiStyle.ACCENT])
	if state.warnings > 0:
		chips.append(["Warning %d" % state.warnings, Color("a56a00")])
	if state.silenced:
		chips.append(["Muted", UiStyle.INK])
	if state.main_event:
		chips.append(["Main Event", UiStyle.ACCENT])
	for key: String in state.stacks:
		if state.stacks[key] > 0:
			chips.append(["%s %d" % [UiStyle.STACK_SHORT[key], state.stacks[key]], UiStyle.STACK_COLORS[key]])
	var x := 3.0
	for chip in chips:
		var width := font.get_string_size(chip[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 6
		if x + width > size.x:
			x = 3.0
			y += 16
		draw_rect(Rect2(x, y, width, 15), chip[1])
		draw_string(font, Vector2(x + 3, y + 11.5), chip[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
		x += width + 2
