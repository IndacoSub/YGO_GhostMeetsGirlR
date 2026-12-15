extends Node2D

signal impact

const Look = preload("res://scripts/ui/palette.gd")
const TONES := {
	"guard": Color("#9bd6ff"), "heal": Color("#a2e8b5"), "item": Color("#f9da87"),
	"fire": Color("#ffad62"), "frost": Color("#a3e6ff"), "banish": Color("#cba4ff"),
	"inherit": Color("#e0c3ff"), "sever": Color("#fff1c1"), "seal": Color("#93dcf7"),
	"wait": Color("#a5c7d5"), "ice_surge": Color("#b5cbff"),
}

var _cue: Dictionary = {}
var _cell_rect: Callable
var _progress := 0.0
var _reduced := false


func play(cue: Dictionary, geometry: Callable, reduced: bool) -> void:
	_cue = cue
	_cell_rect = geometry
	_reduced = reduced
	var duration := 0.25 if cue.kind == "wait" or reduced else (1.15 if cue.kind == "ice_surge" else 0.62)
	var motion := create_tween()
	motion.tween_method(_advance, 0.0, 0.37, duration * 0.37)
	motion.tween_callback(func() -> void: impact.emit())
	motion.tween_method(_advance, 0.37, 1.0, duration * 0.63)
	await motion.finished
	_cue = {}
	queue_redraw()


func _advance(progress: float) -> void:
	_progress = progress
	queue_redraw()


func _draw() -> void:
	if _cue.is_empty():
		return
	var tile: Rect2 = _cell_rect.call(_cue.target)
	var center := tile.get_center()
	var length := tile.size.x
	var rise := 1.0 - pow(1.0 - _progress, 3.0)
	var tone: Color = TONES[_cue.kind]
	tone.a = 0.92 * sin(PI * (0.18 + 0.82 * _progress))
	var radius := length * (0.24 + 0.21 * rise)
	match _cue.kind:
		"ice_surge":
			_ice_surge(tile, tone)
		"wait":
			center.y += length * 0.32
			draw_arc(center, radius * 0.65, 0.0, TAU, 22, tone, 2.0, true)
		"guard":
			var upper := center - Vector2(0, length * 0.13)
			draw_arc(upper, radius, PI, TAU, 30, tone, 3.0, true)
			draw_arc(upper, radius * 0.8, PI + 0.20, TAU - 0.20, 23, tone, 1.3, true)
			var shield := PackedVector2Array([upper + Vector2(-0.15, -0.02) * length,
				upper + Vector2(0.15, -0.02) * length, upper + Vector2(0.12, 0.12) * length,
				upper + Vector2(0, 0.23) * length, upper + Vector2(-0.12, 0.12) * length,
				upper + Vector2(-0.15, -0.02) * length])
			draw_polyline(shield, tone, 2.0, true)
		"heal", "item":
			_plus(center - Vector2(0, length * 0.18 * rise), radius * 0.38, tone)
			_sparks(center, radius, tone, 6, 0.23)
		"fire", "frost":
			var burst := radius * (1.14 if _cue.kind == "fire" else 0.96)
			draw_arc(center, burst, 0.0, TAU, 24 if _cue.kind == "fire" else 6, tone, 2.4, true)
			_sparks(center, burst, tone, 10, 0.0)
			for hit: Dictionary in _cue.hits:
				var struck: Rect2 = _cell_rect.call(hit.cell)
				draw_rect(struck.grow(-3), Color(tone, tone.a * 0.20))
		"banish", "inherit":
			var cast: Rect2 = _cell_rect.call(_cue.source)
			var route := center.lerp(cast.get_center(), 0.0 if _cue.kind == "banish" else rise)
			_diamond(route - Vector2(0, length * 0.32 * rise), radius * 0.42, tone)
			_sparks(route, radius * 0.78, tone, 7, 0.40)
		"sever", "seal":
			var caster: Rect2 = _cell_rect.call(_cue.source)
			draw_line(caster.get_center(), center, Color(tone, tone.a * 0.45), 3.0, true)
			draw_arc(center, radius, 0.0, TAU, 25, tone, 3.0, true)
			_diamond(center, radius * 0.66, tone)
			_sparks(center, radius, tone, 8, 0.1)
	if _progress >= 0.37:
		for hit: Dictionary in _cue.hits:
			_number(hit, tile.size.x)


func _ice_surge(tile: Rect2, tone: Color) -> void:
	var center := tile.get_center()
	var length := tile.size.x
	var release := smoothstep(0.37, 1.0, _progress)
	var opacity := smoothstep(0.0, 0.27, _progress) * (1.0 - smoothstep(0.63, 1.0, _progress))
	var wave := length * lerpf(0.37, 1.90, release)
	var dusk := Color(0.09, 0.055, 0.23, opacity * 0.58)
	draw_circle(center, wave, dusk, true, -1.0, true)
	draw_arc(center, wave, 0.0, TAU, 64, Color(tone, opacity * 0.86), 3.2, true)
	if not _reduced:
		draw_arc(center, wave * 0.83, 0.0, TAU, 56, Color(tone, opacity * 0.48), 1.5, true)
		var distance := length * lerpf(0.93, 0.31, smoothstep(0.0, 0.37, _progress)) + release * length * 1.58
		for index in range(8):
			var ray := Vector2.from_angle(0.2 + TAU * index / 8.0)
			var tip := center + ray * distance
			draw_line(tip - ray * length * 0.13, tip, Color(tone, opacity), 2.6, true)
	var font_size := clampi(roundi(length * 0.39), 19, 36)
	var title: String = _cue.title
	var width := Look.SERIF.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var canvas := (get_parent() as Control).size
	var anchor := Vector2(clampf(center.x - width * 0.5, 6.0, maxf(6.0, canvas.x - width - 6.0)),
		clampf(tile.position.y - length * 0.06, font_size + 4.0, canvas.y - 6.0))
	draw_string_outline(Look.SERIF, anchor, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(Look.INK, opacity))
	draw_string(Look.SERIF, anchor, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(Look.PAPER, opacity))


func _sparks(center: Vector2, radius: float, tone: Color, count: int, lift: float) -> void:
	if _reduced:
		return
	for index in range(count):
		var ray := Vector2.from_angle(0.31 + TAU * index / float(count))
		var pixel := maxf(2.0, radius * (0.10 if index % 2 == 0 else 0.07))
		var point := center + ray * radius - Vector2(0, radius * lift)
		draw_rect(Rect2(point.round(), Vector2.ONE * roundf(pixel)), tone)


func _plus(center: Vector2, reach: float, tone: Color) -> void:
	draw_line(center - Vector2(reach, 0), center + Vector2(reach, 0), tone, 3.0)
	draw_line(center - Vector2(0, reach), center + Vector2(0, reach), tone, 3.0)


func _diamond(center: Vector2, radius: float, tone: Color) -> void:
	var points := PackedVector2Array()
	for direction: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		points.append(center + direction * radius)
	draw_polyline(points, tone, 2.0, true)


func _number(hit: Dictionary, length: float) -> void:
	var tile: Rect2 = _cell_rect.call(hit.cell)
	var height := clampi(roundi(length * 0.31), 13, 30)
	var text := "%s%s" % ["+" if hit.healing else "−", hit.amount]
	var ink := Look.JADE if hit.healing else Look.GOLD
	var measure: Vector2 = Look.SERIF.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height)
	var at := tile.get_center() - Vector2(measure.x * 0.5, length * (0.27 + 0.22 * _progress))
	draw_string(Look.SERIF, at + Vector2(1, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, Look.INK)
	draw_string(Look.SERIF, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, ink)
