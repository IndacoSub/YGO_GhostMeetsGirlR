extends Control

signal revealed
signal finished

const Look = preload("res://scripts/ui/palette.gd")
const Art = preload("res://scripts/ui/battle_art.gd")
const Stage = preload("res://scripts/ui/form_stage.gdshader")
const PortraitLight = preload("res://scripts/ui/form_portrait.gdshader")
const REVEAL_AT := 0.56

var _before: TextureRect
var _after: TextureRect
var _behind: Node2D
var _front: Node2D
var _stage := ShaderMaterial.new()
var _caption: Label
var _gains: Label
var _new_name := ""
var _aura := Look.GOLD
var _accent := Color("#fb805c")
var _progress := 0.0
var _charge := 0.0
var _release := 0.0
var _opened := false
var _running := false
var _reduced := false
var _ultra := true
var _timeline: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var backdrop := Look.overlay(Color.WHITE)
	_stage.shader = Stage
	backdrop.material = _stage
	Look.full(self, backdrop)
	_behind = Node2D.new()
	add_child(_behind)
	_behind.draw.connect(_draw_seal)
	_before = _portrait()
	_after = _portrait()
	_front = Node2D.new()
	add_child(_front)
	_front.draw.connect(_draw_fragments)

	var heading := CenterContainer.new()
	add_child(heading)
	heading.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	heading.offset_top = 18
	heading.offset_bottom = 112
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 3)
	heading.add_child(titles)
	_caption = Look.label("", 38, Look.PAPER, true)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_color_override("font_shadow_color", Color("#0a1427cf"))
	_caption.add_theme_constant_override("shadow_offset_y", 3)
	titles.add_child(_caption)
	_gains = Look.label("", 17, Look.PAPER)
	_gains.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titles.add_child(_gains)
	var footer := CenterContainer.new()
	add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -66
	footer.offset_bottom = -18
	var skip := Look.button("Salta trasformazione  [Spazio]", _finish)
	footer.add_child(skip)
	skip.grab_focus()
	resized.connect(_layout)


func _portrait() -> TextureRect:
	var artwork := TextureRect.new()
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var light := ShaderMaterial.new()
	light.shader = PortraitLight
	artwork.material = light
	add_child(artwork)
	return artwork


func play(change: Dictionary, reduced: bool, ultra: bool) -> void:
	_before.texture = Art.duel_portrait(change.before)
	_after.texture = Art.duel_portrait(change.after)
	_caption.text = change.before.name
	_new_name = change.after.name
	var bonuses: Array[String] = []
	if change.type == "phase":
		bonuses.append(change.get("title", "Nucleo del gelo"))
	var labels := {"strength": "FOR", "defense": "DIF", "max_hp": "PS max"}
	for stat: String in labels:
		var gain := int(change.after[stat]) - int(change.before[stat])
		if gain > 0:
			bonuses.append("+%d %s" % [gain, labels[stat]])
	_gains.text = "   ·   ".join(bonuses)
	if change.type == "phase":
		_aura = Color("#b38bfa")
		_accent = Color("#87d9f9")
	elif _new_name in ["Absolute Zero", "Yuki-Onna", "Shade", "Squiresaga"]:
		_aura = Color("#80defc")
		_accent = Color("#b9a2ff")
	elif change.after.tradition == "mayakashi":
		_aura = Color("#dd91f3")
		_accent = Color("#ff785d")
	_gains.add_theme_color_override("font_color", _aura.lightened(0.20))
	for shader: ShaderMaterial in [_stage, _before.material, _after.material]:
		shader.set_shader_parameter("aura", _aura)
	_stage.set_shader_parameter("accent", _accent)
	_stage.set_shader_parameter("reduced", reduced)
	_reduced = reduced
	_ultra = ultra
	_running = true
	_advance(0.0)
	_timeline = create_tween()
	_timeline.tween_method(_advance, 0.0, 1.0, 0.64 if reduced else 3.55)
	_timeline.finished.connect(_finish)


func _input(event: InputEvent) -> void:
	if _running and (event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.is_action_pressed("ui_accept"))):
		get_viewport().set_input_as_handled()
		_finish()


func _advance(progress: float) -> void:
	_progress = progress
	_charge = smoothstep(0.04, 0.50, progress) * (1.0 - smoothstep(0.52, 0.79, progress))
	_release = smoothstep(0.52, 0.58, progress) * (1.0 - smoothstep(0.58, 0.93, progress))
	var old_light := smoothstep(0.23, 0.51, progress) if not _reduced else 0.0
	var new_light := 1.0 - smoothstep(0.59, 0.77, progress) if not _reduced else 0.0
	var fade := smoothstep(0.37, 0.67, progress)
	_tint(_before.material, 1.0 - (fade if _reduced else smoothstep(0.52, 0.59, progress)), old_light)
	_tint(_after.material, fade if _reduced else smoothstep(0.55, 0.66, progress), new_light * 0.64)
	_stage.set_shader_parameter("progress", progress)
	_stage.set_shader_parameter("charge", _charge if not _reduced else 0.0)
	_stage.set_shader_parameter("release", _release if not _reduced else 0.0)
	if not _opened and progress >= REVEAL_AT:
		_opened = true
		_caption.text = _new_name
		revealed.emit()
	_gains.modulate.a = smoothstep(REVEAL_AT, 0.73, progress)
	_layout()
	_behind.queue_redraw()
	_front.queue_redraw()


func _tint(shader: ShaderMaterial, visibility: float, energy: float) -> void:
	shader.set_shader_parameter("visibility", visibility)
	shader.set_shader_parameter("energy", energy)
	shader.set_shader_parameter("progress", _progress)


