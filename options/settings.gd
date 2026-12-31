extends Node
## The player's options, loaded and applied when the game starts. Autoloaded as Settings.
## Play every sound effect on the "SFX" audio bus so the volume slider reaches it.

const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
const SFX_BUS := &"SFX"

var path := "user://settings.cfg" ## Tests point this at another file.
var resolution := RESOLUTIONS[0]
var sfx_volume := 1.0 ## 0 is silent, 1 is full volume.


func _ready() -> void:
	load_file()
	_apply_volume()
	if resolution != get_window().size:
		_apply_resolution()


func set_resolution(value: Vector2i) -> void:
	resolution = value
	_apply_resolution()
	save_file()


func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	_apply_volume()
	save_file()


func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return # First launch
	var saved: Vector2i = file.get_value("video", "resolution", resolution)
	if saved in RESOLUTIONS:
		resolution = saved
	sfx_volume = clampf(file.get_value("audio", "sfx_volume", sfx_volume), 0.0, 1.0)


func save_file() -> void:
	var file := ConfigFile.new()
	file.set_value("video", "resolution", resolution)
	file.set_value("audio", "sfx_volume", sfx_volume)
	var error := file.save(path)
	if error != OK:
		push_warning("Could not save the options: %s" % error_string(error))


func _apply_volume() -> void:
	var bus := AudioServer.get_bus_index(SFX_BUS)
	AudioServer.set_bus_volume_linear(bus, sfx_volume)
	AudioServer.set_bus_mute(bus, sfx_volume == 0.0)


## A window as large as the monitor would push its title bar off screen, so that fills the screen instead.
func _apply_resolution() -> void:
	if Engine.is_embedded_in_editor(): # The editor's Game tab decides the size
		return
	var window := get_window()
	var screen := DisplayServer.screen_get_size(window.current_screen)
	if screen.x > 0 and (resolution.x >= screen.x or resolution.y >= screen.y):
		window.mode = Window.MODE_FULLSCREEN
		return
	window.mode = Window.MODE_WINDOWED
	window.size = resolution
	window.move_to_center()
