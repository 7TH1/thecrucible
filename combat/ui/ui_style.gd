class_name UiStyle
extends RefCounted
## Colors and the shared theme: ink on cut paper.

const INK := Color("33272f")
const PAPER := Color("f3e9d3")
const ACCENT := Color("a8323e")
const HEALTH := Color("b8404a")
const SHIELD := Color("4b83b8")
const STAMINA := Color("d79b2b")

const STACK_COLORS := {
	"power_up": Color("b8512c"), "weaken": Color("75657c"), "poison": Color("4e7d3a"), "fortify": Color("3f6c96"),
	"smug": Color("94602a"), "slippery": Color("2c8480"), "slow": Color("5b5f80"), "pent_up": Color("8a3f7c"),
	"bleed": Color("9c1f2e"),
}
const STACK_SHORT := {
	"power_up": "Power", "weaken": "Weak", "poison": "Poison", "fortify": "Fort", "smug": "Smug",
	"slippery": "Slip", "slow": "Slow", "pent_up": "Pent", "bleed": "Bleed",
}


static func box(color: Color, border := Color(INK, 0.55), width := 1, margin := 8.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(margin)
	return style


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 14
	theme.set_stylebox("panel", "PanelContainer", box(PAPER, INK, 2, 10))
	for type: String in ["Label", "RichTextLabel"]:
		theme.set_color("font_color" if type == "Label" else "default_color", type, INK)
	for type: String in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type, box(Color("e6d6b4"), Color(INK, 0.6), 1, 6))
		theme.set_stylebox("hover", type, box(Color("fff7e2"), ACCENT, 2, 6))
		theme.set_stylebox("pressed", type, box(Color("e9b9a6"), ACCENT, 2, 6))
		theme.set_stylebox("disabled", type, box(Color("cfc4b0"), Color(INK, 0.25), 1, 6))
		theme.set_stylebox("focus", type, StyleBoxEmpty.new())
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			theme.set_color(state, type, INK)
		theme.set_color("font_disabled_color", type, Color(INK, 0.5))
	return theme


static func label(text: String, size := 14) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	return node


static func button(text: String, action: Callable) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	node.pressed.connect(action)
	return node
