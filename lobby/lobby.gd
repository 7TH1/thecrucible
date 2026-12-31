extends Node3D
## The first map. The red sphere leads to the battle sim.

const BATTLE_SIM := "res://combat/ui/battle_screen.tscn"

var options := OptionsMenu.new()


func _ready() -> void:
	add_child(options)
	options.visibility_changed.connect(func() -> void: get_tree().paused = options.visible)
	$RedSphere/EventSpot.event = _enter_battle_sim


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not Events.busy:
		options.open()


func _enter_battle_sim() -> void:
	Events.change_map(BATTLE_SIM)
