class_name CutsceneCast
extends RefCounted
## Everyone who can appear in a cutscene: the playable characters from Roster, plus the people below.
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
	for group: Dictionary in [Roster.CHARACTERS, OTHERS]:
		for id: String in group:
			if wanted == id or wanted == String(group[id].name).to_lower():
				return id
	return ""


static func display_name(id: String) -> String:
	return Roster.CHARACTERS[id].name if Roster.CHARACTERS.has(id) else OTHERS[id].name


static func color(id: String) -> Color:
	return Color(Roster.CHARACTERS[id].colors[0] if Roster.CHARACTERS.has(id) else OTHERS[id].color)


static func portrait(id: String) -> Texture2D:
	if ResourceLoader.exists(PORTRAITS % id):
		return load(PORTRAITS % id)
	if Roster.CHARACTERS.has(id):
		return PaperDoll.make_texture(Roster.make_hero(id, Roster.CHARACTERS[id].class, 1))
	var colors := {"w": Color("efe6da"), "k": Color("2b2330"), "g": Color("e0b23c"),
		"c": color(id), "d": color(id).darkened(0.35)}
	var image := Image.create(PaperDoll.SIZE.x, PaperDoll.SIZE.y, false, Image.FORMAT_RGBA8)
	for y in PRIMORDIA.size():
		for x in String(PRIMORDIA[y]).length():
			if colors.has(PRIMORDIA[y][x]):
				image.set_pixel(x, y + 3, colors[PRIMORDIA[y][x]])
	PaperDoll._paper_edge(image)
	return ImageTexture.create_from_image(image)
