class_name CutsceneCutout
extends TextureRect
## One actor, standing up from the page like a paper cutout. Feet stay behind the text box.

const TALL := 450.0
const FEET := 165.0 ## Distance from the bottom of the screen
const QUIET := Color(0.62, 0.58, 0.62)

var _slide: Tween
var _light: Tween


func _init(portrait: Texture2D, x: float) -> void:
	texture = portrait
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wide := TALL * portrait.get_width() / portrait.get_height()
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -wide / 2
	offset_right = wide / 2
	offset_top = -FEET - TALL
	offset_bottom = -FEET
	pivot_offset = Vector2(wide / 2, TALL)
	_set_x(x)
	flip_h = x > 0.5
	self_modulate = QUIET

	var shadow := TextureRect.new()
	shadow.texture = portrait
	shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.show_behind_parent = true
	shadow.modulate = Color(0, 0, 0, 0.35)
	shadow.size = Vector2(wide, TALL)
	shadow.position = Vector2(12, 8)
	shadow.flip_h = flip_h
	add_child(shadow)


func unfold() -> void:
	scale.y = 0.0
	create_tween().tween_property(self, "scale:y", 1.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func fold_away() -> void:
	var tween := create_tween()
	tween.tween_property(self, "scale:y", 0.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


func slide_to(x: float) -> void:
	if _slide:
		_slide.kill()
	_slide = create_tween()
	_slide.tween_method(_set_x, anchor_left, x, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## The one who talks is bright and in front.
func set_talking(talking: bool) -> void:
	if talking:
		move_to_front()
	if _light:
		_light.kill()
	_light = create_tween()
	_light.tween_property(self, "self_modulate", Color.WHITE if talking else QUIET, 0.15)


func _set_x(x: float) -> void:
	# Each may push the other along; without that, Godot clamps it and stretches the cutout.
	set_anchor(SIDE_LEFT, x, true, true)
	set_anchor(SIDE_RIGHT, x, true, true)
