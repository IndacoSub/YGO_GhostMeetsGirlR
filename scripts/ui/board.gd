extends Control

signal cell_pressed(cell: Vector2i)
signal cell_hovered(cell: Vector2i)
signal cancel_pressed
signal attack_target_stepped(step: int)
signal view_changed

const Tactics = preload("res://scripts/core/tactics.gd")
const Look = preload("res://scripts/ui/palette.gd")
const Battle = preload("res://scripts/core/battle.gd")
const Art = preload("res://scripts/ui/battle_art.gd")
const FieldArt = preload("res://scripts/ui/field_art.gd")
const FieldSurface = preload("res://scripts/ui/field_surface.gd")
const Glow = preload("res://scripts/ui/lesson_glow.gd")
const ActionEffect = preload("res://scripts/ui/action_effect.gd")
const SPRITE_LIGHT = preload("res://scripts/ui/sprite_light.gdshader")
const SCENERY_COLOR = preload("res://scripts/ui/scenery.gdshader")
const EMPTY := Vector2i(-1, -1)
const SIDES := {"P": Look.BLUE, "A": Look.JADE, "E": Look.CORAL}
const ICE_WARNING := Color("#d9c3f5b0")
const ACTIVE_ICE := Color("#b9edff")
const ESCORT_RISK := Color("#ffb075")
const MAX_ZOOM := 8.0
const AIM_FILL := Color("#15365bf2")
const AIM_EDGE := Color("#a9e3ff")
const ATTACK_TARGET := Color("#fff0c1")

var battle: Battle
var reachable := {}
var hostile_area := {}
var attack_area := {}
var attack_now := {}
var aiming_attack := false
var show_impassable := false
var escort_routes := {}
var targets := {}
var reduced_motion := false
var ultra_effects := true
var portrait_layout := false
var input_locked := false
var pad_device := -1
var selected := ""
var target := ""
var attack_preview := ""
var guided_cell := EMPTY
var cursor := EMPTY
var ability_radius := -1
var _terrain_bounds := Vector2i.ZERO
var _shrine_cell := EMPTY
var _field := FieldSurface.new()
var _scenery := Node2D.new()
var _scenery_material := ShaderMaterial.new()
var _ice_warning := {}
var _ritual_passage := {}
var _boss_before := {}
var _halo: GradientTexture2D
var _guide_support := EMPTY
var _guide_active := false
var _guide_highlight := false
var _guide_glow: Glow
var _attack_anchor := Control.new()
var _action_effect: ActionEffect
var _sprites := Node2D.new()
var _sprite_material := ShaderMaterial.new()
var _units := {}
var _facings := {}
var _walking_id := ""
var _walking_cell := Vector2.ZERO
var _zoom := 1.0
var _camera := Vector2.ZERO
var _dragging := false
var _fingers := {}
var _tap_origin := Vector2.ZERO
var _tap_pending := false
var _frame_points: Array[Vector2i] = []
var _detail := false
var _manual_camera := false
var _held_direction := Vector2i.ZERO
var _direction_timer := 0.0


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(390, 320)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_field)
	_scenery.show_behind_parent = true
	_scenery_material.shader = SCENERY_COLOR
	_scenery.material = _scenery_material
	add_child(_scenery)
	_scenery.draw.connect(_draw_scenery_layer)
	_halo = GradientTexture2D.new()
	_halo.width = 128
	_halo.height = 128
	_halo.gradient = Gradient.new()
	_halo.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	_halo.fill = GradientTexture2D.FILL_RADIAL
	_halo.fill_from = Vector2(0.5, 0.5)
	_halo.fill_to = Vector2(0.5, 1.0)
	_sprite_material.shader = SPRITE_LIGHT
	_sprite_material.set_shader_parameter("frame_size", Art.SPRITE_SIZE)
	add_child(_sprites)
	_guide_glow = Glow.new()
	add_child(_guide_glow)
	_guide_glow.hide()
	_guide_glow.set_pulse(false)
	_attack_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_attack_anchor)
	_attack_anchor.hide()
	_action_effect = ActionEffect.new()
	add_child(_action_effect)
	_action_effect.impact.connect(refresh_units)
	resized.connect(_resize)


func attach(model: Battle) -> void:
	battle = model
	_terrain_bounds = Vector2i(model.scenario.rows[0].length(), model.scenario.rows.size())
	cursor = model.units[model.scenario.hero].pos
	_field.configure(model.scenario, not reduced_motion, ultra_effects)
	_shrine_cell = FieldArt.region(int(model.scenario.number)).get("gate", EMPTY)
	fit()


func set_field_saturation(value: float) -> void:
	_field.set_saturation(value)
	_scenery_material.set_shader_parameter("field_saturation", value)


