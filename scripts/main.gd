extends Control

const Look = preload("res://scripts/ui/palette.gd")
const Pad = preload("res://scripts/ui/gamepad.gd")
const Prologue = preload("res://scripts/ui/prologue.gd")
const BattleScreen = preload("res://scripts/ui/battle_screen.gd")
const Campaign = preload("res://scripts/core/campaign.gd")
const RIVER = preload("res://art/prologue/river.png")
const SETTINGS_PATH := "user://options.cfg"
const MUSIC_VOLUME := -13.0
const SCORE_FADE := 0.42

var _screen: Control
var _campaign := Campaign.new()
var _music := AudioStreamPlayer.new()
var _music_tail := AudioStreamPlayer.new()
var _music_fade: Tween
var _effects := AudioStreamPlayer.new()
var _tracks := {}
var _current_track := ""
var _quiet := false
var _reduced_motion := false
var _ultra_effects := true
var _field_saturation := 100.0
var _settings := ConfigFile.new()
var _fullscreen_option: CheckButton
var _display_choice := -1
var _pad_device := -1
var _portrait_layout := OS.has_feature("mobile") or "--portrait" in OS.get_cmdline_user_args()
var _menu_back: Callable
var _pending_chapter := 1
var _practice := false


func _ready() -> void:
	theme = Look.theme(_portrait_layout)
	Pad.register_actions()
	_settings.load(SETTINGS_PATH)
	_quiet = bool(_settings.get_value("accessibility", "mute", false))
	_reduced_motion = bool(_settings.get_value("accessibility", "reduced_motion", false))
	_ultra_effects = bool(_settings.get_value("display", "ultra_effects", not _portrait_layout))
	var saved_display: Variant = _settings.get_value("display", "screen", -1)
	if saved_display is int:
		_display_choice = saved_display
	var connected := Input.get_connected_joypads()
	if not connected.is_empty():
		_pad_device = connected[0]
	Input.joy_connection_changed.connect(_joy_connection_changed)
	var saturation: Variant = _settings.get_value("display", "field_saturation", 100.0)
	if (saturation is float or saturation is int) and is_finite(float(saturation)):
		_field_saturation = clampf(float(saturation), 0.0, 150.0)
	add_child(_music)
	add_child(_music_tail)
	add_child(_effects)
	_configure_window()
	_music.volume_db = MUSIC_VOLUME
	_effects.volume_db = -15.0
	_opening_notice()


func _configure_window() -> void:
	var window := get_window()
	if _portrait_layout:
		window.content_scale_size = Vector2i(700, 1240)
		if OS.has_feature("mobile"):
			window.size_changed.connect(_refresh_mobile_insets)
			window.focus_entered.connect(_refresh_mobile_insets)
			_refresh_mobile_insets.call_deferred()
		elif DisplayServer.get_name() != "headless":
			_place_on_display()
		return
	window.min_size = Vector2i(850, 480)
	if DisplayServer.get_name() == "headless":
		return
	_place_on_display()
	if _settings.get_value("display", "fullscreen", false):
		window.mode = Window.MODE_FULLSCREEN


func _refresh_mobile_insets() -> void:
	var safe := DisplayServer.get_display_safe_area()
	safe.position -= get_window().position
	_apply_mobile_insets(safe)


func _apply_mobile_insets(safe_pixels: Rect2i) -> void:
	var canvas := get_viewport_rect()
	var from_screen := get_window().get_stretch_transform().affine_inverse()
	var safe := canvas.intersection(from_screen * Rect2(safe_pixels))
	if not safe.has_area():
		safe = canvas
	offset_left = ceilf(safe.position.x - canvas.position.x)
	offset_top = ceilf(safe.position.y - canvas.position.y)
	offset_right = -ceilf(canvas.end.x - safe.end.x)
	offset_bottom = -ceilf(canvas.end.y - safe.end.y)


