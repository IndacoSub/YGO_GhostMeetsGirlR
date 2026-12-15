extends RefCounted

const Look = preload("res://scripts/ui/palette.gd")
const ACTIONS := {
	"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B,
	"battle_cycle": JOY_BUTTON_X, "battle_end_phase": JOY_BUTTON_Y,
	"battle_menu": JOY_BUTTON_START, "battle_toolbar": JOY_BUTTON_BACK,
	"battle_zoom_in": JOY_BUTTON_RIGHT_SHOULDER, "battle_zoom_out": JOY_BUTTON_LEFT_SHOULDER,
}
const LETTERS := [preload("res://art/ui/prompts/circle-letter-a.svg"),
	preload("res://art/ui/prompts/circle-letter-b.svg"), preload("res://art/ui/prompts/circle-letter-x.svg"),
	preload("res://art/ui/prompts/circle-letter-y.svg")]
const PLAYSTATION := [preload("res://art/ui/prompts/circle-x.svg"), preload("res://art/ui/prompts/circle.svg"),
	preload("res://art/ui/prompts/square.svg"), preload("res://art/ui/prompts/triangle.svg")]
const MENU = preload("res://art/ui/prompts/menu-2.svg")
const TOOLBAR = preload("res://art/ui/prompts/layout-navbar.svg")
const DIRECTION = preload("res://art/ui/prompts/arrows-move.svg")
const DEVICE = preload("res://art/ui/prompts/device-gamepad-2.svg")


static func register_actions() -> void:
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = ACTIONS[action]
		if not InputMap.action_has_event(action, button):
			InputMap.action_add_event(action, button)


static func icon(button: JoyButton, device: int) -> Texture2D:
	var name := Input.get_joy_name(device).to_lower()
	var vendor := int(Input.get_joy_info(device).get("vendor_id", 0))
	if vendor == 0x054c or "playstation" in name or "dualshock" in name or "dualsense" in name:
		return PLAYSTATION[button]
	if vendor == 0x057e or "nintendo" in name or "switch pro" in name:
		return LETTERS[[1, 0, 3, 2][button]]
	return LETTERS[button]


static func button_icon(control: Button, button: JoyButton, device: int) -> void:
	control.icon = icon(button, device) if device >= 0 else null
	control.add_theme_constant_override("icon_max_width", 20)


static func prompt(texture: Texture2D, caption: String) -> HBoxContainer:
	var hint := HBoxContainer.new()
	hint.add_theme_constant_override("separation", 4)
	var symbol := TextureRect.new()
	symbol.texture = texture
	symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	symbol.custom_minimum_size = Vector2(18, 18)
	symbol.modulate = Look.GOLD
	symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_child(symbol)
	hint.add_child(Look.label(caption, 13, Look.MUTED))
	return hint