func set_guide(focus: Vector2i, support: Vector2i, highlight: bool, active: bool) -> void:
	guided_cell = focus
	_guide_support = support
	_guide_active = active
	_guide_highlight = focus != EMPTY and highlight
	_field.set_guide(focus, support, active)
	_place_guide()


func guide_anchor() -> Control:
	return _guide_glow


func attack_anchor() -> Control:
	return _attack_anchor


func _place_guide() -> void:
	var bounds := cell_rect(guided_cell).grow(-2.0)
	var shown := _guide_highlight and bounds.has_area() and Rect2(Vector2.ZERO, size).encloses(bounds)
	if _guide_glow.visible != shown:
		_guide_glow.visible = shown
		_guide_glow.set_pulse(shown and not reduced_motion)
	if shown:
		_guide_glow.position = bounds.position
		_guide_glow.size = bounds.size


func face_unit(id: String, delta: Vector2i) -> void:
	if delta == Vector2i.ZERO:
		return
	_facings[id] = Vector2i(signi(delta.x), 0) if absi(delta.x) > absi(delta.y) else Vector2i(0, signi(delta.y))


func travel(id: String, path: Array[Vector2i]) -> void:
	_walking_id = id
	_walking_cell = Vector2(path.front())
	if battle.units[id].side == "P":
		reveal([path.front(), path.back()])
	refresh_units()
	var gait := create_tween()
	for index in range(1, path.size()):
		gait.tween_callback(face_unit.bind(id, path[index] - path[index - 1]))
		gait.tween_method(_travel_frame, Vector2(path[index - 1]), Vector2(path[index]),
			0.060 if reduced_motion else 0.20)
	await gait.finished
	_walking_id = ""
	refresh_units()


func animate_action(cue: Dictionary, at_impact := Callable()) -> void:
	if at_impact.is_valid():
		_action_effect.impact.connect(at_impact, CONNECT_ONE_SHOT)
	await _action_effect.play(cue, cell_rect, reduced_motion)


func _travel_frame(point: Vector2) -> void:
	_walking_cell = point
	refresh_units()


func _pawn_rect(unit: Dictionary) -> Rect2:
	if unit.id != _walking_id:
		return cell_rect(unit.pos)
	return Rect2(_origin() + _walking_cell * _cell_size(), Vector2.ONE * _cell_size())


func refresh_units() -> void:
	refresh_field()
	for id: String in battle.units:
		var unit: Dictionary = battle.units[id]
		if id == battle.scenario.boss and not _boss_before.is_empty():
			unit = _boss_before
		var sprite: Sprite2D = _units.get(id)
		var tile := _pawn_rect(unit)
		var visible_on_board := id == _walking_id or Tactics.alive(unit)
		if not visible_on_board:
			if is_instance_valid(sprite):
				sprite.hide()
			continue
		if not is_instance_valid(sprite):
			sprite = Sprite2D.new()
			sprite.centered = false
			sprite.material = _sprite_material
			_sprites.add_child(sprite)
			_units[id] = sprite
		var facing: Vector2i = _facings.get(id, Vector2i.DOWN)
		var texture := Art.unit_texture(unit, facing)
		sprite.texture = texture
		sprite.flip_h = facing == Vector2i.LEFT
		var art := sprite_bounds(tile, texture.get_size(), Art.map_scale(unit))
		var bob := 0.0
		if id == _walking_id and not reduced_motion:
			bob = sin(PI * fposmod(_walking_cell.x + _walking_cell.y, 1.0)) * tile.size.y * 0.018
		sprite.position = art.position - Vector2(0, bob)
		sprite.scale = art.size / texture.get_size()
		var point := Vector2i(_walking_cell.round()) if id == _walking_id else Vector2i(unit.pos)
		var tint := _light_at(point)
		sprite.modulate = tint.darkened(0.25) if unit.acted else tint
		sprite.show()


func refresh_field() -> void:
	_boss_before = battle.boss_change.before if battle.boss_reveal_pending() else {}
	var frost := battle.ice if _boss_before.is_empty() else {}
	_field.set_state(reachable, attack_area, frost, battle.is_night(), aiming_attack, show_impassable)
	_ice_warning = battle.upcoming_ice()
	_ritual_passage = battle.ritual_passage()
	_attack_anchor.hide()
	if not input_locked and aiming_attack and targets.has(attack_preview):
		var bounds := cell_rect(battle.units[attack_preview].pos)
		if Rect2(Vector2.ZERO, size).encloses(bounds):
			_attack_anchor.position = bounds.position
			_attack_anchor.size = bounds.size
			_attack_anchor.show()
	_scenery.queue_redraw()
	queue_redraw()


func terrain_name(cell: Vector2i, fallback: String) -> String:
	return _field.terrain_name(cell, FieldArt.tile(battle.scenario, cell), fallback)


