extends Control

const Look = preload("res://scripts/ui/palette.gd")
const Glow = preload("res://scripts/ui/lesson_glow.gd")
const FILL := Color("#17222c")
const GAP := 13.0
const TIP := 6.0

var _panel: PanelContainer
var _caption: Label
var _anchor: Control
var _field: Control
var _obstacles: Callable
var _beside := false
var _point := Vector2.ZERO
var _tip_center := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := Look.box(FILL, Glow.YELLOW, 9, 3)
	frame.content_margin_top = 5
	frame.content_margin_bottom = 5
	_panel.add_theme_stylebox_override("panel", frame)
	add_child(_panel)
	_caption = Look.label("", 15, Glow.YELLOW)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_caption)
	clear()


func present(message: String, anchor: Control, field: Control, obstacles := Callable(), beside := false) -> void:
	_caption.text = message
	_anchor = anchor
	_field = field
	_obstacles = obstacles
	_beside = beside
	set_process(true)
	_layout_hint()


func clear() -> void:
	_anchor = null
	hide()
	set_process(false)


func _process(_delta: float) -> void:
	_layout_hint()


func _layout_hint() -> void:
	if not is_instance_valid(_anchor) or not _anchor.is_visible_in_tree() or not _anchor.get_rect().has_area():
		hide()
		return
	var local := get_global_rect().position
	var bounds := Rect2(_field.get_global_rect().position - local, _field.size).grow(-8)
	var aim := Rect2(_anchor.get_global_rect().position - local, _anchor.size)
	var panel_size := _panel.get_combined_minimum_size()
	var center := aim.get_center()
	var obstacles: Array = _obstacles.call() if _obstacles.is_valid() else []
	var directions := [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN] if _beside else (
		[Vector2.UP, Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT])
	var where := Vector2.ZERO
	var side := Vector2.UP
	var cost := INF
	for direction: Vector2 in directions:
		var ideal := center + direction * ((aim.size + panel_size) * 0.5 + Vector2.ONE * GAP) - panel_size * 0.5
		var origin := ideal.clamp(bounds.position, (bounds.end - panel_size).max(bounds.position)).round()
		var candidate := Rect2(origin, panel_size)
		var penalty := candidate.intersection(aim.grow(4)).get_area() * 10.0 + ideal.distance_to(origin)
		for obstacle: Rect2 in obstacles:
			penalty += candidate.intersection(Rect2(obstacle.position - local, obstacle.size)).get_area()
		if penalty < cost:
			cost = penalty
			side = direction
			where = origin
	var point := center + side * (aim.size * 0.5 + Vector2.ONE * 2.0)
	var inset := Rect2(where, panel_size).grow(-TIP - 4)
	var tip_center := point.clamp(inset.position, inset.end)
	if side.x != 0:
		tip_center.x = where.x if side.x > 0 else where.x + panel_size.x
	else:
		tip_center.y = where.y if side.y > 0 else where.y + panel_size.y
	if where != _panel.position or panel_size != _panel.size or point != _point or tip_center != _tip_center:
		_panel.position = where
		_panel.size = panel_size
		_point = point
		_tip_center = tip_center
		queue_redraw()
	show()


func _draw() -> void:
	var stem := _point - _tip_center
	if stem.length_squared() < 4:
		return
	var wide := stem.normalized().orthogonal() * TIP
	var triangle := PackedVector2Array([_tip_center - wide, _point, _tip_center + wide])
	draw_colored_polygon(triangle, FILL)
	draw_polyline(triangle, Glow.YELLOW, 1.0, true)
