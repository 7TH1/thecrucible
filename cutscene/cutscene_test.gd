extends Control
## Open cutscene_test.tscn and press F6 to watch a scene without playing up to it.

@export var scene_ids: Array[String] = ["test_scene", "test_scene_later"]

var _rows := VBoxContainer.new()


func _ready() -> void:
	theme = UiStyle.make_theme()
	$Center.add_child(_rows)
	_rows.add_theme_constant_override("separation", 12)
	for id in scene_ids:
		var b := UiStyle.button("Play %s" % id, _play.bind(id))
		b.add_theme_font_size_override("font_size", 20)
		b.custom_minimum_size = Vector2(300, 56)
		_rows.add_child(b)
	_play(scene_ids[0])


func _play(id: String) -> void:
	_rows.visible = false
	await Cutscenes.play(id)
	_rows.visible = true
