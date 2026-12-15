extends RefCounted

const INK := Color("#0c1820")
const PANEL := Color("#11242c")
const SURFACE := Color("#1a313a")
const LINE := Color("#365059")
const GOLD := Color("#f0c883")
const PAPER := Color("#f3ebd8")
const MUTED := Color("#afc3c6")
const JADE := Color("#85d9bd")
const CORAL := Color("#f48a7b")
const BLUE := Color("#8abff0")
const SANS = preload("res://fonts/NotoSans-Regular.ttf")
const SERIF = preload("res://fonts/NotoSerif-Bold.ttf")
const SYMBOLS = preload("res://fonts/DejaVuSansMono.ttf")


static func box(fill: Color, stroke: Color = Color.TRANSPARENT, padding: int = 0, radius: int = 5) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = stroke
	result.set_border_width_all(1 if stroke.a > 0 else 0)
	result.set_corner_radius_all(radius)
	result.content_margin_left = padding
	result.content_margin_right = padding
	result.content_margin_top = padding
	result.content_margin_bottom = padding
	return result


static func theme(portrait: bool = false) -> Theme:
	SANS.set_fallbacks([SYMBOLS])
	SERIF.set_fallbacks([SYMBOLS])
	var result := Theme.new()
	result.default_font = SANS
	result.default_font_size = 20 if portrait else 17
	result.set_color("font_color", "Label", PAPER)
	result.set_color("font_color", "Button", PAPER)
	result.set_color("font_hover_color", "Button", PAPER)
	result.set_color("font_pressed_color", "Button", INK)
	result.set_color("font_disabled_color", "Button", Color("#7d9296"))
	result.set_stylebox("normal", "Button", box(SURFACE, LINE, 10))
	result.set_stylebox("hover", "Button", box(Color("#28454f"), GOLD, 10))
	result.set_stylebox("pressed", "Button", box(GOLD, GOLD, 10))
	result.set_stylebox("disabled", "Button", box(Color("#16252b"), LINE, 10))
	var focus := box(Color.TRANSPARENT, GOLD)
	focus.set_border_width_all(2)
	result.set_stylebox("focus", "Button", focus)
	if portrait:
		for mode: String in ["normal", "hover", "pressed", "disabled"]:
			var touch_box := result.get_stylebox(mode, "Button")
			touch_box.content_margin_top = 18.0
			touch_box.content_margin_bottom = 18.0
	result.set_constant("separation", "VBoxContainer", 8)
	result.set_constant("separation", "HBoxContainer", 10)
	return result


static func label(content: String, text_size: int = 17, color: Color = PAPER, serif := false) -> Label:
	var result := Label.new()
	result.text = content
	result.add_theme_color_override("font_color", color)
	result.add_theme_font_size_override("font_size", text_size)
	if serif:
		result.add_theme_font_override("font", SERIF)
	return result


static func button(caption: String, callback: Callable, primary := false) -> Button:
	var result := Button.new()
	result.text = caption
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	result.custom_minimum_size.y = 42
	result.pressed.connect(callback)
	if primary:
		result.add_theme_stylebox_override("normal", box(GOLD, GOLD, 10))
		result.add_theme_stylebox_override("hover", box(Color("#ffdc99"), PAPER, 10))
		result.add_theme_color_override("font_color", INK)
		result.add_theme_color_override("font_hover_color", INK)
		result.add_theme_color_override("font_focus_color", INK)
	return result


static func spacer(horizontal := false) -> Control:
	var result := Control.new()
	if horizontal:
		result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		result.size_flags_vertical = Control.SIZE_EXPAND_FILL
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func saturation_control(percent: float, changed: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(label("Saturazione del campo"))
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 150.0
	slider.step = 5.0
	slider.value = percent
	slider.custom_minimum_size = Vector2(165, 28)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.tooltip_text = "Terreni, acqua, meteo e scenografia"
	row.add_child(slider)
	var value := label("%d%%" % percent, 16, GOLD)
	value.custom_minimum_size.x = 52.0
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.value_changed.connect(func(amount: float) -> void:
		value.text = "%d%%" % amount
		changed.call(amount))
	return row


static func margin(padding: int, vertical: int = -1) -> MarginContainer:
	var result := MarginContainer.new()
	result.add_theme_constant_override("margin_left", padding)
	result.add_theme_constant_override("margin_right", padding)
	result.add_theme_constant_override("margin_top", padding if vertical < 0 else vertical)
	result.add_theme_constant_override("margin_bottom", padding if vertical < 0 else vertical)
	return result


static func background(texture: Texture2D) -> TextureRect:
	var result := TextureRect.new()
	result.texture = texture
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	result.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func overlay(color: Color) -> ColorRect:
	var result := ColorRect.new()
	result.color = color
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func full(parent: Control, child: Control) -> void:
	parent.add_child(child)
	child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func paragraph(content: String, text_size: int = 17, color: Color = PAPER) -> Label:
	var result := label(content, text_size, color)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.add_theme_constant_override("line_spacing", 5)
	return result
