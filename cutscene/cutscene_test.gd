extends Control
## Open cutscene_test.tscn and press F6 to watch a scene without playing up to it.

@export var scene_id := "test_scene"

var _button: Button


func _ready() -> void:
	theme = UiStyle.make_theme()
	_button = UiStyle.button("Play the scene again", _play)
	_button.add_theme_font_size_override("font_size", 20)
	_button.custom_minimum_size = Vector2(260, 56)
	$Center.add_child(_button)
	_play()


func _play() -> void:
	_button.visible = false
	await Cutscenes.play(scene_id)
	_button.visible = true
