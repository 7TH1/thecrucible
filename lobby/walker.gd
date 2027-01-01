class_name Walker
extends CharacterBody3D
## The character the player moves around a map: WASD to slide, Space to jump.

const GROUP := &"walker"

@export var speed := 6.0
@export var acceleration := 60.0
@export var jump_height := 1.4
@export var rise_time := 0.167 ## Seconds from the floor to the top of the jump.
@export var fall_time := 0.133 ## Seconds from the top back to the floor.

var _jump_wanted := 0.0 ## Seconds left in which an early press still counts.
var _was_on_floor := true
var _squash: Tween

@onready var _sprite: Sprite3D = $Sprite


func _ready() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	var direction := Vector2.ZERO
	_jump_wanted -= delta
	if Events.busy:
		_jump_wanted = 0.0
	else:
		direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if Input.is_action_just_pressed("jump"):
			_jump_wanted = 0.1
	var flat := Vector2(velocity.x, velocity.z).move_toward(direction * speed, acceleration * delta)
	velocity.x = flat.x
	velocity.z = flat.y
	if direction.x != 0.0:
		_sprite.flip_h = direction.x < 0.0

	if is_on_floor() and _jump_wanted > 0.0:
		_jump_wanted = 0.0
		velocity.y = 2.0 * jump_height / rise_time
		_stretch(Vector3(0.8, 1.25, 1.0))
	elif not is_on_floor():
		var time := rise_time if velocity.y > 0.0 else fall_time
		velocity.y -= 2.0 * jump_height / (time * time) * delta
	move_and_slide()
	if is_on_floor() and not _was_on_floor:
		_stretch(Vector3(1.3, 0.7, 1.0))
	_was_on_floor = is_on_floor()


## Springs back to the normal shape, which gives the jump its bounce.
func _stretch(shape: Vector3) -> void:
	if _squash != null:
		_squash.kill()
	_sprite.scale = shape
	_squash = create_tween()
	_squash.tween_property(_sprite, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
