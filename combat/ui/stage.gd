class_name Stage
extends Node3D
## The popup-book set: an open book on a desk, paper scenery, and one standing card per fighter.

const PAPER := Color("dccfae")
const HERO_X: Array[float] = [-6.39, -4.72, -3.06]
const ENEMY_X := {1: [2.89], 4: [-0.11, 1.89, 3.78, 5.67], 5: [-0.83, 0.94, 2.72, 4.5, 6.28]}

var camera := Camera3D.new()
var cards := {} ## CombatUnit -> Sprite3D


func _ready() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("2a2030")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("cdbfe0")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, -32, 0)
	light.light_color = Color("fff0d2")
	light.light_energy = 0.95
	light.shadow_enabled = true
	add_child(light)

	camera.position = Vector3(0, 4.1, 11.5)
	camera.rotation_degrees = Vector3(-17.5, 0, 0)
	camera.fov = 39.7
	var lens := CameraAttributesPractical.new()
	lens.dof_blur_far_enabled = true
	lens.dof_blur_far_distance = 14.0
	lens.dof_blur_far_transition = 3.0
	lens.dof_blur_near_enabled = true
	lens.dof_blur_near_distance = 8.5
	lens.dof_blur_near_transition = 2.0
	lens.dof_blur_amount = 0.08
	camera.attributes = lens
	add_child(camera)
	camera.make_current()
	_build_book()


func _build_book() -> void:
	_box(Vector3(60, 0.2, 40), Vector3(0, -0.75, -6), Color("4a3228")) # Desk
	_box(Vector3(15.4, 0.3, 8.6), Vector3(0, -0.5, -0.2), Color("7b2f35")) # Cover
	for side: float in [-1.0, 1.0]:
		for i in 3: # A few page edges on each side of the spine
			_box(Vector3(7.3 - i * 0.08, 0.1, 8.0 - i * 0.08), Vector3(side * 3.68, -0.3 + i * 0.1, -0.2), PAPER.darkened(0.12 - i * 0.05))
	_box(Vector3(0.07, 0.02, 7.8), Vector3(0, -0.04, -0.2), PAPER.darkened(0.45)) # Spine shadow
	# Labyrinth walls in layers, darker towards the back.
	var layers := [
		[-3.6, Color("5b5273"), [[-6.1, 2.6, 3.9], [-2.9, 2.0, 4.6], [0.3, 2.4, 3.6], [3.4, 2.2, 4.8], [6.2, 1.9, 3.8]]],
		[-2.6, Color("85789c"), [[-6.6, 1.3, 2.8], [-4.4, 1.5, 3.4], [-1.2, 1.2, 2.6], [1.8, 1.5, 3.2], [5.0, 1.4, 2.9], [6.8, 1.0, 3.5]]],
	]
	for layer: Array in layers:
		for wall: Array in layer[2]:
			_arch(Vector3(wall[0], 0, layer[0]), wall[1], wall[2], layer[1])


## A paper archway: a white-edged slab with a dark doorway and battlements.
func _arch(at: Vector3, width: float, height: float, color: Color) -> void:
	_box(Vector3(width + 0.1, height + 0.05, 0.03), at + Vector3(0, height / 2, -0.03), Color("f6efe0"))
	_box(Vector3(width, height, 0.03), at + Vector3(0, height / 2, 0), color)
	_box(Vector3(width * 0.4, height * 0.5, 0.03), at + Vector3(0, height * 0.25, 0.02), color.darkened(0.55))
	for i: int in [-1, 0, 1]:
		_box(Vector3(width * 0.2, 0.28, 0.03), at + Vector3(i * width * 0.38, height + 0.12, 0), color)


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	add_child(node)


func place(battle: Battle) -> void:
	for card: Sprite3D in cards.values():
		card.queue_free()
	cards.clear()
	for h in battle.heroes:
		_add_card(h, Vector3(HERO_X[h.index], 0, 0.3 * (h.index % 2)), 1.0)
	var spots: Array = ENEMY_X[battle.enemies.size()]
	for e in battle.enemies:
		_add_card(e, Vector3(spots[e.index], 0, 0.3 * (e.index % 2)), Roster.ENEMIES[e.type_id].get("scale", 1.0))


func _add_card(u: CombatUnit, at: Vector3, size: float) -> void:
	var card := Sprite3D.new()
	card.texture = PaperDoll.make_texture(u)
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	card.pixel_size = 0.068 * size
	card.centered = false
	card.offset = Vector2(-PaperDoll.SIZE.x / 2.0, 0)
	card.shaded = true
	card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	card.position = at
	card.rotation_degrees.x = -88
	card.set_meta("home", at)
	add_child(card)
	cards[u] = card
	# Stand up, like a page being opened.
	var tween := create_tween()
	tween.tween_interval(0.08 * cards.size())
	tween.tween_property(card, "rotation_degrees:x", 0.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Screen position of a fighter's feet (0.0) or head (1.0).
func screen_point(u: CombatUnit, height := 0.0) -> Vector2:
	var card: Sprite3D = cards[u]
	var home: Vector3 = card.get_meta("home")
	return camera.unproject_position(home + Vector3(0, PaperDoll.SIZE.y * card.pixel_size * height, 0))


func lunge(u: CombatUnit, time: float) -> void:
	var card: Sprite3D = cards[u]
	var home: Vector3 = card.get_meta("home")
	var tween := create_tween()
	tween.tween_property(card, "position", home + Vector3(0.7 if u.is_hero else -0.7, 0.15, 0.2), time * 0.4).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "position", home, time * 0.6)


func shake(u: CombatUnit, time: float) -> void:
	var card: Sprite3D = cards[u]
	var tween := create_tween()
	card.modulate = Color(1.0, 0.45, 0.4)
	tween.tween_property(card, "rotation_degrees:z", -9.0 if u.is_hero else 9.0, time * 0.25)
	tween.tween_property(card, "rotation_degrees:z", 0.0, time * 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(card, "modulate", Color.WHITE, time * 0.5)


## Stunned fighters slump back, and defeated ones fold flat into the page.
func pose(u: CombatUnit, state: Dictionary) -> void:
	var angle := 0.0
	if state.hp <= 0:
		angle = -88.0
	elif state.stun != CombatUnit.STUN_NONE:
		angle = -28.0
	var card: Sprite3D = cards[u]
	if card.get_meta("angle", 0.0) == angle:
		return
	card.set_meta("angle", angle)
	var tween := create_tween()
	tween.tween_property(card, "rotation_degrees:x", angle, 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
