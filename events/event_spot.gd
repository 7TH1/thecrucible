class_name EventSpot
extends Node3D
## A place on a map where the player can press Interact. The prompt floats at this node's position.

const GROUP := &"event_spots"

@export var prompt := "Interact"
@export var reach := 2.0 ## How close the player must stand, in meters along the floor.

var event := Callable() ## What happens. See event_manager.gd.

var _label := Label3D.new()


func _ready() -> void:
	add_to_group(GROUP)
	_label.text = "%s\n[Enter or left click]" % prompt
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 48
	_label.pixel_size = 0.006
	_label.outline_size = 14
	_label.modulate = UiStyle.PAPER
	_label.outline_modulate = UiStyle.INK
	_label.visible = false
	add_child(_label)


func show_prompt(value: bool) -> void:
	_label.visible = value