func sprite_bounds(tile: Rect2, texture_size: Vector2, height_scale := 1.0) -> Rect2:
	var frame := Rect2(tile.position + tile.size * Vector2(0.035, 0.03), tile.size * Vector2(0.93, 0.83))
	var ratio := minf(frame.size.x / texture_size.x, frame.size.y / texture_size.y)
	var artwork := texture_size * ratio * height_scale
	var upper_left := Vector2(frame.get_center().x - artwork.x * 0.5, frame.end.y - artwork.y)
	var transform := get_viewport().get_stretch_transform() * get_global_transform()
	var inverse := transform.affine_inverse()
	var start := inverse * (transform * upper_left).ceil()
	var finish := inverse * (transform * (upper_left + artwork)).floor()
	return Rect2(start, (finish - start).max(Vector2.ZERO))


func fit() -> void:
	frame([])


func frame(points: Array[Vector2i], detail := false) -> void:
	_frame_points = points.duplicate()
	_detail = detail
	_manual_camera = false
	_resize()


func reveal(points: Array[Vector2i]) -> void:
	if _dragging or points.is_empty() or size.x <= 48 or size.y <= 48:
		return
	var low := points[0]
	var high := low
	for point: Vector2i in points:
		low = low.min(point)
		high = high.max(point)
	var half_view := (size - Vector2(24, 16)) * 0.5 / _cell_size()
	var minimum := Vector2(high) + Vector2.ONE - half_view
	var maximum := Vector2(low) + half_view
	var destination := _camera.clamp(minimum.min(maximum), minimum.max(maximum))
	var priority := Vector2(points.back()) + Vector2(0.5, 0.5)
	if minimum.x > maximum.x:
		destination.x = priority.x
	if minimum.y > maximum.y:
		destination.y = priority.y
	if not destination.is_equal_approx(_camera):
		_manual_camera = true
		_camera = destination
		_update_view()


func _resize() -> void:
	if battle == null:
		return
	if _manual_camera:
		_update_view()
		return
	if _frame_points.is_empty():
		_zoom = 1.0
		_camera = Vector2(_terrain_bounds) * 0.5
	else:
		var low := _frame_points[0]
		var high := low
		for point: Vector2i in _frame_points:
			low = low.min(point)
			high = high.max(point)
		var span := Vector2(high - low + Vector2i.ONE)
		var tiles_wide := maxf(span.x + 3.0, minf(_terrain_bounds.x, 9.0 if portrait_layout else 14.0))
		var tiles_high := maxf(span.y + (1.7 if _detail else 2.5), 5.6 if _detail else 8.0)
		var available := size - Vector2(24, 16)
		var length := minf(available.x / tiles_wide, available.y / tiles_high)
		_zoom = clampf(length / _fit_size(), 1.0, 4.0)
		_camera = (Vector2(low + high) + Vector2.ONE) * 0.5
	_update_view()


func _fit_size() -> float:
	var available := size - Vector2(24, 16)
	return maxf(1.0, minf(available.x / maxi(1, _terrain_bounds.x), available.y / maxi(1, _terrain_bounds.y)))


func _cell_size() -> float:
	return _zoom * _fit_size()


func _origin() -> Vector2:
	return size * 0.5 - _camera * _cell_size()


func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(_origin() + Vector2(cell) * _cell_size(), Vector2.ONE * _cell_size())


func _cell_at(point: Vector2) -> Vector2i:
	return Vector2i(((point - _origin()) / _cell_size()).floor())


func _update_view() -> void:
	var half_visible := (size - Vector2(24, 16)) * 0.5 / _cell_size()
	var middle := Vector2(_terrain_bounds) * 0.5
	var limit := (middle - half_visible).max(Vector2.ZERO)
	_camera = _camera.clamp(middle - limit, middle + limit)
	_field.set_camera(size, _origin(), _cell_size())
	_place_guide()
	refresh_units()
	view_changed.emit()


func _gui_input(event: InputEvent) -> void:
	if battle == null:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch_input(event)
		accept_event()
		return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()
		return
	if _camera_input(event):
		accept_event()
		return
	if input_locked:
		accept_event()
		return
	if event is InputEventMouseMotion:
		if pad_device >= 0:
			return
		var cell := _cell_at(event.position)
		if not Tactics.inside(battle.scenario, cell):
			cell = EMPTY
		if cell != cursor:
			cursor = cell
			cell_hovered.emit(cell)
			queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			cancel_pressed.emit()
			accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if _press_at(event.position):
				accept_event()
	elif event is InputEventKey and event.pressed:
		_handle_key(event)
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if event.is_action_pressed("ui_accept") and Tactics.inside(battle.scenario, cursor):
			cell_pressed.emit(cursor)
			accept_event()
		elif event.is_action("ui_left") or event.is_action("ui_right") or event.is_action("ui_up") or event.is_action("ui_down"):
			accept_event()


