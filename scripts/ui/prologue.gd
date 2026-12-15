extends Control

signal finished
signal cancelled

const Look = preload("res://scripts/ui/palette.gd")
const Art = preload("res://scripts/ui/battle_art.gd")
const Pad = preload("res://scripts/ui/gamepad.gd")
const RIVER = preload("res://art/prologue/river.png")
const PANELS := {
	"village": preload("res://art/prologue/village.png"),
	"shrine": preload("res://art/prologue/shrine.png"),
	"moon": preload("res://art/prologue/moon.png"),
	"river": RIVER,
	"forge": preload("res://art/prologue/forge.png"),
	"vigil": preload("res://art/prologue/vigil.png"),
}
const TONES := {"gold": Look.GOLD, "moon": Look.BLUE, "fire": Look.CORAL}

var reduced_motion := false
var reading_only := false
var portrait_layout := false
var pages: Array
var page_index := 0
var _pad_device := -1

var _plate: TextureRect
var _chapter: Label
var _title: Label
var _text: Label
var _reading: ScrollContainer
var _leaves: HBoxContainer
var _cast: GridContainer
var _previous: Button
var _next: Button
var _animation: Tween


func _ready() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/prologue.json"))
	pages = data if data is Array else []
	if pages.is_empty():
		finished.emit()
		return
	_build()
	_render()
	_next.grab_focus()


func _build() -> void:
	Look.full(self, Look.background(RIVER))
	Look.full(self, Look.overlay(Color("#09131be8")))
	var padding := Look.margin(22, 24) if portrait_layout else Look.margin(54, 44)
	Look.full(self, padding)
	var layout: BoxContainer = VBoxContainer.new() if portrait_layout else HBoxContainer.new()
	layout.add_theme_constant_override("separation", 12 if portrait_layout else 52)
	padding.add_child(layout)

	var top := HBoxContainer.new()
	_chapter = Look.label("", 14, Look.GOLD)
	top.add_child(_chapter)
	top.add_child(Look.spacer(true))
	top.add_child(Look.button("Salta prologo" if not reading_only else "Chiudi", _leave))
	if portrait_layout:
		layout.add_child(top)
	var frame := PanelContainer.new()
	frame.custom_minimum_size.x = 340
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 0.92
	if portrait_layout:
		frame.custom_minimum_size.y = 270
		frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
		frame.size_flags_stretch_ratio = 0.52
	frame.add_theme_stylebox_override("panel", Look.box(Color("#101e24"), Look.GOLD, 7, 0))
	layout.add_child(frame)
	_plate = Look.background(null)
	frame.add_child(_plate)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 18)
	layout.add_child(right)
	if not portrait_layout:
		right.add_child(top)

	_reading = ScrollContainer.new()
	_reading.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_reading.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_reading)
	var story := VBoxContainer.new()
	story.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story.size_flags_vertical = Control.SIZE_EXPAND_FILL
	story.add_theme_constant_override("separation", 14)
	_reading.add_child(story)
	story.add_child(Look.spacer())
	_leaves = HBoxContainer.new()
	story.add_child(_leaves)
	_title = Look.label("", 46, Look.PAPER, true)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.add_child(_title)
	_text = Look.paragraph("", 24 if portrait_layout else 22)
	story.add_child(_text)
	_cast = GridContainer.new()
	_cast.columns = 2
	_cast.add_theme_constant_override("h_separation", 14)
	_cast.add_theme_constant_override("v_separation", 8)
	story.add_child(_cast)
	story.add_child(Look.spacer())

	var controls := HBoxContainer.new()
	right.add_child(controls)
	_previous = Look.button("Indietro", _go_back)
	controls.add_child(_previous)
	controls.add_child(Look.spacer(true))
	_next = Look.button("Avanti", _go_forward, true)
	if portrait_layout:
		_previous.custom_minimum_size.y = 64
		_next.custom_minimum_size.y = 64
	controls.add_child(_next)


func _render() -> void:
	var page: Dictionary = pages[page_index]
	var tone: Color = TONES[page.tone]
	_chapter.text = "PROLOGO   •   %s / %s" % [page_index + 1, pages.size()]
	_title.text = page.title
	_text.text = page.text
	_show_cast(page.get("cast", []))
	_reading.set_deferred("scroll_vertical", 0)
	_previous.disabled = page_index == 0
	_update_navigation()
	for child: Node in _leaves.get_children():
		_leaves.remove_child(child)
		child.queue_free()
	for i in range(pages.size()):
		var mark := Look.overlay(tone if i == page_index else Look.LINE)
		mark.custom_minimum_size = Vector2(30 if i == page_index else 12, 3)
		_leaves.add_child(mark)
	_plate.texture = PANELS.get(page.image, RIVER)
	if _animation and _animation.is_running():
		_animation.kill()
	if reduced_motion:
		_plate.modulate.a = 1.0
		_text.modulate.a = 1.0
	else:
		_plate.modulate.a = 0.32
		_text.modulate.a = 0.32
		_animation = create_tween().set_parallel(true)
		_animation.tween_property(_plate, "modulate:a", 1.0, 0.48)
		_animation.tween_property(_text, "modulate:a", 1.0, 0.24)


func set_pad_device(device: int) -> void:
	_pad_device = device
	if is_instance_valid(_next):
		_update_navigation()


func _update_navigation() -> void:
	var last := page_index == pages.size() - 1
	var label := "Al santuario" if last else "Avanti"
	if last and reading_only:
		label = "Chiudi"
	_previous.text = "Indietro" if _pad_device >= 0 else "←  Indietro"
	_next.text = label if _pad_device >= 0 or label == "Chiudi" else label + "  →"
	Pad.button_icon(_previous, JOY_BUTTON_B, _pad_device)
	Pad.button_icon(_next, JOY_BUTTON_A, _pad_device)


func _show_cast(cast: Array) -> void:
	for child: Node in _cast.get_children():
		_cast.remove_child(child)
		child.queue_free()
	_cast.visible = not cast.is_empty()
	for person: Dictionary in cast:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", Look.box(Color("#14232ce6"), Look.LINE, 5, 0))
		_cast.add_child(card)
		var entry := HBoxContainer.new()
		entry.add_theme_constant_override("separation", 10)
		card.add_child(entry)
		var portrait := Look.background(Art.portrait(person.name))
		portrait.custom_minimum_size = Vector2(49, 49)
		entry.add_child(portrait)
		var names := VBoxContainer.new()
		names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entry.add_child(names)
		names.add_child(Look.label(person.name, 17, Look.PAPER, true))
		names.add_child(Look.label(person.role, 14, Look.MUTED))


func _go_back() -> void:
	if page_index > 0:
		page_index -= 1
		_render()
		if page_index == 0:
			_next.grab_focus()


func _go_forward() -> void:
	if page_index >= pages.size() - 1:
		_leave()
	else:
		page_index += 1
		_render()


func _leave() -> void:
	finished.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if page_index > 0:
			_go_back()
		else:
			cancelled.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
	elif event.is_action("ui_left"):
		get_viewport().set_input_as_handled()
		_go_back()
	elif event.is_action("ui_right") or (event is InputEventKey and event.keycode == KEY_SPACE):
		get_viewport().set_input_as_handled()
		_go_forward()