func _place_on_display() -> void:
	var count := DisplayServer.get_screen_count()
	if count == 0:
		return
	var window := get_window()
	var monitor := window.current_screen
	if _display_choice >= 0 and _display_choice < count:
		monitor = _display_choice
	var changed := monitor != window.current_screen
	if changed:
		window.current_screen = monitor
	if window.mode == Window.MODE_FULLSCREEN:
		return
	var screen := DisplayServer.screen_get_usable_rect(monitor)
	if screen.size.x <= 0 or screen.size.y <= 0:
		return
	var scale := minf(float(screen.size.x) / window.size.x, float(screen.size.y) / window.size.y)
	if scale < 1.0:
		window.size = Vector2i(Vector2(window.size) * scale * 0.94)
	if changed or scale < 1.0:
		window.position = screen.position + (screen.size - window.size) / 2


func _input(event: InputEvent) -> void:
	if (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_set_pad_device(event.device)
	elif (event is InputEventMouseButton or event is InputEventKey) and event.is_pressed():
		_set_pad_device(-1)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		_set_fullscreen(get_window().mode != Window.MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_action_pressed("ui_cancel") and _menu_back.is_valid():
		get_viewport().set_input_as_handled()
		_menu_back.call()


func _joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		_set_pad_device(device)
	elif _pad_device == device:
		var remaining := Input.get_connected_joypads()
		_set_pad_device(-1 if remaining.is_empty() else remaining[0])


func _set_pad_device(device: int) -> void:
	if device == _pad_device:
		return
	_pad_device = device
	if _screen is BattleScreen or _screen is Prologue:
		_screen.set_pad_device(device)


func _present(new_screen: Control) -> void:
	if _screen != null:
		remove_child(_screen)
		_screen.queue_free()
	_screen = new_screen
	_menu_back = Callable()
	if new_screen is BattleScreen or new_screen is Prologue:
		new_screen.set_pad_device(_pad_device)
	Look.full(self, new_screen)


func _opening_notice(from_menu := false) -> void:
	var scene := Control.new()
	Look.full(scene, Look.background(RIVER))
	Look.full(scene, Look.overlay(Color("#09131de8")))
	var center := CenterContainer.new()
	Look.full(scene, center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 620 if _portrait_layout else 690
	panel.add_theme_stylebox_override("panel", Look.box(Look.PANEL, Look.GOLD, 32, 4))
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	panel.add_child(content)
	content.add_child(Look.label("Ghost Meets Girl", 37, Look.PAPER, true))
	content.add_child(Look.label("Fangame gratuito e non ufficiale", 20, Look.GOLD))
	content.add_child(Look.paragraph("Gli eventi narrati sono di fantasia. Ogni somiglianza con persone, nomi, luoghi o avvenimenti reali è casuale.", 20))
	content.add_child(HSeparator.new())
	content.add_child(Look.paragraph(FileAccess.get_file_as_string("res://data/AVVISO-FANGAME.txt").strip_edges(), 18, Look.MUTED))
	var proceed := Look.button("Torna al menu" if from_menu else "Entra  →", _title, true)
	proceed.size_flags_horizontal = Control.SIZE_SHRINK_END
	content.add_child(proceed)
	_present(scene)
	proceed.grab_focus()


func _title(message: String = "") -> void:
	var scene := Control.new()
	Look.full(scene, Look.background(RIVER))
	var wash := Gradient.new()
	wash.offsets = PackedFloat32Array([0.0, 0.39, 0.71, 1.0])
	wash.colors = PackedColorArray([Color("#08151bee"), Color("#08151be0"), Color("#0c162b52"), Color("#111c2a20")])
	var mask := GradientTexture2D.new()
	mask.gradient = wash
	mask.fill_from = Vector2(0, 0)
	mask.fill_to = Vector2(1, 0)
	Look.full(scene, Look.background(mask))
	var margin := Look.margin(65, 50)
	Look.full(scene, margin)
	var columns := HBoxContainer.new()
	margin.add_child(columns)
	var menu := VBoxContainer.new()
	menu.custom_minimum_size.x = 450
	menu.add_theme_constant_override("separation", 13)
	columns.add_child(menu)
	columns.add_child(Look.spacer(true))
	menu.add_child(Look.spacer())
	var title := Look.label("Ghost Meets\nGirl", 66, Look.PAPER, true)
	title.add_theme_constant_override("line_spacing", -6)
	menu.add_child(title)
	menu.add_child(Look.label("IL PATTO DELL’ALBA", 20, Look.GOLD))
	var separator := Look.overlay(Look.GOLD)
	separator.custom_minimum_size = Vector2(56, 2)
	separator.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	menu.add_child(separator)
	menu.add_child(Look.label("Fangame gratuito · RPG tattico a turni", 16, Look.MUTED))
	var spacing := Control.new()
	spacing.custom_minimum_size.y = 5
	menu.add_child(spacing)
	var new_game := Look.button("Nuova campagna  →", _new_game, true)
	if _portrait_layout:
		new_game.custom_minimum_size.y = 64
	menu.add_child(new_game)
	var resume := Look.button("Continua", _resume)
	resume.disabled = not (FileAccess.file_exists(Campaign.SAVE_PATH) or FileAccess.file_exists(Campaign.SAVE_PATH + ".bak"))
	menu.add_child(resume)
	menu.add_child(Look.button("Selezione capitolo", _chapter_selection))
	menu.add_child(Look.button("Rileggi il prologo", _open_prologue.bind(true)))
	var extras := HBoxContainer.new()
	extras.add_child(Look.button("Opzioni", _options))
	extras.add_child(Look.button("Crediti e avvertenze", _opening_notice.bind(true)))
	extras.add_child(Look.button("Esci", func() -> void: get_tree().quit()))
	menu.add_child(extras)
	if not message.is_empty():
		menu.add_child(Look.paragraph(message, 16, Look.GOLD))
	menu.add_child(Look.spacer())
	_present(scene)
	new_game.grab_focus()
	_play_music("title")


func _new_game() -> void:
	_pending_chapter = 1
	_practice = false
	_open_prologue(false)


func _open_prologue(read_only: bool) -> void:
	var reader := Prologue.new()
	reader.portrait_layout = _portrait_layout
	reader.reading_only = read_only
	reader.reduced_motion = _reduced_motion
	reader.finished.connect(_title.bind("") if read_only else _difficulty_selection)
	reader.cancelled.connect(_title.bind(""))
	_present(reader)
	_play_music("prologue")


func _overlay_menu(heading: String, back: Callable) -> VBoxContainer:
	var scene := Control.new()
	Look.full(scene, Look.background(RIVER))
	Look.full(scene, Look.overlay(Color("#09141bd9")))
	var frame := Look.margin(56, 44)
	Look.full(scene, frame)
	var root := VBoxContainer.new()
	frame.add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	header.add_child(Look.label(heading, 36, Look.PAPER, true))
	header.add_child(Look.spacer(true))
	header.add_child(Look.button("Torna al menu", back))
	root.add_child(HSeparator.new())
	_present(scene)
	_menu_back = back
	return root


func _chapter_selection() -> void:
	var menu := _overlay_menu("Selezione capitolo", _title.bind(""))
	menu.add_child(Look.paragraph("Gioca un capitolo con la squadra prevista per quella missione.", 17, Look.MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	menu.add_child(scroll)
	var list := GridContainer.new()
	list.columns = 1 if _portrait_layout else 2
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("h_separation", 16)
	list.add_theme_constant_override("v_separation", 12)
	scroll.add_child(list)
	for index in range(1, Campaign.CHAPTER_COUNT + 1):
		var data := Campaign.load_chapter(index)
		var caption := "%02d   %s\n%s" % [index, data.title, data.location]
		var chapter := Look.button(caption, _practice_chapter.bind(index))
		chapter.alignment = HORIZONTAL_ALIGNMENT_LEFT
		chapter.custom_minimum_size.y = 72
		chapter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(chapter)
		if index == 1:
			chapter.grab_focus()


func _practice_chapter(number: int) -> void:
	_pending_chapter = number
	_practice = true
	_difficulty_selection()


func _difficulty_selection() -> void:
	var menu := _overlay_menu("Scegli la difficoltà", _title.bind(""))
	var data := Campaign.load_chapter(_pending_chapter)
	menu.add_child(Look.label("%02d   %s" % [_pending_chapter, data.title], 19, Look.GOLD))
	menu.add_child(Look.spacer())
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.add_child(center)
	var choices := VBoxContainer.new()
	choices.custom_minimum_size.x = 460
	center.add_child(choices)
	var easy := Look.button("Facile · nemici meno resistenti", _launch.bind("easy"))
	var normal := Look.button("Normale · bilanciamento di riferimento", _launch.bind("normal"), true)
	var hard := Look.button("Difficile · nemici più resistenti", _launch.bind("hard"))
	for button: Button in [easy, normal, hard]:
		button.custom_minimum_size.y = 56
		choices.add_child(button)
	choices.add_child(Look.paragraph("Nelle lezioni iniziali attacchi e contrattacchi sono deterministici.", 15, Look.MUTED))
	menu.add_child(Look.spacer())
	normal.grab_focus()


func _options() -> void:
	var menu := _overlay_menu("Opzioni", _title.bind(""))
	var silence := CheckButton.new()
	silence.text = "Disattiva musica ed effetti"
	silence.button_pressed = _quiet
	silence.toggled.connect(_set_mute)
	menu.add_child(silence)
	silence.grab_focus()
	var motion := CheckButton.new()
	motion.text = "Riduci animazioni e attese"
	motion.button_pressed = _reduced_motion
	motion.toggled.connect(_set_reduced_motion)
	menu.add_child(motion)
	var quality_row := HBoxContainer.new()
	menu.add_child(quality_row)
	var quality_label := Look.label("Effetti grafici")
	quality_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quality_row.add_child(quality_label)
	var quality := OptionButton.new()
	quality.add_item("Standard")
	quality.add_item("Ultra")
	quality.select(1 if _ultra_effects else 0)
	quality.item_selected.connect(_set_effects_quality)
	quality_row.add_child(quality)
	menu.add_child(Look.saturation_control(_field_saturation, _set_field_saturation))
	if _portrait_layout:
		return
	_fullscreen_option = CheckButton.new()
	_fullscreen_option.text = "Schermo intero  [F11]"
	_fullscreen_option.button_pressed = get_window().mode == Window.MODE_FULLSCREEN
	_fullscreen_option.toggled.connect(_set_fullscreen)
	menu.add_child(_fullscreen_option)
	if DisplayServer.get_screen_count() > 1:
		var display_row := HBoxContainer.new()
		menu.add_child(display_row)
		var display_label := Look.label("Schermo")
		display_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		display_row.add_child(display_label)
		var display_menu := OptionButton.new()
		display_menu.add_item("Monitor corrente")
		for display in DisplayServer.get_screen_count():
			var pixels := DisplayServer.screen_get_size(display)
			display_menu.add_item("Schermo %d · %d × %d" % [display + 1, pixels.x, pixels.y])
		var saved_index := _display_choice + 1 if _display_choice < DisplayServer.get_screen_count() else 0
		display_menu.select(maxi(0, saved_index))
		display_menu.item_selected.connect(func(index: int) -> void:
			_display_choice = index - 1
			_settings.set_value("display", "screen", _display_choice)
			_settings.save(SETTINGS_PATH)
			_place_on_display())
		display_row.add_child(display_menu)
	menu.add_child(Pad.prompt(Pad.DEVICE, "Controller · Croce o levetta sinistra per navigare. In battaglia, levetta destra per la camera e dorsali per lo zoom."))


func _set_fullscreen(enabled: bool) -> void:
	get_window().mode = Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED
	if is_instance_valid(_fullscreen_option):
		_fullscreen_option.set_pressed_no_signal(enabled)
	_settings.set_value("display", "fullscreen", enabled)
	_settings.save(SETTINGS_PATH)


func _set_mute(enabled: bool) -> void:
	_quiet = enabled
	if enabled:
		_clear_music_fade()
		_music.stop()
		_effects.stop()
	else:
		var track := _current_track
		_current_track = ""
		_play_music(track)
	_settings.set_value("accessibility", "mute", enabled)
	_settings.save(SETTINGS_PATH)


func _set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled
	_settings.set_value("accessibility", "reduced_motion", enabled)
	_settings.save(SETTINGS_PATH)


func _set_effects_quality(index: int) -> void:
	_ultra_effects = index == 1
	_settings.set_value("display", "ultra_effects", _ultra_effects)
	_settings.save(SETTINGS_PATH)


func _set_field_saturation(percent: float) -> void:
	_field_saturation = percent
	_settings.set_value("display", "field_saturation", percent)
	_settings.save(SETTINGS_PATH)


func _launch(mode: String) -> void:
	if _campaign.start(_pending_chapter, mode, _practice):
		_show_battle()
	else:
		_title("Il capitolo non è disponibile.")


func _resume() -> void:
	var error := _campaign.load_save()
	if error.is_empty():
		_show_battle()
	else:
		_title(error)


func _show_battle() -> void:
	var screen := BattleScreen.new()
	screen.portrait_layout = _portrait_layout
	screen.battle = _campaign.battle
	screen.standalone = _campaign.standalone
	screen.reduced_motion = _reduced_motion
	screen.ultra_effects = _ultra_effects
	screen.field_saturation = _field_saturation
	screen.earlier_dialogue = _campaign.earlier_dialogue
	screen.return_requested.connect(_title.bind(""))
	screen.retry_requested.connect(_retry)
	screen.next_requested.connect(_advance)
	screen.skip_requested.connect(_skip_chapter)
	screen.saved.connect(_save)
	screen.music_requested.connect(_play_music)
	screen.sound_requested.connect(_play_effect)
	screen.field_saturation_changed.connect(_set_field_saturation)
	_present(screen)


func _retry() -> void:
	if _campaign.retry():
		_show_battle()


func _advance() -> void:
	if _campaign.advance():
		_show_battle()


func _skip_chapter() -> void:
	if _campaign.skip_chapter():
		_show_battle()


func _save(leave_after: bool) -> void:
	if _campaign.save() == OK:
		if leave_after:
			_title("Partita salvata.")
		else:
			_screen.show_status("Partita salvata.")
	else:
		if leave_after:
			_screen._close_log()
		_screen.show_status("Impossibile scrivere il salvataggio.")


func _play_music(track: String) -> void:
	if track == _current_track or track.is_empty():
		return
	var previous := _current_track
	_current_track = track
	if _quiet or DisplayServer.get_name() == "headless":
		return
	if not _tracks.has(track):
		var source := load("res://audio/%s.wav" % track) as AudioStreamWAV
		if source == null:
			return
		var loop := source.duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
		_tracks[track] = loop
	var crossfade := _music.playing and track in BattleScreen.FINALE_TRACKS and previous in BattleScreen.FINALE_TRACKS
	_clear_music_fade()
	if crossfade:
		_music_tail.stream = _music.stream
		_music_tail.volume_db = _music.volume_db
		_music_tail.play(_music.get_playback_position())
	_music.stream = _tracks[track]
	_music.volume_db = -42.0 if crossfade else MUSIC_VOLUME
	_music.play()
	if crossfade:
		_music_fade = create_tween().set_parallel(true)
		_music_fade.tween_property(_music, "volume_db", MUSIC_VOLUME, SCORE_FADE)
		_music_fade.tween_property(_music_tail, "volume_db", -42.0, SCORE_FADE)
		_music_fade.chain().tween_callback(_music_tail.stop)


func _clear_music_fade() -> void:
	if _music_fade != null:
		_music_fade.kill()
		_music_fade = null
	_music_tail.stop()


func _play_effect(cue: String) -> void:
	if _quiet or DisplayServer.get_name() == "headless":
		return
	_effects.stream = load("res://audio/%s.wav" % cue)
	_effects.play()