func _press_at(point: Vector2) -> bool:
	var cell := _cell_at(point)
	if not Tactics.inside(battle.scenario, cell):
		return false
	grab_focus()
	cursor = cell
	cell_pressed.emit(cell)
	queue_redraw()
	return true


func _touch_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_fingers[touch.index] = touch.position
			_tap_pending = _fingers.size() == 1 and not input_locked
			_tap_origin = touch.position
		elif _fingers.erase(touch.index):
			var tap := _tap_pending and not touch.canceled and not input_locked
			_tap_pending = false
			if tap:
				_press_at(touch.position)
		return
	var drag := event as InputEventScreenDrag
	if not _fingers.has(drag.index):
		return
	var previous: Vector2 = _fingers[drag.index]
	_fingers[drag.index] = drag.position
	if _fingers.size() == 2:
		var other: Vector2 = _fingers.values()[1] if _fingers.keys()[0] == drag.index else _fingers.values()[0]
		var old_distance := previous.distance_to(other)
		if old_distance > 5.0:
			_camera -= (drag.position - previous) * 0.5 / _cell_size()
			_zoom_at(drag.position.distance_to(other) / old_distance, (other + drag.position) * 0.5)
	elif _fingers.size() == 1:
		if _tap_pending and drag.position.distance_to(_tap_origin) < 14.0:
			return
		_tap_pending = false
		_manual_camera = true
		_camera -= (drag.position - previous) / _cell_size()
		_update_view()


