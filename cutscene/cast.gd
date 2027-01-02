class_name CutsceneCast
extends RefCounted
## Everyone who can appear in a cutscene: the playable characters from the database, plus the people below.
## To use finished art, save it as res://cutscene/portraits/<id>.png and it replaces the placeholder.

const PORTRAITS := "res://cutscene/portraits/%s.png"
const OTHERS := {
	"primordia": {"name": "Primordia", "color": "6d3f6b"},
}
## Placeholder Primordia, drawn like the figures in PaperDoll.
const PRIMORDIA := [
	"..........gg............",
	"........gwwwwg..........",
	".......wwwwwwww.........",
	".......wwwwwwww.........",
	".......wwwwwwww.........",
	".......wwwwwwww.........",
	"........wwwwww..........",
	".........wwww...........",
	"..........ww............",
	"........gggggg..........",
	".......cccccccc.........",
	"......wccccccccw........",
	".....ww.cccccc.ww.......",
	".....kk.cddddc.kk.......",
	".....ww..cccc..ww.......",
	".....ww..gggg..ww.......",
	"......wwccccccww........",
	".......wwccccww.........",
	".......cccddccc.........",
	".......ccdccdcc.........",
	"......cccdccdccc........",
	"......ccdccccdcc........",
	".....cccdccccdccc.......",
	".....ccdccccccdcc.......",
	"....cccdccccccdccc......",
	"....gggggggggggggg......",
]


## The id for a name or id as written in a scene file, or "" if there is nobody like that.
static func find(who: String) -> String:
	var wanted := who.strip_edges().to_lower()
	if _character(wanted) != null:
		return wanted
	for id: String in OTHERS:
		if wanted == id or wanted == String(OTHERS[id].name).to_lower():
			return id
	return ""


## The playable character with this cutscene id, or null. Their id is their name in lower case.
static func _character(id: String) -> CharacterData:
	for c: CharacterData in Database.list("CH"):
		if c.script_name() == id:
			return c
	return null


static func display_name(id: String) -> String:
	var c := _character(id)
	return c.name if c != null else OTHERS[id].name


static func color(id: String) -> Color:
	var c := _character(id)
	return c.colors[0] if c != null else Color(OTHERS[id].color)


static func portrait(id: String) -> Texture2D:
	if ResourceLoader.exists(PORTRAITS % id):
		return load(PORTRAITS % id)
	var c := _character(id)
	if c != null:
		return PaperDoll.make_texture(Roster.make_hero(c, c.starting_class, 1))
	var colors := {"w": Color("efe6da"), "k": Color("2b2330"), "g": Color("e0b23c"),
		"c": color(id), "d": color(id).darkened(0.35)}
	var image := Image.create(PaperDoll.SIZE.x, PaperDoll.SIZE.y, false, Image.FORMAT_RGBA8)
	for y in PRIMORDIA.size():
		for x in String(PRIMORDIA[y]).length():
			if colors.has(PRIMORDIA[y][x]):
				image.set_pixel(x, y + 3, colors[PRIMORDIA[y][x]])
	PaperDoll._paper_edge(image)
	return ImageTexture.create_from_image(image)