func _layout() -> void:
	if _after == null:
		return
	var center := size * Vector2(0.5, 0.52)
	var width := minf(size.y * 0.73, size.x * 0.64)
	var push := 0.0 if _reduced else smoothstep(0.05, 0.53, _progress) * 0.058
	_before.size = Vector2.ONE * (width * (0.96 + push))
	_before.position = center - _before.size * 0.5
	_after.size = Vector2.ONE * (width * (1.0 + (_release * 0.035 if not _reduced else 0.0)))
	_after.position = center - _after.size * 0.5
	_stage.set_shader_parameter("aspect", size.x / maxf(1.0, size.y))


func _draw_seal() -> void:
	if not _running or _reduced:
		return
	var center := size * Vector2(0.5, 0.52)
	var radius := _after.size.x * (0.52 + _release * 0.075)
	var roll := (_progress * 0.44 + _progress * _progress * 0.53) * TAU
	var dim := Color(_aura, 0.22 + 0.40 * _charge)
	var bright := Color(_accent, 0.19 + 0.48 * maxf(_charge, _release))
	_behind.draw_arc(center, radius * 0.88, 0.0, TAU, 96, dim, 1.3, true)
	_behind.draw_arc(center, radius * 1.05, 0.0, TAU, 96, Color(dim, dim.a * 0.64), 1.1, true)
	for petal in range(8):
		var angle := roll + TAU * petal / 8.0
		_behind.draw_arc(center, radius, angle, angle + 0.49, 18, bright, 1.9 + _charge, true)
		var axis := Vector2.from_angle(angle + 0.67)
		var tangent := axis.orthogonal()
		var tip := center + axis * radius * 1.045
		var scale := radius * 0.068
		_behind.draw_polyline(PackedVector2Array([tip - axis * scale, tip + tangent * scale * 0.63,
			tip + axis * scale, tip - tangent * scale * 0.63, tip - axis * scale]), dim, 1.55, true)
	_draw_energy_arcs(center, radius, roll)
	if _release > 0.01:
		var wave := smoothstep(0.53, 0.92, _progress)
		for band in range(3 if _ultra else 2):
			var crest := radius * (0.53 + wave * 1.87 + band * 0.10)
			var tone := Color(_aura.lerp(_accent, band * 0.31), _release * (0.63 - band * 0.15))
			_behind.draw_arc(center, crest, 0.0, TAU, 96, Color(tone, tone.a * 0.32), 7.0 - band, true)
			_behind.draw_arc(center, crest, 0.0, TAU, 96, tone, 2.0, true)


func _draw_energy_arcs(center: Vector2, radius: float, spin: float) -> void:
	var energy := smoothstep(0.03, 0.24, _progress) * (1.0 - smoothstep(0.53, 0.76, _progress))
	if energy < 0.01:
		return
	for arc in range(5 if _ultra else 3):
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var heading := arc * 1.77 + spin * (1.0 if arc % 2 == 0 else -1.0)
		var roll := arc * 0.76 - 0.70
		var tone := _aura.lerp(_accent, float(arc % 3) * 0.32)
		for i in range(36):
			var tail := float(i) / 35.0
			var reach := radius * (1.34 + 0.46 * (1.0 - tail) - 0.73 * _charge)
			var position := Vector2.from_angle(heading + tail * (1.45 + _charge)) * Vector2(1.0, 0.49)
			points.append(center + position.rotated(roll) * reach)
			colors.append(Color(tone.lerp(Look.PAPER, tail * tail * 0.65), energy * tail * (0.37 + 0.51 * _charge)))
		_behind.draw_polyline_colors(points, colors, 3.0 + 2.0 * _charge, true)
		_behind.draw_circle(points[-1], 2.0 + 2.5 * _charge, Color(tone.lightened(0.31), energy), true, -1.0, true)


func _draw_fragments() -> void:
	if not _running or _reduced:
		return
	var center := size * Vector2(0.5, 0.52)
	var radius := _after.size.x * 0.65
	var scatter := smoothstep(0.54, 0.92, _progress)
	var alpha := smoothstep(0.02, 0.30, _progress) * (1.0 - smoothstep(0.79, 1.0, _progress))
	for ray in range(44 if _ultra else 24):
		var seed := float(posmod(ray * 71, 83)) / 83.0
		var angle := float(ray) * 2.39996 + _progress * (2.20 + seed * 1.6)
		var axis := Vector2.from_angle(angle)
		var tangent := axis.orthogonal()
		var radius_factor := (0.59 + seed * 0.71) * (1.0 - _charge * 0.57) + scatter * (0.42 + seed * 0.91)
		var point := center + axis * radius * radius_factor * Vector2(1.0, 0.77)
		var size_at := lerpf(2.5, 10.0, seed) * (0.75 + _release * 0.68)
		var tone := Color(_aura.lerp(_accent, seed * 0.76), alpha * (0.44 + seed * 0.53))
		if _charge > 0.1 and ray % 3 == 0:
			_front.draw_line(point, point + tangent * size_at * (2.6 + _charge), Color(tone, tone.a * 0.42), 1.3, true)
		if _release > 0.10 and ray % 3 == 1:
			_front.draw_line(point - axis * size_at * (1.2 + _release * 4.0), point,
				Color(tone.lightened(0.15), tone.a * _release * 0.70), 1.4, true)
		_front.draw_colored_polygon(PackedVector2Array([point + axis * size_at, point + tangent * size_at * 0.43,
			point - axis * size_at * 0.83, point - tangent * size_at * 0.43]), tone)


func _finish() -> void:
	if not _running:
		return
	_running = false
	if _timeline != null and _timeline.is_running():
		_timeline.kill()
	finished.emit()
