extends Control

signal finished
signal impact(cue: String, damage: int)

const Art = preload("res://scripts/ui/battle_art.gd")
const Look = preload("res://scripts/ui/palette.gd")
const CLEARING = preload("res://art/battle/arena/clearing.png")
const AFTER_IMPACT := 0.38

var _strikes: Array[Dictionary]
var _night := false
var _reduced := false
var _index := 0
var _end := 0
var _progress := 0.0
var _sounded := false
var _running := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_process(false)
	var footer := CenterContainer.new()
	add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -63
	footer.offset_bottom = -13
	var skip := Look.button("Salta scontro  [Spazio]", _finish)
	footer.add_child(skip)
	skip.grab_focus()


func play(strikes: Array[Dictionary], night: bool, reduced: bool, first: int, end: int) -> void:
	_strikes = strikes
	_index = first
	_end = end
	_night = night
	_reduced = reduced
	_running = true
	set_process(true)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if _running and (event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.is_action_pressed("ui_accept"))):
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if not _running:
		return
	_running = false
	set_process(false)
	finished.emit()


func _process(delta: float) -> void:
	_progress += delta / (0.36 if _reduced else 0.74)
	var shot := _strikes[_index]
	if not _sounded and _progress >= AFTER_IMPACT:
		_sounded = true
		impact.emit("critical" if shot.critical else ("hit" if shot.hit else "miss"), int(shot.damage))
	if _progress >= 1.0:
		_index += 1
		if _index == _end:
			_finish()
			return
		_progress = 0.0
		_sounded = false
	queue_redraw()


func _draw() -> void:
	if not _running:
		return
	var canvas := CLEARING.get_size()
	var cover := canvas * maxf(size.x / canvas.x, size.y / canvas.y)
	var tint := Color("#829cd5") if _night else Color.WHITE
	draw_texture_rect(CLEARING, Rect2((size - cover) * 0.5, cover), false, tint)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0e193993") if _night else Color("#0c172078"))
	var shot := _strikes[_index]
	var attacker: Dictionary = shot.attacker
	var defender: Dictionary = shot.defender
	var on_left: bool = attacker.side != "E"
	var landed := _progress >= AFTER_IMPACT
	var beat := "Contrattacco" if attacker.side != _strikes[0].attacker.side else "Attacco"
	_center("%s    ·    %s / %s" % [beat, _index + 1, _strikes.size()], Vector2(size.x * 0.5, 64),
		24, Look.GOLD)

	var upper := size.y * 0.22
	var framed := minf(size.x * 0.27, size.y * 0.45)
	var left := Vector2(size.x * 0.26, upper + framed * 0.5)
	var right := Vector2(size.x * 0.74, left.y)
	var advance := sin(clampf(_progress / 0.58, 0.0, 1.0) * PI) * framed * 0.16
	var recoil := sin(clampf((_progress - AFTER_IMPACT) / 0.43, 0.0, 1.0) * PI) * framed * (0.06 if shot.hit else 0.12)
	if _reduced:
		advance = 0.0
		recoil = 0.0
	var attacker_at := (left if on_left else right) + Vector2(advance if on_left else -advance, 0)
	var defender_at := (right if on_left else left) + Vector2(recoil if on_left else -recoil, 0)
	_portrait(attacker, attacker_at, framed, on_left)
	_portrait(defender, defender_at, framed, not on_left)

	if landed:
		var at := defender_at + Vector2(-framed * 0.36 if on_left else framed * 0.36, 0)
		var remaining := clampf((0.92 - _progress) / 0.40, 0.0, 1.0)
		if shot.hit and not _reduced:
			_sparks(at, framed, remaining, shot.critical)
		var result := "Schivata" if not shot.hit else ("Critico  −%s" % shot.damage if shot.critical else "−%s" % shot.damage)
		var ink := Look.GOLD if shot.hit else Look.BLUE
		_center(result, at - Vector2(0, framed * 0.52), 30, ink)

	var stats_y := upper + framed + 19
	var actor_x := left.x if on_left else right.x
	var target_x := right.x if on_left else left.x
	_meter(attacker, attacker.hp, Vector2(actor_x, stats_y), framed)
	_meter(defender, shot.remaining_hp if landed else defender.hp, Vector2(target_x, stats_y), framed)


func _portrait(unit: Dictionary, center: Vector2, width: float, left_side: bool) -> void:
	var border := _side_color(unit)
	var frame := Rect2(center - Vector2.ONE * width * 0.5, Vector2.ONE * width)
	draw_rect(frame.grow(6.0), Color("#111c26f4"))
	var art := Art.duel_portrait(unit)
	if Art.duel_flip(unit, left_side):
		draw_set_transform(Vector2(frame.end.x, frame.position.y), 0.0, Vector2(-1, 1))
		draw_texture_rect(art, Rect2(Vector2.ZERO, frame.size), false)
		draw_set_transform(Vector2.ZERO)
	else:
		draw_texture_rect(art, frame, false)
	draw_rect(frame.grow(2.0), border, false, 2.4)


func _meter(unit: Dictionary, hp: int, center: Vector2, width: float) -> void:
	var frame := Rect2(center.x - width * 0.5, center.y, width, 70)
	draw_rect(frame, Color("#101c28ee"))
	draw_rect(frame, Color("#b09055"), false)
	_center(unit.name, center + Vector2(0, 16), 19, Look.PAPER)
	var meter := Rect2(frame.position + Vector2(10, 32), Vector2(width - 20, 7))
	draw_rect(meter, Color("#354758"))
	draw_rect(Rect2(meter.position, Vector2(meter.size.x * float(hp) / int(unit.max_hp), meter.size.y)), _side_color(unit))
	_center("%s / %s PS" % [hp, unit.max_hp], center + Vector2(0, 54), 14, Look.PAPER)


func _sparks(point: Vector2, width: float, intensity: float, critical: bool) -> void:
	var tone := Look.GOLD if critical else Look.PAPER
	tone.a = intensity
	for index in range(8):
		var ray := Vector2.from_angle(0.37 + index * TAU / 8.0)
		draw_line(point + ray * width * 0.06, point + ray * width * (0.08 + 0.19 * intensity),
			tone, 3.0 if critical else 1.6, true)


func _center(value: String, center: Vector2, height: int, tone: Color) -> void:
	var font: Font = Look.SERIF
	var line := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, height)
	var point := center + Vector2(-line.x * 0.5, (font.get_ascent(height) - font.get_descent(height)) * 0.5)
	draw_string(font, point + Vector2(1, 2), value, HORIZONTAL_ALIGNMENT_LEFT, -1, height, Look.INK)
	draw_string(font, point, value, HORIZONTAL_ALIGNMENT_LEFT, -1, height, tone)


func _side_color(unit: Dictionary) -> Color:
	return Look.CORAL if unit.side == "E" else (Look.JADE if unit.side == "A" else Look.BLUE)
