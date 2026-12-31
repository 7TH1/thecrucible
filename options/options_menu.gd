class_name OptionsMenu
extends CanvasLayer
## Video, audio and quit. Covers the screen and blocks clicks to whatever is behind it.

var _resolutions: Array[Button] = []
var _slider := HSlider.new()
var _percent := UiStyle.label("", 16)
var _close: Button
var _quit: Button
var _blip := AudioStreamPlayer.new()


func _ready() -> void:
	layer = 10
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS # Maps pause while the menu is open
	_blip.stream = _make_blip()
	_blip.bus = Settings.SFX_BUS
	add_child(_blip)

	var shade := ColorRect.new()
	shade.color = Color(UiStyle.INK, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = UiStyle.make_theme()
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PAPER, UiStyle.INK, 2, 22))
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 420
	rows.add_theme_constant_override("separation", 10)
	panel.add_child(rows)
	rows.add_child(UiStyle.label("Options", 28))

	rows.add_child(UiStyle.label("Video", 20))
	rows.add_child(UiStyle.label("Resolution", 16))
	var sizes := HBoxContainer.new()
	sizes.add_theme_constant_override("separation", 8)
	rows.add_child(sizes)
	var group := ButtonGroup.new()
	for value in Settings.RESOLUTIONS:
		var b := UiStyle.button("%d x %d" % [value.x, value.y], Settings.set_resolution.bind(value))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = value == Settings.resolution
		b.custom_minimum_size.y = 38
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sizes.add_child(b)
		_resolutions.append(b)
	if Engine.is_embedded_in_editor():
		var note := UiStyle.label("The editor's Game tab controls the window size, so this choice shows the next time the game runs in its own window.", 13)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(note)

	rows.add_child(_gap())
	rows.add_child(UiStyle.label("Audio", 20))
	var heading := HBoxContainer.new()
	rows.add_child(heading)
	var title := UiStyle.label("Sound effects", 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	heading.add_child(_percent)
	_slider.max_value = 100
	_slider.step = 5
	_slider.custom_minimum_size.y = 28
	_slider.add_theme_stylebox_override("slider", UiStyle.box(Color("cdbb95"), Color(UiStyle.INK, 0.6), 1, 5))
	for state: String in ["grabber_area", "grabber_area_highlight"]:
		_slider.add_theme_stylebox_override(state, UiStyle.box(UiStyle.ACCENT, UiStyle.INK, 1, 5))
	var handle := Image.create_empty(12, 26, false, Image.FORMAT_RGBA8)
	handle.fill(UiStyle.INK)
	for state: String in ["grabber", "grabber_highlight"]:
		_slider.add_theme_icon_override(state, ImageTexture.create_from_image(handle))
	_slider.value = roundf(Settings.sfx_volume * 100)
	_slider.value_changed.connect(_on_volume_changed)
	rows.add_child(_slider)
	_show_percent()

	rows.add_child(_gap())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	rows.add_child(buttons)
	_quit = UiStyle.button("Quit game", func() -> void: get_tree().quit())
	_close = UiStyle.button("Back", close)
	for b: Button in [_quit, _close]:
		b.custom_minimum_size.y = 42
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		buttons.add_child(b)


func open() -> void:
	visible = true


func close() -> void:
	_slider.release_focus()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _on_volume_changed(value: float) -> void:
	Settings.set_sfx_volume(value / 100)
	_show_percent()
	_blip.play()


func _show_percent() -> void:
	_percent.text = "%d%%" % roundi(_slider.value)


func _gap() -> Control:
	var node := Control.new()
	node.custom_minimum_size.y = 6
	return node


## A short, soft beep, so the slider can be judged by ear.
func _make_blip() -> AudioStreamWAV:
	var rate := 22050
	var count := roundi(rate * 0.12)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var fade := minf(i / 60.0, 1.0) * pow(1.0 - float(i) / count, 2)
		data.encode_s16(i * 2, roundi(sin(TAU * 660 * i / rate) * fade * 14000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav
