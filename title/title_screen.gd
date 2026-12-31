extends Node
## The first screen of the game, in front of the empty popup-book stage.

const LOBBY := "res://lobby/lobby.tscn"

var options := OptionsMenu.new()
var start_button := UiStyle.button("Start", Events.change_map.bind(LOBBY))
var options_button := UiStyle.button("Options", options.open)
var quit_button := UiStyle.button("Quit", func() -> void: get_tree().quit())


func _ready() -> void:
	add_child(Stage.new())
	var layer := CanvasLayer.new()
	add_child(layer)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = UiStyle.make_theme()
	layer.add_child(center)
	add_child(options)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	center.add_child(rows)
	var title := UiStyle.label("The Crucible", 104)
	title.add_theme_color_override("font_color", UiStyle.PAPER)
	title.add_theme_color_override("font_outline_color", UiStyle.INK)
	title.add_theme_constant_override("outline_size", 28)
	rows.add_child(title)
	var gap := Control.new()
	gap.custom_minimum_size.y = 50
	rows.add_child(gap)
	for b: Button in [start_button, options_button, quit_button]:
		b.custom_minimum_size = Vector2(260, 56)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.add_theme_font_size_override("font_size", 24)
		rows.add_child(b)
