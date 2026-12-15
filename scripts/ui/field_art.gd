extends RefCounted

const PROPS = preload("res://art/battle/terrain/landmarks.png")
const TILE_ATLAS = preload("res://art/battle/terrain/materials.png")

enum Ground {
	GRASS, AUTUMN, TRAIL, LEAVES, MUD, SAND, PAVING, BASALT, CEDAR,
	BLOOMS, SNOW, ICE, ASH, FROST, RIVER, DARK_RIVER, SCREE, BAMBOO
}
enum Prop { MAPLE, STONE_LANTERN, STONE, PINE, GREEN_TREE, BAMBOO, REEDS, PAPER_LANTERNS, MEMORIAL, CRYSTALS, GATE }
enum Weather { LEAVES, DUST, MIST, RAIN, FIREFLIES, SPIRITS, EMBERS, SNOW, DAWN, AURORA }
enum Surface { LAND, WATER, BRIDGE }

const FLOOR_NAMES := ["Prato", "Erba autunnale", "Terra battuta", "Tappeto di foglie", "Terreno umido",
	"Sabbia", "Lastricato", "Basalto", "Assi di cedro", "Sottobosco in fiore", "Neve", "Ghiaccio compatto",
	"Cenere", "Brina", "Fiume", "Fiume", "Ghiaia", "Foglie di bambù"]

# Floor, patches and clearings for P cells. The other materials follow the
# scenario's terrain codes. Weather, shade and props do not affect movement.
const REGIONS := [
	{ "floor": [Ground.AUTUMN, Ground.GRASS, Ground.LEAVES], "forest": Ground.LEAVES,
		"road": Ground.TRAIL, "altar": Ground.PAVING, "rock": Ground.SCREE, "tree": Prop.MAPLE,
		"weather": Weather.LEAVES, "light": Color("#fff0cc"), "gate": Vector2i(7, 13) },
	{ "floor": [Ground.SAND, Ground.SCREE, Ground.BASALT], "forest": Ground.MUD,
		"road": Ground.PAVING, "altar": Ground.BASALT, "rock": Ground.SCREE, "tree": Prop.STONE,
		"weather": Weather.DUST, "light": Color("#ffe0b6") },
	{ "floor": [Ground.GRASS, Ground.MUD, Ground.BAMBOO], "forest": Ground.BAMBOO,
		"road": Ground.PAVING, "altar": Ground.PAVING, "rock": Ground.SCREE, "tree": Prop.BAMBOO,
		"weather": Weather.MIST, "light": Color("#d2f3d9") },
	{ "floor": [Ground.GRASS, Ground.MUD, Ground.SAND], "forest": Ground.BAMBOO,
		"road": Ground.TRAIL, "altar": Ground.PAVING, "rock": Ground.SCREE, "tree": Prop.GREEN_TREE,
		"weather": Weather.RAIN, "light": Color("#f4f3d2"), "flow": Vector2i.DOWN, "gate": Vector2i(4, 6) },
	{ "floor": [Ground.MUD, Ground.GRASS, Ground.SAND], "forest": Ground.BAMBOO,
		"road": Ground.PAVING, "altar": Ground.PAVING, "rock": Ground.SCREE, "tree": Prop.GREEN_TREE,
		"weather": Weather.FIREFLIES, "light": Color("#ffe7c0"), "flow": Vector2i.RIGHT },
	{ "floor": [Ground.BLOOMS, Ground.BAMBOO, Ground.PAVING], "forest": Ground.BAMBOO,
		"road": Ground.PAVING, "altar": Ground.BASALT, "rock": Ground.SCREE, "tree": Prop.BAMBOO,
		"weather": Weather.SPIRITS, "light": Color("#ebdaff") },
	{ "floor": [Ground.ASH, Ground.BASALT, Ground.AUTUMN], "forest": Ground.LEAVES,
		"road": Ground.PAVING, "altar": Ground.BASALT, "rock": Ground.SCREE, "tree": Prop.STONE,
		"weather": Weather.EMBERS, "light": Color("#ffe3bd") },
	{ "floor": [Ground.SNOW, Ground.ICE, Ground.FROST], "forest": Ground.FROST,
		"road": Ground.ICE, "altar": Ground.PAVING, "rock": Ground.ICE, "tree": Prop.PINE,
		"weather": Weather.SNOW, "light": Color("#d0ecff") },
	{ "floor": [Ground.FROST, Ground.BLOOMS, Ground.SNOW], "forest": Ground.FROST,
		"road": Ground.PAVING, "altar": Ground.BASALT, "rock": Ground.ICE, "tree": Prop.PINE,
		"weather": Weather.DAWN, "light": Color("#ead4fa") },
	{ "floor": [Ground.ICE, Ground.BASALT, Ground.SNOW], "forest": Ground.FROST,
		"road": Ground.PAVING, "altar": Ground.ICE, "rock": Ground.ICE, "tree": Prop.PINE,
		"weather": Weather.AURORA, "light": Color("#d1efff"), "flow": Vector2i.RIGHT },
]