func _camera_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion and _dragging:
		_dragging = (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0
		if _dragging:
			_manual_camera = true
			_camera -= event.relative / _cell_size()
			_update_view()
		return _dragging
	if not event is InputEventMouseButton:
		return false
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = event.pressed
		return true
	if not event.pressed or event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return false
	_zoom_at(1.17 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.17, event.position)
	return true


func zoom_with_pad(factor: float) -> void:
	var tile := cell_rect(cursor).get_center()
	var point := tile if cursor != EMPTY and Rect2(Vector2.ZERO, size).has_point(tile) else size * 0.5
	_zoom_at(factor, point)


func _zoom_at(factor: float, point: Vector2) -> void:
	_manual_camera = true
	var offset := point - size * 0.5
	var anchor := _camera + offset / _cell_size()
	_zoom = clampf(_zoom * factor, 1.0, MAX_ZOOM)
	_camera = anchor - offset / _cell_size()
	_update_view()


func _handle_key(event: InputEventKey) -> void:
	var step := Vector2i.ZERO
	match event.keycode:
		KEY_LEFT: step = Vector2i.LEFT
		KEY_UP: step = Vector2i.UP
		KEY_RIGHT: step = Vector2i.RIGHT
		KEY_DOWN: step = Vector2i.DOWN
		KEY_ENTER, KEY_KP_ENTER:
			var point := cursor
			if not event.echo and Tactics.inside(battle.scenario, point):
				cell_pressed.emit(point)
			accept_event()
			return
	if step != Vector2i.ZERO:
		_move_cursor(step)
		accept_event()


func focus_cell(cell: Vector2i) -> void:
	cursor = cell
	var points: Array[Vector2i] = [cell]
	reveal(points)
	cell_hovered.emit(cursor)
	queue_redraw()


func _move_cursor(step: Vector2i) -> void:
	var next := (cursor + step).clamp(Vector2i.ZERO, _terrain_bounds - Vector2i.ONE)
	if cursor == EMPTY:
		next = battle.units[battle.scenario.hero].pos
	focus_cell(next)


func _step_pad(step: Vector2i) -> void:
	if aiming_attack and not targets.is_empty():
		attack_target_stepped.emit(-1 if step.x < 0 or step.y < 0 else 1)
	else:
		_move_cursor(step)


func _process(delta: float) -> void:
	if pad_device < 0 or battle == null or input_locked or not has_focus():
		_held_direction = Vector2i.ZERO
		return
	var camera_axis := Vector2(Input.get_joy_axis(pad_device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad_device, JOY_AXIS_RIGHT_Y))
	if camera_axis.length_squared() > 0.13:
		_manual_camera = true
		_camera += camera_axis * delta * 9.0
		_update_view()
	var direction := _pad_direction()
	if direction != _held_direction:
		_held_direction = direction
		_direction_timer = 0.28
		if direction != Vector2i.ZERO:
			_step_pad(direction)
	elif direction != Vector2i.ZERO:
		_direction_timer -= delta
		if _direction_timer <= 0.0:
			_direction_timer = 0.12
			_step_pad(direction)


func _pad_direction() -> Vector2i:
	var x := int(Input.is_joy_button_pressed(pad_device, JOY_BUTTON_DPAD_RIGHT)) - int(Input.is_joy_button_pressed(pad_device, JOY_BUTTON_DPAD_LEFT))
	var y := int(Input.is_joy_button_pressed(pad_device, JOY_BUTTON_DPAD_DOWN)) - int(Input.is_joy_button_pressed(pad_device, JOY_BUTTON_DPAD_UP))
	if x != 0 or y != 0:
		return Vector2i(0, y) if y != 0 else Vector2i(x, 0)
	var axis := Vector2(Input.get_joy_axis(pad_device, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad_device, JOY_AXIS_LEFT_Y))
	if axis.length_squared() < 0.32:
		return Vector2i.ZERO
	return Vector2i(int(signf(axis.x)), 0) if absf(axis.x) > absf(axis.y) else Vector2i(0, int(signf(axis.y)))


func _draw() -> void:
	if battle == null:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#12191d"))
		return
	var scenario: Dictionary = battle.scenario
	var visible := Rect2(Vector2.ZERO, size)
	var first := _cell_at(visible.position).max(Vector2i.ZERO)
	var last := _cell_at(visible.end).min(_terrain_bounds - Vector2i.ONE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			_draw_tile(scenario, cell, cell_rect(cell))
	var stage := Rect2(_origin(), Vector2(_terrain_bounds) * _cell_size())
	draw_rect(stage, Color("#ead2a275"), false, 1.4)
	if not input_locked and aiming_attack and targets.has(attack_preview):
		draw_rect(cell_rect(battle.units[attack_preview].pos).grow(-1.0), AIM_FILL)
	if not selected.is_empty() and reachable.has(cursor):
		_draw_path(Tactics.movement_path(scenario, battle.walkable(selected), cursor))
	if not input_locked:
		for route: Dictionary in escort_routes.values():
			_draw_escort_route(route)
	var reinforcements := battle.upcoming()
	for definition: Dictionary in scenario.units:
		if reinforcements.has(definition.id):
			var tile := cell_rect(Tactics.grid_pos(definition.pos))
			draw_rect(tile.grow(-3), Look.CORAL, false, 1.5)
			_center("↓%s" % int(reinforcements[definition.id]), tile.get_center(), 14, Look.PAPER)
	if cursor != EMPTY and not input_locked and (cursor != guided_cell or not _guide_glow.visible):
		_draw_corners(cell_rect(cursor).grow(-2), Look.PAPER, 2.0)
	var units: Array = battle.units.values()
	units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.y < b.pos.y)
	for unit: Dictionary in units:
		var shown := _boss_before if unit.id == battle.scenario.boss and not _boss_before.is_empty() else unit
		_draw_unit(shown, _pawn_rect(shown))


func _light_at(cell: Vector2i) -> Color:
	var dark := battle.is_night()
	var depth := float(cell.y) / maxi(1, _terrain_bounds.y - 1)
	var shaded := Color("#889bc6") if dark else Color("#b2bac2")
	var sunlit := Color("#b9c9ee") if dark else Color("#fff9eb")
	var light := shaded.lerp(sunlit, 0.48 + depth * 0.47)
	if _shrine_cell != EMPTY:
		var falloff := 1.0 - clampf(Vector2(cell - _shrine_cell).length() / 4.0, 0.0, 1.0)
		light = light.lerp(Color("#ffdb9e"), falloff * (0.63 if dark else 0.32))
	if _guide_active and cell != guided_cell and cell != _guide_support:
		light = light.darkened(0.20)
	return light


func _draw_tile(scenario: Dictionary, cell: Vector2i, tile: Rect2) -> void:
	var passable: bool = Tactics.terrain(scenario, cell).cost > 0
	var center := tile.get_center()
	var length := tile.size.x
	if hostile_area.has(cell) and not _guide_active and passable:
		draw_rect(tile, Color("#8857bc69"))
		draw_rect(tile.grow(-1), Color("#cf9cf291"), false)
	if not _guide_active and passable and Tactics.in_zone(scenario, cell):
		draw_rect(tile.grow(-2), Color("#ffca4c26"))
		_draw_corners(tile.grow(-3), Color("#dcb772"), 1.7)
	if _ritual_passage.has(cell):
		var border := tile.grow(-length * 0.095)
		draw_rect(border, Color("#86d5c629"))
		_draw_corners(border, Color("#8dd9c796"), 1.4)
	if scenario.has("seals") and battle.boss_phase > 0 and _boss_before.is_empty():
		var seal := Tactics.grid_pos(scenario.seals.yoko if battle.flags.get("severed", false) else scenario.seals.squire)
		if passable and Tactics.manhattan(cell, seal) <= scenario.seals.range:
			draw_rect(tile.grow(-2), Color("#ffc66a49"))
		if cell == seal:
			draw_circle(center, length * 0.4, Look.GOLD, false, 2.5, true)
	if passable and not aiming_attack and attack_now.has(cell):
		draw_rect(tile.grow(-2.8), Color("#ff8e72ed"), false, 1.45)
	if passable and ability_radius >= 0 and not target.is_empty() and Tactics.manhattan(battle.units[target].pos, cell) <= ability_radius:
		draw_rect(tile.grow(-2), Color("#f88d786f"))
	draw_rect(tile, Color("#151a253e"), false, 1.0)
	if show_impassable and not passable:
		draw_rect(tile.grow(-1.5), Color("#b9b8ad56"), false, 1.0)
	if _boss_before.is_empty() and battle.ice.has(cell):
		_draw_frost_mark(tile)
	elif _ice_warning.has(cell):
		_draw_ice_warning(tile)
	if cell == _shrine_cell and length >= 55.0:
		var marker := tile.position + tile.size * Vector2(0.5, 0.28) - Vector2(0, 6)
		_center("Santuario", marker + Vector2(1, 1), 13, Look.INK)
		_center("Santuario", marker, 13, Look.GOLD)
	if cell == guided_cell and _guide_glow.visible:
		draw_rect(tile.grow(-2), Color("#ffde5330"))
	elif cell == _guide_support:
		_draw_corners(tile.grow(-2), Look.BLUE, 2.0)


func _draw_ice_warning(tile: Rect2) -> void:
	var inset := tile.size.x * 0.13
	var tick := clampf(tile.size.x * 0.14, 1.8, 8.0)
	var upper_right := Vector2(tile.end.x - inset, tile.position.y + inset)
	var lower_left := Vector2(tile.position.x + inset, tile.end.y - inset)
	draw_polyline(PackedVector2Array([upper_right - Vector2(tick, 0), upper_right,
		upper_right + Vector2(0, tick)]), ICE_WARNING, 1.4, true)
	draw_polyline(PackedVector2Array([lower_left + Vector2(tick, 0), lower_left,
		lower_left - Vector2(0, tick)]), ICE_WARNING, 1.4, true)


func _draw_path(path: Array[Vector2i]) -> void:
	for i in range(1, path.size()):
		var start := cell_rect(path[i - 1]).get_center()
		var finish := cell_rect(path[i]).get_center()
		draw_line(start, finish, Color("#132747d6"), 5.0, true)
		draw_line(start, finish, Look.PAPER, 2.2, true)


func _draw_escort_route(route: Dictionary) -> void:
	var path: Array[Vector2i] = route.path
	var tone := ESCORT_RISK if route.exposed else Look.JADE
	var focused := cursor == path[0] or cursor == path[-1]
	var width := 2.8 if focused else 1.55
	var length := _cell_size()
	var dash := clampf(length * 0.11, 3.0, 9.0)
	for index in range(1, path.size()):
		var start := cell_rect(path[index - 1]).get_center()
		var finish := cell_rect(path[index]).get_center()
		draw_dashed_line(start, finish, Look.INK, width + 2.4, dash, true, true)
		draw_dashed_line(start, finish, tone, width, dash, true, true)
	var mark := cell_rect(path[-1]).get_center()
	var arm := clampf(length * 0.13, 3.0, 11.0)
	var diamond := PackedVector2Array([mark + Vector2.UP * arm, mark + Vector2.RIGHT * arm,
		mark + Vector2.DOWN * arm, mark + Vector2.LEFT * arm, mark + Vector2.UP * arm])
	draw_colored_polygon(diamond.slice(0, 4), Look.INK)
	draw_polyline(diamond, tone, width, true)
	if route.evacuates:
		draw_circle(mark, arm * 0.40, tone, true, -1.0, true)


func _draw_frost_mark(tile: Rect2) -> void:
	var radius := clampf(tile.size.x * 0.085, 2.0, 6.0)
	var center := Vector2(tile.end.x - radius - 4.0, tile.position.y + radius + 4.0)
	draw_circle(center, radius + 2.0, Color("#122d48e5"), true, -1.0, true)
	for index in range(3):
		var arm := Vector2.from_angle(PI / 6.0 + PI / 3.0 * index) * radius
		draw_line(center - arm, center + arm, ACTIVE_ICE, 1.25, true)


func _draw_engraving(tile: Rect2, sacred: bool) -> void:
	var center := tile.get_center()
	var radius := tile.size.x * 0.36
	var bronze := Color("#edd6a29c") if sacred else Color("#d0b9987d")
	_scenery.draw_arc(center + Vector2(1, 1), radius, 0.0, TAU, 30, Color("#151921a0"), 2.8, true)
	_scenery.draw_arc(center, radius, 0.0, TAU, 30, bronze, 1.45, true)
	if tile.size.x >= 35.0:
		for corner in range(4):
			var direction := Vector2.from_angle(PI * (float(corner) * 0.5 + 0.25))
			_scenery.draw_line(center + direction * radius * 0.55, center + direction * radius, bronze, 1.25, true)


func _draw_scenery_layer() -> void:
	if battle == null:
		return
	var first := _cell_at(Vector2.ZERO).max(Vector2i.ZERO)
	var last := _cell_at(size).min(_terrain_bounds - Vector2i.ONE)
	var occupied := Tactics.occupied(battle.units)
	if not _walking_id.is_empty():
		occupied.erase(battle.units[_walking_id].pos)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var tile := cell_rect(cell)
			var prop: int = _field.props.get(cell, -1)
			if prop >= 0:
				_draw_scenery(prop, cell, tile, _prop_opacity(cell, occupied))
			var kind: String = battle.scenario.rows[y][x]
			if kind in ["C", "H"]:
				_draw_engraving(tile, cell == _shrine_cell or kind == "C")


func _prop_opacity(cell: Vector2i, occupied: Dictionary) -> float:
	var overlap := 1.0 if occupied.has(cell) else 0.0
	if not _walking_id.is_empty():
		overlap = maxf(overlap, 1.0 - clampf(_walking_cell.distance_to(Vector2(cell)), 0.0, 1.0))
	var opacity := lerpf(1.0, 0.43, overlap)
	if _guide_active and cell == guided_cell:
		opacity = minf(opacity, 0.48)
	if reachable.has(cell) or attack_area.has(cell):
		opacity = minf(opacity, 0.64)
	return opacity


func _draw_scenery(index: int, cell: Vector2i, tile: Rect2, opacity: float) -> void:
	var light := _light_at(cell)
	if index == FieldArt.Prop.GATE:
		_draw_shrine(tile, Color(light, opacity))
		return
	var base := tile.position + tile.size * Vector2(0.5, 0.85)
	var variation := FieldArt.variation(cell, int(battle.scenario.number))
	var extent := tile.size * (0.78 + variation * 0.13)
	if index == FieldArt.Prop.STONE_LANTERN:
		extent *= 0.82
	elif index == FieldArt.Prop.REEDS:
		extent *= 0.68
	var prop := Rect2(base - extent * Vector2(0.5, 1.0), extent)
	_draw_shadow(_scenery, base, tile.size * Vector2(0.76, 0.20), opacity)
	if index in [FieldArt.Prop.STONE_LANTERN, FieldArt.Prop.PAPER_LANTERNS]:
		var glow_size := tile.size * 0.87
		_scenery.draw_texture_rect(_halo, Rect2(base - glow_size * Vector2(0.5, 0.65), glow_size), false,
			Color(Color("#ffd487"), opacity * 0.41))
		light = light.lerp(Color("#ffefd2"), 0.44)
	light.a = opacity
	if index < FieldArt.Prop.GREEN_TREE:
		_scenery.draw_texture_rect_region(Art.SCENERY, prop, Art.scenery_region(index), light)
	else:
		var atlas_index := index - FieldArt.Prop.GREEN_TREE
		var region := Rect2(Vector2(atlas_index % 3, floori(float(atlas_index) / 3.0)) * 256.0, Vector2.ONE * 256.0)
		_scenery.draw_texture_rect_region(FieldArt.PROPS, prop, region, light)


func _draw_shadow(layer: CanvasItem, base: Vector2, extent: Vector2, opacity := 1.0) -> void:
	var rect := Rect2(base + extent * Vector2(-0.4, -0.32), extent)
	layer.draw_texture_rect(_halo, rect, false, Color(Color("#080a15"), opacity * 0.68))


func _draw_shrine(tile: Rect2, light: Color) -> void:
	var length := tile.size.x
	var gate_size := Vector2(0.94, 0.63) * length
	var gate := Rect2(tile.get_center() + Vector2(-gate_size.x * 0.5, -length * 0.22), gate_size)
	_draw_shadow(_scenery, tile.get_center() + Vector2(0, length * 0.34), tile.size * Vector2(0.86, 0.23), light.a)
	_scenery.draw_texture_rect(Art.SHRINE_GATE, gate, false, light)


func _draw_unit(unit: Dictionary, tile: Rect2) -> void:
	var center := tile.get_center()
	var length := tile.size.x
	if unit.id != _walking_id and not Tactics.alive(unit):
		if not unit.evacuated and not unit.banished and (battle.pending_revives.has(unit.id) or targets.has(unit.id)):
			var timer: int = battle.pending_revives.get(unit.id, -1)
			draw_circle(center, length * 0.25, Color("#ccb8f6"), false, 2.0, true)
			_center(str(maxi(0, timer - battle.turn)) if timer >= 0 else "·", center, clampi(int(length * 0.44), 10, 21), Look.PAPER)
		return

	var tone: Color = SIDES[unit.side]
	if _guide_active and unit.pos != guided_cell and unit.pos != _guide_support:
		tone = tone.darkened(0.20)
	var base := center + Vector2(0, length * 0.30)
	var width := length * 0.36
	if unit.id == battle.scenario.boss and battle.boss_phase > 0 and _boss_before.is_empty():
		var aura := Color("#b3a5ffc4")
		draw_arc(center - Vector2(0, length * 0.05), length * 0.37, -2.72, 0.3, 32, aura, 2.7, true)
		draw_arc(center - Vector2(0, length * 0.05), length * 0.37, 0.51, 3.32, 32, aura, 2.7, true)
	_draw_shadow(self, base + Vector2(length * 0.06, 0), tile.size * Vector2(0.88, 0.32))
	_draw_shadow(self, base, tile.size * Vector2(0.86, 0.27))
	var shape := PackedVector2Array()
	if unit.side == "E":
		shape = PackedVector2Array([base + Vector2(-width, 0), base + Vector2(0, -width * 0.4),
			base + Vector2(width, 0), base + Vector2(0, width * 0.4)])
	elif unit.side == "A":
		for corner in [Vector2(-1, -0.32), Vector2(1, -0.32), Vector2(1, 0.32), Vector2(-1, 0.32)]:
			shape.append(base + corner * width)
	else:
		for i in range(24):
			var offset := Vector2.from_angle(TAU * i / 24.0) * Vector2(1, 0.37)
			shape.append(base + offset * width)
	draw_colored_polygon(shape, Color("#10141ce8"))
	shape.append(shape[0])
	draw_polyline(shape, tone, 2.2, true)

	if unit.transformed:
		draw_circle(base + Vector2(width * 0.88, 0), maxf(2.0, length * 0.042), Look.GOLD)
	var bar_height := maxf(1.0, length * 0.045)
	var meter := Rect2(Vector2(base.x - width, tile.end.y - bar_height - 2.0), Vector2(width * 2.0, bar_height))
	draw_rect(meter.grow(1.0), Color("#15191e"))
	var health := meter.size.x * float(unit.hp) / float(unit.max_hp)
	draw_rect(Rect2(meter.position, Vector2(health, meter.size.y)), tone)
	if not input_locked and aiming_attack and targets.has(unit.id):
		_draw_attack_target(tile, unit.id == attack_preview, unit.id == target)
	elif (not input_locked and (unit.pos != guided_cell or not _guide_glow.visible)
			and (unit.id == selected or unit.id == target or targets.has(unit.id))):
		_draw_corners(tile.grow(-2), Look.GOLD if unit.id == selected or unit.id == target else tone, 2.4)


func _draw_attack_target(tile: Rect2, focused: bool, confirmed: bool) -> void:
	var tone := (Look.GOLD if confirmed else AIM_EDGE) if focused else ATTACK_TARGET
	var frame := tile.grow(-2.0)
	if focused:
		draw_rect(frame, Look.INK, false, 5.2)
		draw_rect(frame, tone, false, 2.8)
	else:
		_draw_corners(frame, Look.INK, 5.2)
		_draw_corners(frame, tone, 1.8)
	var radius := clampf(tile.size.x * 0.12, 4.0, 12.0)
	var dot := tile.end - Vector2(radius + 4.0, tile.size.y - radius - 4.0)
	draw_circle(dot, radius + 1.0, Look.INK, true, -1.0, true)
	draw_circle(dot, radius * 0.62, tone, false, 1.3, true)
	draw_line(dot - Vector2(radius * 0.82, 0), dot + Vector2(radius * 0.82, 0), tone, 1.15, true)
	draw_line(dot - Vector2(0, radius * 0.82), dot + Vector2(0, radius * 0.82), tone, 1.15, true)


func _draw_corners(rect: Rect2, tone: Color, width: float) -> void:
	var arm := minf(13.0, rect.size.x * 0.24)
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
		var point := rect.position + corner * rect.size
		var dx := 1.0 - corner.x * 2.0
		var dy := 1.0 - corner.y * 2.0
		draw_polyline(PackedVector2Array([point + Vector2(dx * arm, 0), point, point + Vector2(0, dy * arm)]), tone, width, true)


func _center(value: String, point: Vector2, text_size: int, color: Color) -> void:
	var font: Font = Look.SERIF
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	draw_string(font, point + Vector2(-width * 0.5, (font.get_ascent(text_size) - font.get_descent(text_size)) * 0.5),
		value, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, color)
