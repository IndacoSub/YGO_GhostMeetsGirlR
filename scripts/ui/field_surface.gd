extends Node2D

const Art = preload("res://scripts/ui/field_art.gd")
const Tactics = preload("res://scripts/core/tactics.gd")
const SurfaceShader = preload("res://scripts/ui/field_surface.gdshader")
const BANK_DIRECTIONS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var props := {}
var flow := Vector2i.RIGHT
var _shader := ShaderMaterial.new()
var _area := Vector2.ZERO
var _size := Vector2i.ZERO
var _layout: Image
var _tactics: Image
var _tactics_texture: ImageTexture
var _last_tactics := -1


func _ready() -> void:
	show_behind_parent = true
	_shader.shader = SurfaceShader
	material = _shader


func configure(scenario: Dictionary, animate: bool, ultra: bool) -> void:
	var region := Art.region(int(scenario.number))
	flow = region.get("flow", Vector2i.RIGHT)
	_size = Vector2i(scenario.rows[0].length(), scenario.rows.size())
	props.clear()
	_layout = Image.create_empty(_size.x, _size.y, false, Image.FORMAT_RGBA8)
	for y in range(_size.y):
		for x in range(_size.x):
			var cell := Vector2i(x, y)
			var kind := Art.tile(scenario, cell)
			var bank := false
			for step: Vector2i in BANK_DIRECTIONS:
				if Art.tile(scenario, cell + step) == "W":
					bank = true
					break
			var surface := Art.surface(scenario, cell, kind, region)
			var ground := Art.material(scenario, cell, kind, region, surface, bank)
			_layout.set_pixelv(cell, Color8(ground, surface, int(Tactics.terrain(scenario, cell).cost == 0)))
			var prop := Art.prop(scenario, region, cell, kind, bank)
			if prop >= 0:
				props[cell] = prop
	_tactics = Image.create_empty(_size.x, _size.y, false, Image.FORMAT_RG8)
	_tactics_texture = ImageTexture.create_from_image(_tactics)
	_last_tactics = -1
	_shader.set_shader_parameter("map_size", Vector2(_size))
	_shader.set_shader_parameter("layout_map", ImageTexture.create_from_image(_layout))
	_shader.set_shader_parameter("materials", Art.TILE_ATLAS)
	_shader.set_shader_parameter("tactical_map", _tactics_texture)
	_shader.set_shader_parameter("warm_lights", _paint_lights())
	_shader.set_shader_parameter("weather", region.weather)
	_shader.set_shader_parameter("palette", region.light)
	_shader.set_shader_parameter("outskirts_material", float(region.floor[0]))
	_shader.set_shader_parameter("flow", Vector2(flow))
	_shader.set_shader_parameter("motion", animate)
	_shader.set_shader_parameter("ultra", ultra)


func set_saturation(value: float) -> void:
	_shader.set_shader_parameter("field_saturation", value)


func terrain_name(cell: Vector2i, kind: String, description: String) -> String:
	var data := _layout.get_pixelv(cell)
	if roundi(data.g * 255.0) == Art.Surface.BRIDGE:
		return "Ponte"
	if kind == "P":
		return Art.FLOOR_NAMES[roundi(data.r * 255.0)]
	return description


func _paint_lights() -> ImageTexture:
	const SAMPLES_PER_CELL := 8
	const RADIUS := 1.77
	var light_size := _size * SAMPLES_PER_CELL
	var light := Image.create_empty(light_size.x, light_size.y, false, Image.FORMAT_R8)
	var bounds := Rect2i(Vector2i.ZERO, light_size)
	for cell: Vector2i in props:
		if props[cell] not in [Art.Prop.STONE_LANTERN, Art.Prop.PAPER_LANTERNS]:
			continue
		var center := (Vector2(cell) + Vector2(0.5, 0.68)) * SAMPLES_PER_CELL
		var radius := RADIUS * SAMPLES_PER_CELL
		var reach := Vector2i.ONE * ceili(radius)
		var area := Rect2i(Vector2i(center) - reach, reach * 2 + Vector2i.ONE).intersection(bounds)
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var falloff := 1.0 - clampf(center.distance_to(Vector2(x, y)) / radius, 0.0, 1.0)
				var intensity := falloff * falloff
				light.set_pixel(x, y, Color(maxf(light.get_pixel(x, y).r, intensity), 0.0, 0.0))
	return ImageTexture.create_from_image(light)


func set_camera(area: Vector2, origin: Vector2, cell_size: float) -> void:
	if _area != area:
		_area = area
		queue_redraw()
	_shader.set_shader_parameter("origin", origin)
	_shader.set_shader_parameter("tile_size", cell_size)


func set_guide(cell: Vector2i, support: Vector2i, active: bool) -> void:
	_shader.set_shader_parameter("guide_cell", Vector2(cell if active else Vector2i(-1, -1)))
	_shader.set_shader_parameter("guide_support", Vector2(support))


func set_state(movement: Dictionary, attack: Dictionary, frost: Dictionary, night: bool,
		aiming_attack := false, show_impassable := false) -> void:
	_shader.set_shader_parameter("night", night)
	_shader.set_shader_parameter("aiming_attack", aiming_attack)
	_shader.set_shader_parameter("show_impassable", show_impassable)
	var signature := hash([movement.keys(), attack.keys(), frost.keys()])
	if signature == _last_tactics or _tactics == null:
		return
	_last_tactics = signature
	_tactics.fill(Color.BLACK)
	var cells := Rect2i(Vector2i.ZERO, _size)
	for cell: Vector2i in attack:
		if cells.has_point(cell):
			_tactics.set_pixelv(cell, Color8(2, 0, 0))
	for cell: Vector2i in movement:
		if cells.has_point(cell):
			_tactics.set_pixelv(cell, Color8(1, 0, 0))
	for cell: Vector2i in frost:
		if cells.has_point(cell):
			_tactics.set_pixelv(cell, Color(_tactics.get_pixelv(cell).r, 1.0 / 255.0, 0.0))
	_tactics_texture.update(_tactics)


func _draw() -> void:
	if _area.x > 0.0 and _area.y > 0.0:
		draw_rect(Rect2(Vector2.ZERO, _area), Color.WHITE)
