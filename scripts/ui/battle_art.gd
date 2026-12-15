extends RefCounted

const SHRINE_GATE = preload("res://art/battle/shrine_gate.png")
const SCENERY = preload("res://art/battle/scenery.png")
const SHIRANUI = preload("res://art/battle/portraits/shiranui.png")
const MAYAKASHI = preload("res://art/battle/portraits/mayakashi.png")
const PROTAGONISTS = preload("res://art/battle/portraits/protagonists.png")
const HUMAN_FORMS = preload("res://art/battle/portraits/human_forms.png")
const SPIRITUAL_FORMS = preload("res://art/battle/portraits/spiritual_forms.png")
const AWAKENINGS = preload("res://art/battle/portraits/awakenings.png")
const SHOGUNSAGA = preload("res://art/battle/portraits/shogunsaga.png")
const ROLES = preload("res://art/battle/portraits/roles.png")
const SPRITE_SIZE := Vector2(108, 132)
const CHARACTERS := {
	"Smith": [SHIRANUI, 0], "Spiritmaster": [SHIRANUI, 1],
	"Solitaire": [SHIRANUI, 2], "Fondatore": [SHIRANUI, 3],
	"Oboro-Guruma": [MAYAKASHI, 0], "Tsuchigumo": [MAYAKASHI, 1],
	"Tengu": [MAYAKASHI, 2], "Gashadokuro": [MAYAKASHI, 3],
	"Squire": [PROTAGONISTS, 0], "Dakki": [PROTAGONISTS, 1],
	"Yoko": [PROTAGONISTS, 2], "Yuki-Onna": [PROTAGONISTS, 3],
	"Hajun": [HUMAN_FORMS, 0], "Shafu": [HUMAN_FORMS, 1],
	"Yuki-Musume": [HUMAN_FORMS, 2, Rect2(0, 605, 580, 637)],
	"Samurai": [HUMAN_FORMS, 3, Rect2(580, 598, 670, 644)],
	"Sunsaga": [SPIRITUAL_FORMS, 0, Rect2(0, 0, 631, 600)], "Shade": [SPIRITUAL_FORMS, 1, Rect2(631, 0, 631, 600)],
	"Squiresaga": [AWAKENINGS, 0], "Skillsaga": [AWAKENINGS, 1],
	"Absolute Zero": [AWAKENINGS, 2], "Notte Infinita": [AWAKENINGS, 3],
	"Spettro": [ROLES, 0], "Eco glaciale": [ROLES, 1], "Sentinella": [ROLES, 2], "Civile": [ROLES, 3],
}
const MAYAKASHI_FORMS := ["Oboro-Guruma", "Tsuchigumo", "Tengu", "Yoko", "Gashadokuro", "Yuki-Onna"]
# Map proportions inferred from the depicted bodies. Gear, tails and spectral effects retain their outlines.
const MAP_SCALE := {
	"Samurai": 0.84, "Squire": 0.89, "Dakki": 0.90, "Yuki-Musume": 0.78, "Shafu": 0.92,
	"Spiritmaster": 0.92, "Civile": 0.85,
}
# Native facing of the illustrations, from the viewpoint of the player.
const RIGHT_FACING := ["Oboro-Guruma", "Dakki", "Hajun", "Shafu", "Shade", "Squiresaga", "Spettro", "Eco glaciale", "Sentinella", "Civile"]
# Square portrait framing, relative to each sprite cell.
const HEAD_CROPS := {
	"Smith": Rect2(0.27, 0.06, 0.52, 0.52), "Spiritmaster": Rect2(0.25, 0.01, 0.52, 0.52),
	"Solitaire": Rect2(0.28, 0, 0.49, 0.49), "Fondatore": Rect2(0.28, 0.02, 0.51, 0.51),
	"Dakki": Rect2(0.18, 0.015, 0.55, 0.55), "Squire": Rect2(0.26, 0.02, 0.52, 0.52),
	"Yoko": Rect2(0.28, 0.02, 0.53, 0.53),
	"Squiresaga": Rect2(0.25, 0.13, 0.45, 0.45), "Skillsaga": Rect2(0.29, 0.04, 0.48, 0.48),
	"Absolute Zero": Rect2(0.20, 0.02, 0.47, 0.47), "Notte Infinita": Rect2(0.20, 0.02, 0.47, 0.47),
}
static var _textures := {}