static func region(number: int) -> Dictionary:
	return REGIONS[clampi(number - 1, 0, REGIONS.size() - 1)]


static func tile(scenario: Dictionary, cell: Vector2i) -> String:
	if cell.y < 0 or cell.y >= scenario.rows.size() or cell.x < 0 or cell.x >= scenario.rows[0].length():
		return ""
	return scenario.rows[cell.y][cell.x]


static func surface(scenario: Dictionary, cell: Vector2i, kind: String, region_data: Dictionary) -> int:
	if kind == "W":
		return Surface.WATER
	if kind != "R" or not region_data.has("flow"):
		return Surface.LAND
	if region_data.flow == Vector2i.RIGHT:
		return Surface.BRIDGE if "W" in scenario.rows[cell.y] else Surface.LAND
	for row: String in scenario.rows:
		if row[cell.x] == "W":
			return Surface.BRIDGE
	return Surface.LAND


static func material(scenario: Dictionary, cell: Vector2i, kind: String, region_data: Dictionary,
		surface_type: int, bank: bool) -> int:
	match surface_type:
		Surface.WATER: return Ground.RIVER if int(scenario.number) == 4 else Ground.DARK_RIVER
		Surface.BRIDGE: return Ground.CEDAR if int(scenario.number) < 10 else Ground.PAVING
	match kind:
		"R": return region_data.road
		"F": return region_data.forest
		"C", "H": return region_data.altar
		"X": return region_data.rock
	if bank and int(scenario.number) in [4, 5]:
		return Ground.SAND if int(scenario.number) == 4 else Ground.MUD
	var patch := Vector2(cell) / Vector2(3.9, 3.2)
	var grain := _patch(patch, int(scenario.number)) + variation(cell, 23) * 0.09
	if scenario.has("goal") and int(scenario.number) in [1, 2, 6, 9]:
		var center := Vector2(float(scenario.goal[0]), float(scenario.goal[1]))
		if center.distance_to(Vector2(cell)) < 1.65 + grain * 0.64:
			return region_data.altar if int(scenario.number) != 1 else Ground.TRAIL
	return int(region_data.floor[1 if grain < 0.36 else (2 if grain > 0.69 else 0)])


static func prop(scenario: Dictionary, region_data: Dictionary, cell: Vector2i, kind: String, bank: bool) -> int:
	var noise := variation(cell, int(scenario.number))
	var gate: Vector2i = region_data.get("gate", Vector2i(-200, -200))
	if cell == gate:
		return Prop.GATE
	if cell in [gate + Vector2i(-2, 1), gate + Vector2i(1, 1)] and kind not in ["W", "X"]:
		return Prop.STONE_LANTERN
	if bank and kind == "P":
		if int(scenario.number) == 5:
			return Prop.PAPER_LANTERNS if posmod(cell.x + cell.y, 3) == 0 else Prop.REEDS
		if noise < 0.55:
			return Prop.REEDS if int(scenario.number) == 4 else Prop.CRYSTALS
	if kind == "X":
		return Prop.CRYSTALS if int(scenario.number) >= 8 else Prop.STONE
	if kind == "F" and (noise > 0.16 or region_data.tree == Prop.STONE):
		return region_data.tree
	if kind == "H" and int(scenario.number) in [3, 6, 9]:
		return Prop.MEMORIAL
	if kind == "P" and noise > 0.965:
		match int(scenario.number):
			2, 7: return Prop.STONE
			3, 4, 5: return Prop.REEDS
			6, 9: return Prop.MEMORIAL
			8, 10: return Prop.CRYSTALS
	return -1


static func variation(cell: Vector2i, seed: int) -> float:
	return float(posmod(hash(Vector3i(cell.x, cell.y, seed)), 4093)) / 4092.0


static func _patch(position: Vector2, seed: int) -> float:
	var cell := Vector2i(position.floor())
	var fraction := position - Vector2(cell)
	var blend := fraction * fraction * (Vector2.ONE * 3.0 - 2.0 * fraction)
	return lerpf(
		lerpf(variation(cell, seed), variation(cell + Vector2i.RIGHT, seed), blend.x),
		lerpf(variation(cell + Vector2i.DOWN, seed), variation(cell + Vector2i.ONE, seed), blend.x), blend.y)
