extends Control

const YELLOW := Color("#ffe46b")
const INK := Color("#202012")

var _phase := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_pulse(animated: bool) -> void:
	_phase = 0.0
	set_process(animated)
	queue_redraw()


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta * 4.0, TAU)
	queue_redraw()


func _draw() -> void:
	if size.x < 8 or size.y < 8:
		return
	var edge := Rect2(Vector2(2, 2), size - Vector2(4, 4))
	var intensity := 0.72 + 0.28 * cos(_phase)
	for i in range(3, 0, -1):
		var halo := YELLOW
		halo.a = intensity * (0.16 - 0.03 * i)
		draw_rect(edge.grow(i * 1.65), halo, false, 3.2)
	draw_rect(edge.grow(0.65), INK, false, 4.0)
	draw_rect(edge, YELLOW, false, 2.6)
	var sparkle := Color("#fffbd7", intensity)
	var sweep := edge.position.x + edge.size.x * (0.5 + 0.30 * sin(_phase))
	draw_line(Vector2(sweep - 7, edge.position.y), Vector2(sweep + 7, edge.position.y), sparkle, 2.7)