static func scenery_region(index: int) -> Rect2:
	var side := SCENERY.get_width() * 0.5
	return Rect2(Vector2(index % 2, index >> 1) * side, Vector2.ONE * side)


static func unit_texture(unit: Dictionary, facing: Vector2i) -> Texture2D:
	var entry: Array = CHARACTERS[_unit_key(unit)]
	var group: String = entry[0].resource_path.get_file().get_basename()
	var row: int = entry[1]
	var column := 0 if facing == Vector2i.DOWN else (2 if facing == Vector2i.UP else 1)
	var key := "%s:%s:%s" % [group, row, column]
	if not _textures.has(key):
		var sheet := load("res://art/battle/sprites/%s.png" % group) as Texture2D
		var frame := AtlasTexture.new()
		frame.atlas = sheet
		frame.region = Rect2(Vector2(column, row) * SPRITE_SIZE, SPRITE_SIZE)
		frame.filter_clip = true
		_textures[key] = frame
	return _textures[key]


static func unit_portrait(unit: Dictionary) -> AtlasTexture:
	var key := _unit_key(unit)
	return _texture(CHARACTERS[key], HEAD_CROPS.get(key, Rect2(0.18, 0, 0.64, 0.64)))


static func duel_portrait(unit: Dictionary) -> AtlasTexture:
	return _texture(CHARACTERS[_unit_key(unit)])


static func duel_flip(unit: Dictionary, left_side: bool) -> bool:
	return RIGHT_FACING.has(_unit_key(unit)) != left_side


static func map_scale(unit: Dictionary) -> float:
	return float(MAP_SCALE.get(_unit_key(unit), 1.0))


static func portrait(name: String) -> AtlasTexture:
	if name in ["Y.O.R.U.", "Yuki-Onna, Ritus Ultimus"]:
		name = "Notte Infinita"
	if not CHARACTERS.has(name):
		return null
	return _texture(CHARACTERS[name], HEAD_CROPS.get(name, Rect2(0.18, 0, 0.64, 0.64)))


static func scene_portrait(name: String) -> Texture2D:
	if name == "Shogunsaga":
		return SHOGUNSAGA
	return _texture(CHARACTERS[name]) if CHARACTERS.has(name) else null


static func _unit_key(unit: Dictionary) -> String:
	if unit.name == "Y.O.R.U.":
		return "Notte Infinita"
	if CHARACTERS.has(unit.name):
		return unit.name
	var rank: int = unit.rank
	if rank >= 0 and rank < MAYAKASHI_FORMS.size():
		return MAYAKASHI_FORMS[rank]
	if unit.profile == "civilian":
		return "Civile"
	if unit.weapon == "frost":
		return "Eco glaciale"
	if unit.tradition == "shiranui" or unit.weapon in ["bow", "spear"]:
		return "Sentinella"
	return "Spettro"


static func _texture(entry: Array, crop := Rect2(0, 0, 1, 1)) -> AtlasTexture:
	var atlas: Texture2D = entry[0]
	var index: int = entry[1]
	var key := "%s:%s:%s" % [atlas.resource_path, index, crop]
	if not _textures.has(key):
		var cell_size := (atlas.get_size() * 0.5).floor()
		var cell := Rect2(Vector2(index % 2, index >> 1) * cell_size, cell_size)
		if entry.size() > 2:
			cell = entry[2]
		var texture := AtlasTexture.new()
		texture.atlas = atlas
		texture.region = Rect2(cell.position + cell.size * crop.position, cell.size * crop.size)
		texture.filter_clip = true
		_textures[key] = texture
	return _textures[key]
