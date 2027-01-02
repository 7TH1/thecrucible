class_name PaperDoll
extends RefCounted
## Draws placeholder pixel art in code, so the demo needs no image files.
## Replace make_texture() with real sprites when the art is ready.

const SIZE := Vector2i(24, 30)
const BODY := [
	"........hhhhhh..........",
	".......hhhhhhhh.........",
	"......hhhhhhhhhh........",
	"......hhsssssshh........",
	"......hssssssssh........",
	"......hsessssesh........",
	"......hsessssesh........",
	".......ssssssss.........",
	".......sssmmsss.........",
	"........ssssss..........",
	".........ssss...........",
	".......cccccccc.........",
	"......cccccccccc........",
	".....cccccccccccc.......",
	".....ccdccccccdcc.......",
	".....ccdccccccdcc.......",
	".....ccdccccccdcc.......",
	".....ssdccccccdss.......",
	".....ss.dddddd.ss.......",
	"........cccccc..........",
	"........dddddd..........",
	"........ddd.ddd.........",
	"........ddd.ddd.........",
	"........ddd.ddd.........",
	"........ddd.ddd.........",
	".......kkkk.kkkk........",
]
const MANNEQUIN := [
	"........................",
	"........wwwwww..........",
	".......wwwwwwww.........",
	".......wwwwwwww.........",
	".......wwwwwwww.........",
	".......wwwwwwww.........",
	".......wwwwwwww.........",
	"........wwwwww..........",
	".........wwww...........",
	"..........ww............",
	"........kkkkkk..........",
	".......wwwwwwww.........",
	"......wwwwwwwwww........",
	".....wwcwwwwwwcww.......",
	".....ww.wwwwww.ww.......",
	".....kk.wwwwww.kk.......",
	".....ww.cwwwwc.ww.......",
	".....ww..kkkk..ww.......",
	".....ww..wwww..ww.......",
	"........wwwwww..........",
	"........www.www.........",
	"........www.www.........",
	"........kkk.kkk.........",
	"........www.www.........",
	"........www.www.........",
	".......cccc.cccc........",
]


static func make_texture(u: CombatUnit) -> ImageTexture:
	var image := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var colors := {"k": Color("2b2330"), "e": Color("2b2330"), "m": Color("9c4a43")}
	var rows: Array = MANNEQUIN
	if u.is_hero:
		var c := (u.data as CharacterData).colors
		rows = BODY
		colors.merge({"c": c[0], "d": c[0].darkened(0.35), "h": c[1], "s": c[2]})
	else:
		var tint := (u.data as EnemyData).color
		colors.merge({"w": tint, "c": tint.darkened(0.35)})
	for y in rows.size():
		for x in String(rows[y]).length():
			var key: String = rows[y][x]
			if colors.has(key):
				image.set_pixel(x, y + 3, colors[key])
	_accessory(image, u)
	_paper_edge(image)
	return ImageTexture.create_from_image(image)


static func _accessory(image: Image, u: CombatUnit) -> void:
	var dark := Color("2b2330")
	var metal := Color("b9bcc6")
	var gold := Color("e0b23c")
	match u.job.id if u.is_hero else u.data.id:
		"CB001": # Moderator: hammer
			image.fill_rect(Rect2i(19, 8, 2, 16), Color("7a5233"))
			image.fill_rect(Rect2i(16, 5, 7, 5), metal)
			image.fill_rect(Rect2i(16, 9, 7, 1), dark)
		"CB002": # Shut-In: door for a shield
			image.fill_rect(Rect2i(15, 13, 8, 14), Color("8a5a36"))
			image.fill_rect(Rect2i(16, 14, 6, 5), Color("a56f45"))
			image.fill_rect(Rect2i(16, 21, 6, 5), Color("a56f45"))
			image.set_pixel(16, 20, gold)
		"CB003": # Troll: wide grin
			image.fill_rect(Rect2i(8, 10, 7, 3), Color.WHITE)
			image.fill_rect(Rect2i(8, 11, 7, 1), dark)
		"CB004": # Lurker: hood
			image.fill_rect(Rect2i(5, 3, 13, 3), dark)
			image.fill_rect(Rect2i(5, 3, 2, 12), dark)
			image.fill_rect(Rect2i(16, 3, 2, 12), dark)
		"CB005": # Superfan: glow sticks
			image.fill_rect(Rect2i(3, 10, 2, 11), Color("6ff0c8"))
			image.fill_rect(Rect2i(18, 10, 2, 11), Color("ff7ad1"))
		"EN002": # Marionette: strings
			for x: int in [5, 11, 16]:
				image.fill_rect(Rect2i(x, 1, 1, 14 if x != 11 else 4), dark)
		"EN005": # Dummy: target on the chest
			image.fill_rect(Rect2i(8, 14, 6, 6), Color("b5483a"))
			image.fill_rect(Rect2i(9, 15, 4, 4), Color.WHITE)
			image.fill_rect(Rect2i(10, 16, 2, 2), Color("b5483a"))
		"EN003": # Hammerhand: hammer for a hand
			image.fill_rect(Rect2i(15, 16, 8, 7), dark)
			image.fill_rect(Rect2i(16, 17, 6, 5), metal)
		"EN004": # Hex Doll: button eyes
			image.fill_rect(Rect2i(8, 7, 2, 2), dark)
			image.fill_rect(Rect2i(12, 7, 2, 2), dark)
			image.fill_rect(Rect2i(9, 10, 4, 1), dark)
		"EE001": # The Seamstress: needle
			image.fill_rect(Rect2i(19, 3, 1, 22), metal)
			image.fill_rect(Rect2i(8, 2, 6, 3), dark)
		"EB001": # The Curator: crown and sash
			image.fill_rect(Rect2i(7, 2, 8, 2), gold)
			for x: int in [7, 10, 14]:
				image.set_pixel(x, 1, gold)
			for i in 8:
				image.set_pixel(7 + i, 14 + i, Color("8c2f39"))
				image.set_pixel(8 + i, 14 + i, Color("8c2f39"))


## White border, like a figure cut out of paper.
static func _paper_edge(image: Image) -> void:
	var source := image.duplicate() as Image
	for y in SIZE.y:
		for x in SIZE.x:
			if source.get_pixel(x, y).a > 0.0:
				continue
			for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				var p := Vector2i(x, y) + step
				if p.x >= 0 and p.y >= 0 and p.x < SIZE.x and p.y < SIZE.y and source.get_pixelv(p).a > 0.0:
					image.set_pixel(x, y, Color("fbf6ea"))
					break
