extends CenterContainer

const Look = preload("res://scripts/ui/palette.gd")
const PHASES := {
	"P": ["La tua fase", Look.BLUE],
	"A": ["Fase alleata", Look.JADE],
	"E": ["Fase nemica", Look.CORAL],
}

var _panel: PanelContainer
var _round: Label
var _caption: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", 1)
	_panel.add_child(words)
	_round = Look.label("", 15, Look.PAPER)
	_caption = Look.label("", 42, Look.PAPER, true)
	for line: Label in [_round, _caption]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.add_child(line)
	hide()


func present(side: String, turn: int, reduced_motion: bool) -> void:
	var phase: Array = PHASES[side]
	var accent: Color = phase[1]
	var box := Look.box(Color("#101e2bef"), accent, 24, 5)
	box.content_margin_left = 48.0
	box.content_margin_right = 48.0
	box.shadow_color = Color("#070d18bb")
	box.shadow_size = 12
	_panel.add_theme_stylebox_override("panel", box)
	_round.text = "TURNO %d" % turn
	_round.add_theme_color_override("font_color", accent)
	_caption.text = phase[0]
	show()
	if reduced_motion:
		modulate.a = 1.0
		await get_tree().create_timer(0.55).timeout
	else:
		modulate.a = 0.0
		var reveal := create_tween()
		reveal.tween_property(self, "modulate:a", 1.0, 0.15)
		reveal.tween_interval(0.72)
		reveal.tween_property(self, "modulate:a", 0.0, 0.19)
		await reveal.finished
	hide()
