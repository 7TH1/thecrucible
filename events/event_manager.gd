extends CanvasLayer
## Runs the events of maps the player walks around on. Autoloaded as Events.
##
## To make something interactable, add an EventSpot to the map and give it an event, which is any function:
##   $Door/EventSpot.event = _open_door
## An event can wait for things with "await". The player can't walk or interact until it returns.

const FADE_TIME := 0.25

## True while an event runs or the map changes.
var busy: bool:
	get:
		return _running or _changing_map
var spot: EventSpot ## The one the player would use now, or null.

var _running := false
var _changing_map := false
var _fade := ColorRect.new()


func _ready() -> void:
	layer = 100
	_fade.color = Color("1a141f")
	_fade.modulate.a = 0.0
	_fade.visible = false
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)


func _process(_delta: float) -> void:
	var nearest := _nearest_spot()
	if is_instance_valid(spot) and spot != nearest:
		spot.show_prompt(false)
	spot = nearest
	if spot != null:
		spot.show_prompt(true)


## Buttons and menus take their clicks first, so those never count as Interact.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not busy and is_instance_valid(spot):
		get_viewport().set_input_as_handled()
		run(spot.event)


func run(event: Callable) -> void:
	if busy:
		return
	_running = true
	await event.call()
	_running = false


## Fades out, opens another scene and fades in. In an event, make this the last step and don't await it:
## the map that the event belongs to is gone afterwards.
func change_map(path: String) -> void:
	if _changing_map:
		return
	_changing_map = true
	_fade.visible = true # Also blocks clicks
	await create_tween().tween_property(_fade, "modulate:a", 1.0, FADE_TIME).finished
	var error := get_tree().change_scene_to_file(path)
	if error == OK:
		await get_tree().scene_changed
	else:
		push_error("Could not open the map %s: %s" % [path, error_string(error)])
	_running = false
	_changing_map = false
	await create_tween().tween_property(_fade, "modulate:a", 0.0, FADE_TIME).finished
	if not _changing_map:
		_fade.visible = false


func _nearest_spot() -> EventSpot:
	var walker := get_tree().get_first_node_in_group(Walker.GROUP) as Walker
	if walker == null or busy:
		return null
	var nearest: EventSpot = null
	var best := INF
	for candidate: EventSpot in get_tree().get_nodes_in_group(EventSpot.GROUP):
		var offset := candidate.global_position - walker.global_position
		var distance := Vector2(offset.x, offset.z).length()
		if distance <= candidate.reach and distance < best:
			nearest = candidate
			best = distance
	return nearest
