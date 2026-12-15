extends Control

signal return_requested
signal retry_requested
signal next_requested
signal skip_requested
signal saved(leave_after: bool)
signal music_requested(track: String)
signal sound_requested(cue: String)
signal field_saturation_changed(percent: float)

const Look = preload("res://scripts/ui/palette.gd")
const Pad = preload("res://scripts/ui/gamepad.gd")
const Art = preload("res://scripts/ui/battle_art.gd")
const Board = preload("res://scripts/ui/board.gd")
const Battle = preload("res://scripts/core/battle.gd")
const Campaign = preload("res://scripts/core/campaign.gd")
const Commander = preload("res://scripts/core/commander.gd")
const Tactics = preload("res://scripts/core/tactics.gd")
const Cue = preload("res://scripts/ui/lesson_cue.gd")
const Glow = preload("res://scripts/ui/lesson_glow.gd")
const LessonHint = preload("res://scripts/ui/lesson_hint.gd")
const PhaseBanner = preload("res://scripts/ui/phase_banner.gd")
const Duel = preload("res://scripts/ui/duel.gd")
const FormReveal = preload("res://scripts/ui/form_reveal.gd")
const ActionEffect = preload("res://scripts/ui/action_effect.gd")
const EMPTY := Vector2i(-1, -1)
const ENEMY_ATTACK_PAUSE := 0.20
const FINALE_TRACKS := ["finale", "finale_battle", "finale_climax"]

var battle: Battle
var standalone := false
var reduced_motion := false
var ultra_effects := true
var portrait_layout := false
var field_saturation := 100.0
var earlier_dialogue: Array[Dictionary] = []
var _board: Board
var _battle_layout: MarginContainer
var _turn: Label
var _objective: Label
var _location: Label
var _identity: HBoxContainer
var _orders: VBoxContainer
var _forecast_scroll: ScrollContainer
var _guide_scroll: ScrollContainer
var _action_menu: PanelContainer
var _action_list: VBoxContainer
var _hover: Label
var _feed: Label
var _guide: Label
var _guide_count: Label
var _lesson_phase := Cue.Phase.NONE
var _guide_key := ""
var _guided_button: Button
var _end_glow: Glow
var _lesson_tip: LessonHint
var _phase_banner: PhaseBanner
var _lesson: Dictionary = {}
var _guide_detail: Label
var _pass: Button
var _overview: Button
var _threat_button: Button
var _toolbar: HBoxContainer
var _touch_back: Button
var _pad_prompts: Container
var _pad_device := -1
var _pad_prompt_state: Array = []
var _modal: Control
var _duel: Duel
var _form_reveal: FormReveal
var _presenting := false
var _ai_pending := false
var _selected := ""
var _target := ""
var _mode := ""
var _menu_requested := false
var _inspect := ""
var _message := ""
var _threat := false
var _show_log := false
var _dialogue_key := ""
var _detail_signature := ""
var _last_lesson := -1
var _finale_stage := -1
var _announced_phase := ""


func _ready() -> void:
	_build()
	_board.attach(battle)
	_board.pad_device = _pad_device
	_board.set_field_saturation(field_saturation / 100.0)
	_update_pad_prompts()
	_frame_battle()
	_refresh(false)


func _build() -> void:
	Look.full(self, Look.overlay(Look.INK))
	_battle_layout = Look.margin(18, 12)
	Look.full(self, _battle_layout)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	_battle_layout.add_child(layout)

	var heading := HBoxContainer.new()
	layout.add_child(heading)
	var title := VBoxContainer.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_constant_override("separation", 1)
	heading.add_child(title)
	_location = Look.label("", 13, Look.GOLD)
	_turn = Look.label("", 16, Look.PAPER)
	_turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if portrait_layout:
		var metadata := HBoxContainer.new()
		title.add_child(metadata)
		metadata.add_child(_location)
		metadata.add_child(Look.spacer(true))
		metadata.add_child(_turn)
	else:
		title.add_child(_location)
		heading.add_child(_turn)
	var chapter_title := Look.label(battle.scenario.title, 29, Look.PAPER, true)
	if portrait_layout:
		chapter_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_child(chapter_title)
	_objective = Look.paragraph("", 17 if portrait_layout else 15, Look.PAPER)
	title.add_child(_objective)

	_toolbar = HBoxContainer.new()
	_toolbar.alignment = BoxContainer.ALIGNMENT_END
	_toolbar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_toolbar.add_theme_constant_override("separation", 6)
	if portrait_layout:
		_toolbar.add_child(Look.button("Menu", _confirm_return))
	_threat_button = Look.button("Minaccia", _toggle_threat)
	_threat_button.toggle_mode = true
	_threat_button.tooltip_text = "Violetto · Portata delle unità nemiche"
	_toolbar.add_child(_threat_button)
	_overview = Look.button("Mappa" if portrait_layout else "Mappa intera", _toggle_overview)
	_overview.toggle_mode = true
	_toolbar.add_child(_overview)
	if not portrait_layout:
		_toolbar.add_child(Look.button("Cronaca", _open_log))
		var backlog := Look.button("Backlog", _open_backlog)
		backlog.tooltip_text = "Dialoghi letti e scelte · B"
		_toolbar.add_child(backlog)
		_toolbar.add_child(Look.button("Salva", _save_position))
		_toolbar.add_child(Look.button("Menu", _confirm_return))
		heading.add_child(_toolbar)

	var map_panel := PanelContainer.new()
	map_panel.add_theme_stylebox_override("panel", Look.box(Look.INK, Color("#6a624d"), 1, 0))
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(map_panel)
	_board = Board.new()
	_board.reduced_motion = reduced_motion
	_board.ultra_effects = ultra_effects
	_board.portrait_layout = portrait_layout
	_board.cell_pressed.connect(_cell_clicked)
	_board.cell_hovered.connect(_cursor_changed)
	_board.cancel_pressed.connect(_cancel_order)
	_board.attack_target_stepped.connect(_step_attack_target)
	_board.view_changed.connect(_position_action_menu)
	map_panel.add_child(_board)

	_action_menu = PanelContainer.new()
	var menu_style := Look.box(Color("#142432"), Look.GOLD, 8, 4)
	menu_style.shadow_color = Color("#070d1899")
	menu_style.shadow_size = 8
	menu_style.shadow_offset = Vector2(0, 3)
	_action_menu.add_theme_stylebox_override("panel", menu_style)
	_action_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	_action_menu.mouse_force_pass_scroll_events = false
	_action_menu.hide()
	_board.add_child(_action_menu)
	_action_list = VBoxContainer.new()
	_action_list.custom_minimum_size.x = 210
	_action_list.add_theme_constant_override("separation", 4)
	_action_menu.add_child(_action_list)

	var hud := PanelContainer.new()
	hud.custom_minimum_size.y = 176 if portrait_layout else 140
	hud.add_theme_stylebox_override("panel", Look.box(Look.PANEL, Color("#6a624d"), 10, 4))
	layout.add_child(hud)
	if portrait_layout:
		layout.move_child(hud, 1)
	var hud_contents := Control.new()
	hud_contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_contents.clip_contents = true
	hud.add_child(hud_contents)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 16)
	Look.full(hud_contents, strip)
	_identity = HBoxContainer.new()
	_identity.custom_minimum_size.x = 245 if portrait_layout else 310
	strip.add_child(_identity)
	strip.add_child(VSeparator.new())
	_guide_scroll = ScrollContainer.new()
	_guide_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_guide_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_child(_guide_scroll)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 2)
	_guide_scroll.add_child(lines)
	_guide_count = Look.label("", 15 if portrait_layout else 13, Glow.YELLOW)
	lines.add_child(_guide_count)
	_guide = Look.paragraph("", 22 if portrait_layout else 20, Look.PAPER)
	lines.add_child(_guide)
	_guide_detail = Look.paragraph("", 18 if portrait_layout else 14, Look.PAPER)
	lines.add_child(_guide_detail)
	_hover = Look.paragraph("", 15 if portrait_layout else 13, Look.MUTED)
	lines.add_child(_hover)
	_feed = Look.paragraph("", 15 if portrait_layout else 13, Look.MUTED)
	lines.add_child(_feed)
	_forecast_scroll = ScrollContainer.new()
	_forecast_scroll.custom_minimum_size.x = 270
	_forecast_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if portrait_layout:
		_forecast_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_forecast_scroll.hide()
	strip.add_child(_forecast_scroll)
	_orders = VBoxContainer.new()
	_orders.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orders.add_theme_constant_override("separation", 4)
	_forecast_scroll.add_child(_orders)
	_pass = Look.button("Fine fase  [E]", _end_turn)
	_pass.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if portrait_layout:
		_touch_back = Look.button("Annulla", _cancel_order)
		_toolbar.add_child(_touch_back)
		_toolbar.add_child(_pass)
		for control: Button in _toolbar.get_children():
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			control.custom_minimum_size.y = 66
		layout.add_child(_toolbar)
	else:
		strip.add_child(_pass)
	_end_glow = Glow.new()
	Look.full(_pass, _end_glow)
	_end_glow.hide()
	_pad_prompts = HFlowContainer.new() if portrait_layout else HBoxContainer.new()
	_pad_prompts.add_theme_constant_override("h_separation" if portrait_layout else "separation", 18)
	layout.add_child(_pad_prompts)
	_lesson_tip = LessonHint.new()
	Look.full(self, _lesson_tip)
	_phase_banner = PhaseBanner.new()
	Look.full(_board, _phase_banner)


func show_status(text: String) -> void:
	_message = text
	_update_feed()


func set_pad_device(device: int) -> void:
	var was_aiming := _pad_attack_mode()
	_pad_device = device
	if not is_instance_valid(_board):
		return
	_board.pad_device = device
	if _pad_attack_mode() and not was_aiming:
		_place_attack_cursor()
	_refresh(false)
	if device >= 0 and _controllable():
		if _action_menu.visible:
			_focus_action_menu()
		elif get_viewport().gui_get_focus_owner() == null:
			_board.grab_focus()


func _update_pad_prompts() -> void:
	var choosing := _pad_attack_mode() and (_target.is_empty() or _target != _aimed_target())
	var state := [_pad_device, _pad_attack_mode(), choosing]
	if state == _pad_prompt_state:
		return
	_pad_prompt_state = state
	var enabled := _pad_device >= 0
	_pass.text = "Fine fase" if enabled or portrait_layout else "Fine fase  [E]"
	Pad.button_icon(_pass, JOY_BUTTON_Y, _pad_device)
	_pad_prompts.visible = enabled
	for child: Node in _pad_prompts.get_children():
		_pad_prompts.remove_child(child)
		child.queue_free()
	if enabled:
		var aiming := _pad_attack_mode()
		_pad_prompts.add_child(Pad.prompt(Pad.DIRECTION, "Cambia bersaglio" if aiming else "Cursore"))
		_pad_prompts.add_child(Pad.prompt(Pad.icon(JOY_BUTTON_A, _pad_device),
			"Seleziona" if choosing else "Conferma"))
		_pad_prompts.add_child(Pad.prompt(Pad.icon(JOY_BUTTON_B, _pad_device), "Annulla" if aiming else "Indietro"))
		_pad_prompts.add_child(Pad.prompt(Pad.icon(JOY_BUTTON_X, _pad_device), "Bersaglio seguente" if aiming else "Unità o bersagli"))
		_pad_prompts.add_child(Pad.prompt(Pad.TOOLBAR, "Barra comandi"))
		_pad_prompts.add_child(Pad.prompt(Pad.MENU, "Menu"))


func _save_position() -> void:
	if not _presenting:
		saved.emit(false)


func _cursor_changed(cell: Vector2i) -> void:
	if _board.aiming_attack and _aimed_target() != _board.attack_preview:
		_refresh(false)
	else:
		_cell_hovered(cell)


func _cell_hovered(cell: Vector2i) -> void:
	if cell == EMPTY:
		_hover.text = ""
		return
	var unit := _unit_at(cell)
	if unit.get("id") == battle.scenario.boss and battle.boss_reveal_pending():
		unit = battle.boss_change.before
	var ground := Tactics.terrain(battle.scenario, cell)
	var status := "%s · %s" % [_board.terrain_name(cell, ground.name),
		"Invalicabile" if ground.cost == 0 else "Costo movimento %s" % int(ground.cost)]
	if not unit.is_empty():
		status = "%s · %s PS  |  %s" % [unit.name, unit.hp, status]
	var route: Dictionary = _board.escort_routes.get(unit.get("id", ""), {})
	if not route.is_empty():
		if route.evacuates:
			status += " · Raggiunge l’uscita in questa fase alleata"
		elif route.path.size() == 1:
			status += " · Aspetta che si liberi il passaggio"
		if route.exposed:
			status += " · Rischia il tiro nemico"
	if battle.ice.has(cell) and not battle.boss_reveal_pending():
		status += " · Gelo: %d PS a inizio della propria fase" % int(battle.scenario.get("ice_damage", 5))
	elif _board._ice_warning.has(cell):
		status += " · Gelerà al turno %d" % (battle.turn + 1)
	elif _board._ritual_passage.has(cell):
		status += " · Varco sgombro dal gelo"
	_hover.text = status


func _cell_clicked(cell: Vector2i) -> void:
	if not _controllable():
		return
	if not _mode.is_empty():
		if not _target.is_empty() and battle.units[_target].pos == cell:
			_confirm_action()
			return
		for id: String in _legal_targets():
			if battle.units[id].pos == cell:
				_select_target(id)
				return
		show_status("Scegli un nemico con il mirino." if _board.aiming_attack else "Scegli un bersaglio evidenziato.")
		return
	var unit := _unit_at(cell)
	if not unit.is_empty():
		if unit.side == "E" and not _selected.is_empty():
			if battle.targets(_selected, "attack").has(unit.id):
				_open_action("attack")
				_select_target(unit.id)
				return
			if _board.attack_area.has(cell):
				show_status("Sposta l’unità per entrare in portata.")
				return
		var keep_position: bool = _lesson.get("actor") == unit.id and _lesson.get("action") not in ["move", "endturn"]
		_menu_requested = _selected == unit.id or keep_position
		_inspect = unit.id
		_selected = unit.id if unit.side == "P" and battle.can_act(unit.id) else ""
		_message = ""
		_refresh(false)
	elif _board.reachable.has(cell):
		_commit(Battle.command("move", _selected, "", cell))
	else:
		_deselect()


func _accepts_guide_cell() -> bool:
	return _lesson_phase in [Cue.Phase.ACTOR, Cue.Phase.DESTINATION, Cue.Phase.RESELECT, Cue.Phase.TARGET, Cue.Phase.CONFIRM]


func _deselect() -> void:
	_menu_requested = false
	_selected = ""
	_inspect = ""
	_message = ""
	_refresh(false)


func _unit_at(cell: Vector2i) -> Dictionary:
	for unit: Dictionary in battle.units.values():
		if unit.pos == cell and Tactics.alive(unit):
			return unit
	return {}


func _open_action(action: String) -> void:
	if not _controllable():
		return
	if action == "undo_move":
		_undo_movement()
		return
	if not _available_actions().has(action):
		return
	if action == "wait":
		_commit(Battle.command(action, _selected))
		return
	_mode = action
	_menu_requested = false
	_target = ""
	if action in ["item", "sever", "seal"]:
		_target = _selected
	elif _lesson.is_empty():
		var allowed := _legal_targets()
		if allowed.size() == 1 and allowed[0] == _selected:
			_target = _selected
	if _pad_attack_mode() or (action in ["attack", "joint"]
			and _lesson.get("actor") == _selected and _lesson.get("action") == action):
		_place_attack_cursor()
	_message = ""
	_refresh(false)
	if not _target.is_empty():
		_board.cursor = battle.units[_target].pos
	if not _target.is_empty() or _pad_device >= 0:
		_board.grab_focus()


func _legal_targets() -> Array[String]:
	return battle.targets(_selected, _mode)


func _pad_attack_mode() -> bool:
	return _pad_device >= 0 and _mode in ["attack", "joint"]


func _aimed_target() -> String:
	if _mode not in ["attack", "joint"]:
		return _target
	var cursor_id: String = _unit_at(_board.cursor).get("id", "")
	return cursor_id if not cursor_id.is_empty() and _legal_targets().has(cursor_id) else _target


func _place_attack_cursor() -> void:
	var candidates := _legal_targets()
	if candidates.is_empty():
		return
	var aimed := _aimed_target()
	var suggested: String = _lesson.get("target", "")
	if not candidates.has(aimed):
		aimed = suggested if candidates.has(suggested) else candidates[0]
	_board.cursor = battle.units[aimed].pos
	_board.reveal([battle.units[_selected].pos, _board.cursor])


func _step_attack_target(step: int) -> void:
	if not _controllable() or not _pad_attack_mode():
		return
	var candidates := _legal_targets()
	if candidates.is_empty():
		return
	var aimed := _aimed_target()
	var index := candidates.find(aimed)
	var next := candidates[posmod(index + step, candidates.size())] if index >= 0 else candidates[0]
	if next != aimed:
		_target = ""
	_board.focus_cell(battle.units[next].pos)


func _confirm_action() -> void:
	if not _controllable() or _mode.is_empty() or _target.is_empty():
		return
	var aim := "" if _mode in ["item", "sever", "seal"] else _target
	_commit(Battle.command(_mode, _selected, aim))


func _cancel_action() -> void:
	if not _controllable() or _mode.is_empty():
		return
	_menu_requested = true
	_mode = ""
	_target = ""
	_message = ""
	_refresh(false)


func _cancel_order() -> void:
	if not _controllable():
		return
	if not _mode.is_empty():
		_cancel_action()
	elif battle.can_undo_move(_selected):
		_undo_movement()
	elif not _inspect.is_empty():
		_deselect()


func _undo_movement() -> void:
	var id := _selected
	if not battle.can_undo_move(id):
		return
	var destination: Vector2i = battle.units[id].pos
	var error := battle.undo_move(id)
	if not error.is_empty():
		show_status(error)
		return
	_menu_requested = false
	_board.cursor = battle.units[id].pos
	_message = "Movimento annullato."
	var path := Tactics.movement_path(battle.scenario, battle.walkable(id), destination)
	path.reverse()
	if path.size() > 1:
		if DisplayServer.get_name() != "headless":
			_lock_view()
			await _board.travel(id, path)
		else:
			_board.face_unit(id, path[-1] - path[-2])
	_unlock_view()


func _commit(order: Dictionary) -> void:
	if _presenting:
		return
	var start := battle.events.size()
	var strike_start := battle.strikes.size()
	var lesson_index := battle.lesson_index
	var animate := DisplayServer.get_name() != "headless"
	var was_waiting_for_reveal := battle.boss_reveal_pending()
	var ability := data_ability(order.actor) if order.action == "skill" and battle.units.has(order.actor) else {}
	var path: Array[Vector2i] = []
	var direction := Vector2i.ZERO
	if order.action == "move":
		path = Tactics.movement_path(battle.scenario, battle.walkable(order.actor), Tactics.grid_pos(order.pos))
		if path.size() > 1:
			direction = path[-1] - path[-2]
	elif not str(order.target).is_empty() and battle.units.has(order.target) and battle.units.has(order.actor):
		direction = battle.units[order.target].pos - battle.units[order.actor].pos
	var enemy_attack := animate and _enemy_attack(order)
	if enemy_attack:
		_lock_view()
		var points: Array[Vector2i] = [battle.units[order.target].pos, battle.units[order.actor].pos]
		_board.reveal(points)
		_board.face_unit(order.actor, direction)
		_board.face_unit(order.target, -direction)
		_board.refresh_units()
		await RenderingServer.frame_post_draw
		await get_tree().create_timer(ENEMY_ATTACK_PAUSE).timeout
	var error := battle.execute(order)
	if not error.is_empty():
		if enemy_attack:
			_unlock_view()
		show_status(error)
		return
	_message = ""
	_mode = ""
	_target = ""
	var next := battle.lesson()
	_menu_requested = order.action == "move" and order.actor == _selected and battle.can_act(_selected)
	if _menu_requested and lesson_index != battle.lesson_index and not next.is_empty() and next.actor != _selected:
		_menu_requested = false
		_selected = ""
		_inspect = ""
	elif order.action == "endturn" or not battle.can_act(_selected):
		_selected = ""
		if order.action == "endturn" or not next.is_empty():
			_inspect = ""
	var strikes := battle.strikes.slice(strike_start)
	var entries := battle.events.slice(start)
	if animate and path.size() > 1:
		_lock_view()
		await _board.travel(order.actor, path)
	else:
		_board.face_unit(order.actor, direction)
	for shot: Dictionary in strikes:
		var line: Vector2i = shot.defender.pos - shot.attacker.pos
		_board.face_unit(shot.attacker.id, line)
		_board.face_unit(shot.defender.id, -line)
	if animate:
		if was_waiting_for_reveal and not battle.boss_reveal_pending():
			_clear_modal()
			var first := int(battle.boss_change.after_strike)
			await _present_scenes(battle.strikes.slice(first), [battle.boss_change], first)
		else:
			var cue := _action_feedback(order, ability, entries)
			if not cue.is_empty():
				_lock_view()
				if cue.kind in ["fire", "frost"]:
					sound_requested.emit("hit")
				var at_impact := Callable()
				if cue.hits.any(func(hit: Dictionary) -> bool: return not hit.healing):
					at_impact = _stage_finale.bind(1)
				await _board.animate_action(cue, at_impact)
			var changes := entries.filter(func(event: Dictionary) -> bool: return event.has("after_strike"))
			if not strikes.is_empty() or not changes.is_empty():
				await _present_scenes(strikes, changes, strike_start)
	_unlock_view()


func _enemy_attack(order: Dictionary) -> bool:
	if battle.phase != "E" or order.action not in ["attack", "joint", "skill"] or not battle.units.has(order.target):
		return false
	return battle.units[order.target].side != "E" and battle.targets(order.actor, order.action).has(order.target)


func _unlock_view() -> void:
	_presenting = false
	_board.input_locked = false
	_refresh()


func _action_feedback(order: Dictionary, ability: Dictionary, entries: Array[Dictionary]) -> Dictionary:
	var kind: String = ability.get("effect", "") if order.action == "skill" else order.action
	if not ActionEffect.TONES.has(kind):
		return {}
	var actor: Dictionary = battle.units[order.actor]
	var aim: Dictionary = battle.units.get(order.target, actor)
	if kind in ["sever", "seal"]:
		aim = battle.units[battle.scenario.boss]
	var hits: Array[Dictionary] = []
	for event: Dictionary in entries:
		if event.type in ["heal", "damage"] and event.value > 0:
			hits.append({"cell": battle.units[event.subject].pos, "amount": event.value,
				"healing": event.type == "heal"})
		elif event.type == "inherit":
			kind = "inherit"
	return {"kind": kind, "source": actor.pos, "target": aim.pos, "hits": hits}


func _lock_view() -> void:
	_presenting = true
	_board.input_locked = true
	_board.reachable.clear()
	_board.attack_area.clear()
	_board.attack_now.clear()
	_board.aiming_attack = false
	_board.show_impassable = false
	_board.escort_routes.clear()
	_board.targets.clear()
	_board.ability_radius = -1
	_board.set_guide(EMPTY, EMPTY, false, false)
	_board.refresh_field()
	_action_menu.hide()
	_forecast_scroll.hide()
	_lesson_tip.clear()
	_end_glow.hide()
	_pass.disabled = true
	_board.grab_focus()


func _present_scenes(strikes: Array[Dictionary], changes: Array[Dictionary], initial_strike: int) -> void:
	_lock_view()
	var first := 0
	for change: Dictionary in changes:
		var boundary := clampi(int(change.after_strike) - initial_strike, first, strikes.size())
		if boundary > first:
			await _play_duel(strikes, first, boundary)
		if change.type == "phase":
			if battle.boss_reveal_pending():
				return
			await _play_boss_phase(change)
		else:
			await _play_form(change)
		first = boundary
	if first < strikes.size():
		await _play_duel(strikes, first, strikes.size())
	_board.grab_focus()
	_board.refresh_units()
	_update_feed()
	_refresh_context()
	if not strikes.is_empty():
		await get_tree().create_timer(0.35 if reduced_motion else 1.1).timeout


func _play_duel(strikes: Array[Dictionary], first: int, end: int) -> void:
	_duel = Duel.new()
	_duel.impact.connect(func(cue: String, damage: int) -> void:
		sound_requested.emit(cue)
		if damage > 0:
			_stage_finale(1))
	Look.full(self, _duel)
	_duel.play(strikes, battle.is_night(), reduced_motion, first, end)
	await _duel.finished
	_duel.hide()
	_duel.queue_free()
	_duel = null
	for i in range(first, end):
		if strikes[i].damage > 0:
			_stage_finale(1)
			break


func _play_boss_phase(change: Dictionary) -> void:
	await _play_form(change)
	_stage_finale(2)
	var boss: Dictionary = change.after
	var points: Array[Vector2i] = [boss.pos]
	_board.reveal(points)
	_board.refresh_units()
	var cue := {"kind": "ice_surge", "source": boss.pos, "target": boss.pos, "hits": [], "title": boss.name}
	await _board.animate_action(cue, func() -> void:
		_objective.text = battle.objective())


func _play_form(change: Dictionary) -> void:
	_form_reveal = FormReveal.new()
	_form_reveal.revealed.connect(func() -> void:
		if change.type == "phase":
			_stage_finale(2)
		sound_requested.emit("transform"))
	Look.full(self, _form_reveal)
	_form_reveal.play(change, reduced_motion, ultra_effects)
	await _form_reveal.finished
	_form_reveal.hide()
	_form_reveal.queue_free()
	_form_reveal = null


func _controllable() -> bool:
	return (is_instance_valid(_board) and not _presenting and not _show_log and _modal == null
		and battle.phase == "P" and battle.outcome == "playing" and battle.dialogue().is_empty())


func _has_available_unit() -> bool:
	for id: String in battle.units:
		if battle.units[id].side == "P" and battle.can_act(id):
			return true
	return false


func _end_turn() -> void:
	if _controllable() and not _pass.disabled:
		_commit(Battle.command("endturn"))


func _refresh(update_threat := true) -> void:
	var data := battle.scenario
	_location.text = "%02d   /   %s" % [int(data.number), data.location.to_upper()]
	_turn.text = "%s   ·   Turno %s   ·   %s" % [Battle.PHASE_NAMES[battle.phase], battle.turn,
		"Notte" if battle.is_night() else "Giorno"]
	_objective.text = battle.objective()
	_refresh_modal()
	_announce_phase()
	_lesson = battle.lesson() if _controllable() else {}
	_lesson_phase = Cue.phase(_lesson, _selected, _mode, _target, _menu_requested)
	_pass.disabled = not _controllable() or not _mode.is_empty()
	if portrait_layout:
		_touch_back.visible = _controllable() and not _inspect.is_empty()
	_end_glow.visible = _lesson_phase == Cue.Phase.END_TURN and not _has_available_unit()
	_end_glow.set_pulse(_end_glow.visible and not reduced_motion)
	if battle.lesson_index != _last_lesson and not _lesson.is_empty():
		_last_lesson = battle.lesson_index
		_board.reveal(_lesson_points(_lesson))
	_update_guide()
	_update_pad_prompts()
	_update_feed()
	_update_board(update_threat)
	_refresh_context()
	_focus_guide()
	_cell_hovered(_board.cursor)
	_update_guide_tip()
	_schedule_ai()
	_refresh_music()


func _announce_phase() -> void:
	if _presenting or _show_log or battle.outcome != "playing" or not battle.dialogue().is_empty():
		return
	var key := "%s:%s" % [battle.phase, battle.turn]
	if key == _announced_phase:
		return
	_announced_phase = key
	if DisplayServer.get_name() == "headless":
		return
	_lock_view()
	await _phase_banner.present(battle.phase, battle.turn, reduced_motion)
	_unlock_view()


func _stage_finale(stage: int) -> void:
	if battle.scenario.music == FINALE_TRACKS[0] and stage > _finale_stage:
		_finale_stage = stage
		music_requested.emit(FINALE_TRACKS[stage])


func _refresh_music() -> void:
	if battle.outcome == "victory" and battle.dialogue().is_empty():
		music_requested.emit("victory")
		return
	var soundtrack: String = battle.scenario.music
	if soundtrack == FINALE_TRACKS[0]:
		var revealed := battle.boss_phase > 0 and not battle.boss_reveal_pending()
		_stage_finale(2 if revealed else int(battle.damage_dealt))
		return
	var team := 0
	for unit: Dictionary in battle.units.values():
		if unit.side == "P" and Tactics.alive(unit) and unit.profile != "civilian":
			team += 1
	if battle.outcome == "playing" and team in [1, 2]:
		soundtrack = ("shiranui" if soundtrack == "festival" else soundtrack) + "_crisis"
	music_requested.emit(soundtrack)


func _update_guide() -> void:
	_guide_count.visible = _lesson_phase != Cue.Phase.NONE
	_guide_detail.text = ""
	if _lesson_phase != Cue.Phase.NONE:
		var player_steps := 0
		var number := 0
		for i in range(battle.guide_limit()):
			if battle.scenario.lessons[i].side == "P":
				player_steps += 1
				if i <= battle.lesson_index:
					number += 1
		_guide_count.text = "GUIDA   %s / %s" % [number, player_steps]
		var segments: PackedStringArray = _lesson.hint.split("|")
		_guide.text = segments[0]
		_guide_detail.text = segments[1] if segments.size() > 2 else ""
		if _lesson_phase in [Cue.Phase.DESTINATION, Cue.Phase.RESELECT]:
			_guide_detail.text += "\nBlu · Movimento     Rosso · Portata d’attacco"
		elif _lesson_phase == Cue.Phase.END_TURN and not _end_glow.visible:
			_guide_detail.text = "Puoi ancora comandare le altre unità. Premi Fine fase quando hai finito."
	elif battle.phase != "P" and battle.outcome == "playing":
		_guide.text = "Si muovono le unità %s." % ("alleate" if battle.phase == "A" else "nemiche")
	elif _mode.is_empty():
		_guide.text = "Seleziona un’unità" if _selected.is_empty() else "Scegli una casella blu o seleziona di nuovo l’unità"
		if _menu_requested and not _selected.is_empty():
			_guide.text = "Scegli un’azione"
		_guide_detail.text = "Rotella per lo zoom · Tasto centrale per spostare la mappa" if _selected.is_empty() else (
			"Blu · Movimento     Rosso · Portata d’attacco")
		if _pad_device >= 0 and _selected.is_empty():
			_guide_detail.text = "Levetta destra · Camera     Dorsali · Zoom"
		if _selected.is_empty() and battle.scenario.has("escort"):
			_guide.text = "Apri il passaggio ai civili"
			_guide_detail.text = "Tratteggi · Prossimi passi dei civili\nAmbra · Il nemico può raggiungere la meta"
		elif _selected.is_empty() and battle.scenario.objective == "survive":
			_guide.text = "Unità da proteggere · %s" % battle.units[battle.scenario.hero].name
			_guide_detail.text = "Dai ordini alle unità disponibili. Usa Fine fase quando sei pronto."
		elif _selected.is_empty() and battle.scenario.has("seals") and battle.boss_phase > 0 and not battle.boss_reveal_pending():
			var frost := "Fiocco · −%d PS a inizio fase" % int(battle.scenario.get("ice_damage", 5))
			var goal := "Oro · Area dalla quale Squire può recidere il legame"
			if battle.flags.get("severed", false):
				goal = "Oro · Area dalla quale Yoko può spezzare il nucleo"
				if not battle.ritual_passage().is_empty():
					goal = "Verde acqua · Varco sgombro dal gelo"
			_guide.text = "Squire e Yoko devono sopravvivere"
			_guide_detail.text = "%s\n%s" % [frost, goal]
	else:
		_guide.text = "Scegli il bersaglio" if _target.is_empty() else "Seleziona di nuovo il bersaglio per confermare"
		_guide_detail.text = "Invio seleziona · Esc o clic destro annulla" if _pad_device < 0 else "Usa i comandi sotto la mappa per confermare o annullare"
	if _mode in ["attack", "joint"]:
		var weapon: Dictionary = battle.scenario.weapons[battle.units[_selected].weapon]
		var aimed := _aimed_target()
		if not aimed.is_empty():
			_guide.text = "Bersaglio · %s" % battle.units[aimed].name
			_guide_detail.text = "Conferma l’attacco su questa unità." if _target == aimed else (
				"Scegli il bersaglio indicato per passare alla conferma.")
		elif _legal_targets().is_empty():
			_guide.text = "Nessun nemico a portata"
			_guide_detail.text = "Portata %s · Torna alle azioni per cambiare ordine" % _weapon_range(weapon)
		else:
			_guide_detail.text = "Mirino · Bersagli validi | Rosso · Portata %s" % _weapon_range(weapon)


func _update_guide_tip() -> void:
	if _board.aiming_attack and not _board.attack_preview.is_empty():
		var name: String = battle.units[_board.attack_preview].name
		var caption := "Conferma su %s" % name if _target == _board.attack_preview else "Seleziona %s" % name
		_lesson_tip.present(caption, _board.attack_anchor(), _board, _hint_obstacles, true)
		return
	var cell_focus := _board.guide_anchor()
	match _lesson_phase:
		Cue.Phase.ACTOR:
			_lesson_tip.present("Seleziona %s" % battle.units[_lesson.actor].name, cell_focus, _board, _hint_obstacles)
		Cue.Phase.DESTINATION:
			_lesson_tip.present("Scegli questa casella", cell_focus, _board, _hint_obstacles)
		Cue.Phase.RESELECT:
			_lesson_tip.present("Apri le azioni dell’unità", cell_focus, _board, _hint_obstacles)
		Cue.Phase.MENU:
			if is_instance_valid(_guided_button):
				_lesson_tip.present("Scegli %s" % _guided_button.text, _guided_button, _board, _hint_obstacles, true)
			else:
				_lesson_tip.clear()
		Cue.Phase.TARGET:
			_lesson_tip.present("Seleziona %s" % battle.units[_lesson.target].name, cell_focus, _board, _hint_obstacles)
		Cue.Phase.CONFIRM:
			_lesson_tip.present("Conferma su %s" % battle.units[_lesson.target].name, cell_focus, _board, _hint_obstacles)
		Cue.Phase.END_TURN:
			if _end_glow.visible:
				_lesson_tip.present("Cedi il turno", _pass, self)
			else:
				_lesson_tip.clear()
		_:
			_lesson_tip.clear()


func _hint_obstacles() -> Array[Rect2]:
	var obstacles: Array[Rect2] = []
	for unit: Dictionary in battle.units.values():
		if Tactics.alive(unit):
			var bounds := _board.cell_rect(unit.pos)
			obstacles.append(Rect2(_board.get_global_rect().position + bounds.position, bounds.size))
	if _action_menu.visible:
		obstacles.append(_action_menu.get_global_rect())
	return obstacles


func _focus_guide() -> void:
	var key := "%s:%s" % [battle.lesson_index, _lesson_phase]
	if _guide_key == key:
		return
	_guide_key = key
	if _accepts_guide_cell():
		if not _board.aiming_attack and (_lesson_phase != Cue.Phase.ACTOR or _selected.is_empty()):
			_board.cursor = _board.guided_cell
		_board.grab_focus()
	elif _lesson_phase == Cue.Phase.END_TURN:
		if _end_glow.visible:
			_pass.grab_focus()
		else:
			_board.grab_focus()
	elif is_instance_valid(_guided_button) and _guided_button.is_visible_in_tree():
		_guided_button.grab_focus()


func _lesson_points(step: Dictionary) -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	if battle.units.has(step.actor):
		points.append(battle.units[step.actor].pos)
	if battle.units.has(step.target):
		points.append(battle.units[step.target].pos)
	elif step.action == "move":
		points.append(Tactics.grid_pos(step.pos))
	return points


func _frame_battle() -> void:
	var step := battle.lesson()
	var points: Array[Vector2i] = []
	if not step.is_empty():
		points = _lesson_points(step)
	for unit: Dictionary in battle.units.values():
		if Tactics.alive(unit):
			points.append(unit.pos)
	if step.is_empty() and battle.scenario.has("goal"):
		points.append(Tactics.grid_pos(battle.scenario.goal))
	_board.frame(points, not step.is_empty())


func _toggle_overview() -> void:
	if _presenting:
		_overview.set_pressed_no_signal(not _overview.button_pressed)
		return
	if _overview.button_pressed:
		_overview.text = "Inquadra"
		_board.fit()
	else:
		_overview.text = "Mappa" if portrait_layout else "Mappa intera"
		_frame_battle()


func _update_feed() -> void:
	if not _message.is_empty():
		_feed.text = _message
		return
	for index in range(battle.events.size() - 1, -1, -1):
		var entry: Dictionary = battle.events[index]
		if entry.type not in ["move_north", "start"]:
			_feed.text = entry.text
			return
	_feed.text = ""


func _update_board(update_threat: bool) -> void:
	_board.selected = _selected
	_board.target = _target
	_board.aiming_attack = _controllable() and _mode in ["attack", "joint"]
	_board.attack_preview = _aimed_target() if _board.aiming_attack else ""
	var reachable := battle.walkable(_selected) if _mode.is_empty() and _controllable() else {}
	_board.attack_area = {}
	_board.attack_now = {}
	var actor: Dictionary = battle.units.get(_selected, {})
	if _controllable() and battle.can_act(_selected) and actor.profile != "civilian" and _mode in ["", "attack"]:
		var weapon: Dictionary = battle.scenario.weapons[actor.weapon]
		_board.attack_now = Tactics.range_zone(battle.scenario, [actor.pos], weapon.min_range, weapon.max_range)
		if _mode == "attack":
			for unit: Dictionary in battle.units.values():
				if Tactics.alive(unit) and Tactics.friendly(actor.side, unit.side):
					_board.attack_now.erase(unit.pos)
			_board.attack_area = _board.attack_now.duplicate()
		else:
			_board.attack_area = Tactics.range_zone(battle.scenario, reachable.keys(), weapon.min_range, weapon.max_range)
	if not actor.is_empty():
		reachable.erase(actor.pos)
	var focus := EMPTY
	var support := EMPTY
	if _lesson_phase != Cue.Phase.NONE:
		var guide_actor: Dictionary = battle.units.get(_lesson.actor, {})
		if not guide_actor.is_empty():
			focus = guide_actor.pos
		if _lesson_phase == Cue.Phase.DESTINATION:
			focus = Tactics.grid_pos(_lesson.pos)
		elif _lesson_phase in [Cue.Phase.TARGET, Cue.Phase.CONFIRM]:
			focus = battle.units[_lesson.target].pos
		if not guide_actor.is_empty():
			support = guide_actor.pos
	_board.reachable = reachable
	_board.show_impassable = not _menu_requested and not reachable.is_empty()
	_board.escort_routes = Commander.escort_plan(battle) if _controllable() and _selected.is_empty() else {}
	_board.set_guide(focus, support, _accepts_guide_cell(), _lesson_phase not in [Cue.Phase.NONE, Cue.Phase.END_TURN])
	_board.targets = {}
	for id: String in _legal_targets():
		_board.targets[id] = true
	_board.ability_radius = -1
	if _mode == "skill" and not _target.is_empty():
		var skill: Dictionary = data_ability(_selected)
		if skill.effect in ["fire", "frost"]:
			_board.ability_radius = skill.radius
	if update_threat:
		_board.hostile_area = _threat_area() if _threat else {}
	_board.refresh_units()


func data_ability(id: String) -> Dictionary:
	return battle.scenario.abilities.get(battle.units[id].ability, {})


func _refresh_context() -> void:
	var signature := "%s|%s|%s|%s|%s|%s|%s|%s" % [
		_selected, _inspect, _mode, _target, _aimed_target(), battle.history.size(), _controllable(), _menu_requested]
	if signature == _detail_signature:
		return
	_detail_signature = signature
	_guided_button = null
	for container: Container in [_identity, _orders, _action_list]:
		for child: Node in container.get_children():
			container.remove_child(child)
			child.queue_free()
	_forecast_scroll.visible = _controllable() and not _mode.is_empty()
	_guide_scroll.visible = not portrait_layout or not _forecast_scroll.visible
	_forecast_scroll.scroll_vertical = 0
	_action_menu.hide()

	var inspected := _inspect
	if inspected.is_empty() and not _lesson.is_empty() and not _lesson.actor.is_empty():
		inspected = _lesson.actor
	if inspected.is_empty():
		var legend := VBoxContainer.new()
		legend.add_theme_constant_override("separation", 2)
		_identity.add_child(legend)
		legend.add_child(Look.label("○  Squadra", 15, Look.BLUE))
		legend.add_child(Look.label("□  Alleati autonomi", 15, Look.JADE))
		legend.add_child(Look.label("◇  Avversari", 15, Look.CORAL))
		if not _board._ice_warning.is_empty():
			legend.add_child(Look.label("⌜  Gelo al turno %d" % (battle.turn + 1), 15, Board.ICE_WARNING))
		return

	var unit: Dictionary = battle.units[inspected]
	_describe_unit(unit)
	if _selected.is_empty() or not _controllable():
		return
	var actor: Dictionary = battle.units[_selected]
	if not _mode.is_empty():
		_show_forecast(actor)
		return
	if not _menu_requested:
		return
	var available := _available_actions()
	if battle.can_undo_move(_selected):
		available["undo_move"] = "Annulla movimento"
	for action: String in ["attack", "skill", "transform", "banish", "joint", "sever", "seal", "item", "wait", "undo_move"]:
		if not available.has(action):
			continue
		var guided: bool = _lesson_phase == Cue.Phase.MENU and _lesson.action == action
		var button := Look.button(available[action], _open_action.bind(action), guided)
		if action == "transform" and actor.transformed:
			button.tooltip_text = "3 PM · usa l’azione di Squire per questa fase"
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 60 if portrait_layout else 34
		button.add_theme_font_size_override("font_size", 20 if portrait_layout else 16)
		_action_list.add_child(button)
		if guided:
			_mark_guided(button)
	_position_action_menu()
	if _pad_device >= 0 and _action_menu.visible:
		_focus_action_menu()


func _focus_action_menu() -> void:
	var buttons := _action_list.get_children()
	for index in buttons.size():
		var button: Button = buttons[index]
		button.focus_neighbor_top = button.get_path_to(buttons[posmod(index - 1, buttons.size())])
		button.focus_neighbor_bottom = button.get_path_to(buttons[(index + 1) % buttons.size()])
		button.focus_neighbor_left = NodePath(".")
		button.focus_neighbor_right = NodePath(".")
	if is_instance_valid(_guided_button):
		_guided_button.grab_focus()
	elif not buttons.is_empty():
		var focused := get_viewport().gui_get_focus_owner()
		if focused == null or not _action_list.is_ancestor_of(focused):
			buttons[0].grab_focus()


func _available_actions() -> Dictionary:
	var available := battle.actions(_selected)
	if not available.is_empty() and battle.units[_selected].profile != "civilian":
		available["attack"] = "Attacca"
	return available


func _weapon_range(weapon: Dictionary) -> String:
	return str(int(weapon.min_range)) if weapon.min_range == weapon.max_range else "%d–%d" % [weapon.min_range, weapon.max_range]


func _mark_guided(button: Button) -> void:
	_guided_button = button
	var glow := Glow.new()
	Look.full(button, glow)
	glow.set_pulse(not reduced_motion)


func _describe_unit(unit: Dictionary) -> void:
	var portrait := Art.unit_portrait(unit)
	var photo := Look.background(portrait)
	photo.custom_minimum_size = Vector2(76, 76)
	photo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_identity.add_child(photo)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation", 2)
	_identity.add_child(identity)
	var tone: Color = Board.SIDES[unit.side]
	var name := Look.label(unit.name, 20, tone, true)
	identity.add_child(name)
	if unit.profile == "civilian":
		identity.add_child(Look.label("%s/%s PS" % [unit.hp, unit.max_hp], 15))
		identity.add_child(Look.paragraph("Civile · si muove in fase alleata", 13, Look.MUTED))
		return
	identity.add_child(Look.label("%s/%s PS   ·   %s/%s PM" % [unit.hp, unit.max_hp, unit.mana, unit.max_mana], 15))
	var weapon: Dictionary = battle.scenario.weapons[unit.weapon]
	identity.add_child(Look.paragraph("%s · Portata %s" % [weapon.name, _weapon_range(weapon)], 13, Look.MUTED))
	if not unit.status.is_empty():
		var statuses: Array[String] = []
		var names := {"burn": "Bruciatura", "guard": "Barriera", "root": "Immobilità", "stun": "Stordimento"}
		for status: String in unit.status:
			statuses.append("%s (%s)" % [names.get(status, status), unit.status[status]])
		identity.add_child(Look.paragraph(" · ".join(statuses), 13, Look.GOLD))
	elif unit.acted:
		identity.add_child(Look.label("Azione già usata", 13, Look.MUTED))
	var returning := _revival_text(unit)
	if not returning.is_empty():
		identity.add_child(Look.paragraph(returning, 13, Look.JADE if unit.side != "E" else Look.GOLD))


func _position_action_menu() -> void:
	if not is_instance_valid(_action_menu):
		return
	var visible := Rect2(Vector2.ZERO, _board.size).grow(-6)
	var open := _action_list.get_child_count() > 0 and not _selected.is_empty() and _controllable()
	if not open:
		_action_menu.hide()
		return
	var cell := _board.cell_rect(battle.units[_selected].pos)
	if not visible.intersects(cell):
		_action_menu.hide()
		return
	var panel_size := _action_menu.get_combined_minimum_size()
	var right := cell.end.x + 8.0
	var left := cell.position.x - panel_size.x - 8.0
	var lesson := battle.lesson()
	var aim: Dictionary = battle.units.get(lesson.get("target", ""), {})
	var aim_on_right: bool = not aim.is_empty() and aim.pos.x > battle.units[_selected].pos.x
	var x := left if right + panel_size.x > visible.end.x or (aim_on_right and left >= visible.position.x) else right
	var y := cell.get_center().y - panel_size.y * 0.5
	_action_menu.size = panel_size
	_action_menu.position = Vector2(x, y).clamp(visible.position, (visible.end - panel_size).max(visible.position))
	_action_menu.show()


func _show_forecast(actor: Dictionary) -> void:
	var aimed := _aimed_target()
	if aimed.is_empty():
		var candidates := _legal_targets()
		if not candidates.is_empty() and _mode in ["attack", "joint"]:
			_orders.add_child(Look.label("Bersagli colpibili", 15, Board.ATTACK_TARGET, true))
			for id: String in candidates:
				var foe: Dictionary = battle.units[id]
				var button := Look.button("%s  ·  %d PS" % [foe.name, foe.hp], _select_target.bind(id))
				button.custom_minimum_size.y = 34.0
				button.alignment = HORIZONTAL_ALIGNMENT_LEFT
				_orders.add_child(button)
		elif candidates.size() > 1:
			var pick := OptionButton.new()
			pick.add_item("Bersaglio")
			pick.set_item_disabled(0, true)
			for id: String in candidates:
				pick.add_item(battle.units[id].name)
			pick.item_selected.connect(func(index: int) -> void: _select_target(candidates[index - 1]))
			_orders.add_child(pick)
		return
	var target: Dictionary = battle.units[aimed]
	var preview := target
	if _mode == "transform" or (_mode == "skill" and data_ability(actor.id).effect == "transform"):
		preview = actor.duplicate()
		preview.transformed = true
		preview.rank = actor.form_rank
		preview.name = Battle.next_form_name(actor)
	var heading := HBoxContainer.new()
	var photo := Look.background(Art.unit_portrait(preview))
	photo.custom_minimum_size = Vector2(48, 48)
	photo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(photo)
	var report := VBoxContainer.new()
	report.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(report)
	if _mode in ["attack", "joint"]:
		report.add_child(Look.paragraph("%s · %d PS" % [target.name, target.hp], 22 if portrait_layout else 18, Look.PAPER))
	report.add_child(Look.paragraph(_forecast_text(actor, target), 17 if portrait_layout else 14, Look.GOLD))
	_orders.add_child(heading)


func _select_target(id: String) -> void:
	if not _legal_targets().has(id):
		return
	_target = id
	_board.cursor = battle.units[id].pos
	if _lesson.is_empty() or _lesson.target != id:
		_board.reveal([battle.units[_selected].pos, _board.cursor])
		_board.grab_focus()
	_message = ""
	_refresh(false)


func _forecast_text(actor: Dictionary, target: Dictionary) -> String:
	match _mode:
		"attack", "joint":
			var hit := battle.forecast(actor, target)
			if hit.is_empty():
				return "Fuori portata"
			var report := "%s danni × %s · %s%% colpisce · %s%% critico" % [
				hit.damage, hit.strikes, hit.hit, hit.crit]
			if _mode == "joint":
				var joint := battle.joint_forecast(actor, target)
				if joint.is_empty():
					return "Attacco congiunto non disponibile."
				report = "%s: %s danni (%s%%)\n%s: %s danni (%s%%)\n2 PM a testa" % [
					actor.name, joint.first.damage, joint.first.hit, joint.partner_name, joint.second.damage, joint.second.hit]
				hit.counter = joint.counter
			if hit.counter.is_empty():
				report += "\nNessun contrattacco"
			elif _mode == "joint":
				report += "\nUn contrattacco: %s danni (%s%%)" % [hit.counter.damage, hit.counter.hit]
			else:
				report += "\nRisposta: %s × %s (%s%%)" % [hit.counter.damage, hit.counter.strikes, hit.counter.hit]
			if int(hit.resonance) > 0:
				report += "\nRisonanza · +%d danni già inclusi" % int(hit.resonance)
			var candidates: Array[Dictionary] = [target]
			if not hit.counter.is_empty():
				candidates.append(actor)
			for unit: Dictionary in candidates:
				var returning := _revival_text(unit)
				if not returning.is_empty():
					report += "\n" + returning
			return report
		"skill":
			var skill := data_ability(actor.id)
			if skill.effect == "transform":
				return _form_report(actor, int(skill.mana), int(skill.power))
			if skill.effect in ["fire", "frost"]:
				var power := int(skill.power) + battle.resonance_bonus(actor)
				var status := "bruciatura" if skill.effect == "fire" else "immobilità"
				var lesson := "%d danni e %s · Raggio %d" % [power, status, int(skill.radius)]
				var bonus := power - int(skill.power)
				if bonus > 0:
					lesson += "\nRisonanza · +%d danni già inclusi" % bonus
				return "%s → %s\n%d PM · %s" % [skill.name, target.name, int(skill.mana), lesson]
			return "%s → %s\n%s PM · %s" % [skill.name, target.name, int(skill.mana), _effect_line(skill, target)]
		"transform": return _form_report(actor, 3, 4)
		"banish":
			var report := "%s · 2 PM e un’azione" % target.name
			if Tactics.friendly(actor.side, target.side):
				report += "\n+2 FOR e +2 DIF fino a fine battaglia"
				var restore := mini(8, actor.max_hp - actor.hp)
				if restore > 0:
					report += " · +%d PS" % restore
			elif battle.pending_revives.has(target.id):
				report += "\nAnnulla il ritorno previsto al turno %d" % int(battle.pending_revives[target.id])
			else:
				report += "\nQuesto spirito non potrà più risorgere"
			return report
		"item": return "Pozione · recupera %s PS" % mini(15, actor.max_hp - actor.hp)
		"sever":
			return "Libera gli immobilizzati e ferma la tempesta di Y.O.R.U.\nApre a Yoko un varco senza gelo" \
				if battle.scenario.seals.has("thaw") else "Libera gli immobilizzati e ferma la tempesta di ghiaccio"
		"seal": return "Yoko spezza il nucleo di %s." % battle.units[battle.scenario.boss].name
	return ""


func _revival_text(unit: Dictionary) -> String:
	var ghost := battle.revival_candidate(unit)
	if ghost.is_empty():
		return ""
	var delay := battle.revival_turns(unit)
	var when := "al prossimo turno" if delay == 1 else "fra %d turni" % delay
	return "Se cade %s, %s può tornare %s" % [unit.name, ghost.name, when]


func _form_report(actor: Dictionary, mana: int, power: int) -> String:
	return "%s\n%s PM e un’azione · +%s FOR · +2 DIF\nPS  %s/%s → %s/%s" % [
		Battle.next_form_name(actor), mana, power, actor.hp, actor.max_hp, int(actor.hp) + 8, int(actor.max_hp) + 8]


func _effect_line(skill: Dictionary, target: Dictionary) -> String:
	match skill.effect:
		"guard": return "+4 difesa · %s fasi" % int(skill.duration)
		"heal": return "+%s PS" % mini(skill.power, target.max_hp - target.hp)
	return ""


func _toggle_threat() -> void:
	if _presenting:
		_threat_button.set_pressed_no_signal(_threat)
		return
	_threat = not _threat
	_board.hostile_area = _threat_area() if _threat else {}
	_board.queue_redraw()


func _threat_area() -> Dictionary:
	return battle.enemy_area(Tactics.occupied(battle.units))


func _schedule_ai() -> void:
	if _ai_pending or _presenting or _show_log or battle.phase == "P" or battle.outcome != "playing" or not battle.dialogue().is_empty():
		return
	_ai_pending = true
	get_tree().create_timer(0.06 if reduced_motion else 0.22).timeout.connect(_ai_step)


func _ai_step() -> void:
	_ai_pending = false
	if _presenting or _show_log or battle.phase == "P" or battle.outcome != "playing" or not battle.dialogue().is_empty():
		return
	_commit(Commander.choose(battle))


func _dialogue_advance(choice := -1) -> void:
	if not _show_log:
		_commit(Battle.command("advance") if choice < 0 else Battle.command("choose", "", "", Vector2i.ZERO, choice))


func _clear_modal() -> void:
	if _modal != null:
		remove_child(_modal)
		_modal.queue_free()
		_modal = null
		_battle_layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED


func _refresh_modal() -> void:
	if _show_log:
		return
	var page := battle.dialogue()
	var key: String = battle.outcome if page.is_empty() else "%s-%s" % [page.id, page.line]
	if key == _dialogue_key:
		return
	_dialogue_key = key
	_clear_modal()
	if not page.is_empty():
		_show_dialogue(page)
	elif battle.outcome != "playing":
		_show_outcome()
	else:
		_board.grab_focus()


func _modal_panel(bottom := false) -> VBoxContainer:
	_battle_layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_modal = Control.new()
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	Look.full(self, _modal)
	Look.full(_modal, Look.overlay(Color("#04101670")))
	_action_menu.hide()
	_lesson_tip.clear()
	var width := PanelContainer.new()
	width.custom_minimum_size.x = 600 if portrait_layout else 640
	width.add_theme_stylebox_override("panel", Look.box(Color("#13252dfb"), Color("#a48a56"), 25, 4))
	if bottom:
		var margin := Look.margin(16, 20) if portrait_layout else Look.margin(70, 38)
		Look.full(_modal, margin)
		var anchor := VBoxContainer.new()
		margin.add_child(anchor)
		anchor.add_child(Look.spacer())
		anchor.add_child(width)
	else:
		var center := CenterContainer.new()
		Look.full(_modal, center)
		center.add_child(width)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 520 if portrait_layout else 560
	content.add_theme_constant_override("separation", 12)
	width.add_child(content)
	return content


func _show_dialogue(page: Dictionary) -> void:
	var content := _modal_panel(true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	content.add_child(row)
	var scene: Variant = page.get("scene", {})
	if scene is String:
		scene = {"from": "Yoko", "to": "Dakki"}
	var has_scene: bool = scene is Dictionary and scene.has_all(["from", "to"])
	var portrait := Art.scene_portrait(scene.to) if has_scene else Art.portrait(page.speaker)
	if portrait != null:
		var photo := Look.background(portrait)
		photo.custom_minimum_size = Vector2.ONE * (150 if has_scene else 124)
		row.add_child(photo)
		if has_scene and not reduced_motion:
			var first := Look.background(Art.scene_portrait(scene.from))
			Look.full(photo, first)
			first.create_tween().tween_property(first, "modulate:a", 0.0, 0.85)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	if has_scene:
		text.add_child(Look.label(scene.get("title", "%s → %s" % [scene.from, scene.to]), 16, Look.GOLD))
	text.add_child(Look.label(page.speaker, 24, Look.GOLD, true))
	text.add_child(Look.paragraph(page.text, 22))
	var options := HBoxContainer.new()
	content.add_child(options)
	options.add_child(Look.button("Backlog", _open_backlog))
	if battle.scenario.number < Campaign.CHAPTER_COUNT:
		options.add_child(Look.button("Salta capitolo", _confirm_skip))
	options.add_child(Look.spacer(true))
	if page.choices.is_empty():
		var next_button := Look.button("Continua" if _pad_device >= 0 else "Continua  →", _dialogue_advance, true)
		Pad.button_icon(next_button, JOY_BUTTON_A, _pad_device)
		options.add_child(next_button)
		next_button.grab_focus()
	else:
		var choices: BoxContainer = options
		if portrait_layout:
			choices = VBoxContainer.new()
			content.add_child(choices)
		for i in range(page.choices.size()):
			var button := Look.button(page.choices[i].label, _dialogue_advance.bind(i))
			choices.add_child(button)
			if i == 0:
				button.grab_focus()


func _show_outcome() -> void:
	var content := _modal_panel()
	var won := battle.outcome == "victory"
	content.add_child(Look.label("Vittoria" if won else "Sconfitta", 38, Look.GOLD if won else Look.CORAL, true))
	if won and battle.scenario.number == 10:
		content.add_child(Look.paragraph("Le lanterne si spengono. L’alba ritorna.", 21))
	else:
		content.add_child(Look.paragraph("Turno %s · %s" % [battle.turn, battle.scenario.title], 19))
	var options: BoxContainer = VBoxContainer.new() if portrait_layout else HBoxContainer.new()
	content.add_child(options)
	options.add_child(Look.button("Backlog", _open_backlog))
	options.add_child(Look.button("Menu principale", func() -> void: return_requested.emit()))
	if not portrait_layout:
		options.add_child(Look.spacer(true))
	if won and battle.scenario.number < Campaign.CHAPTER_COUNT:
		if standalone:
			options.add_child(Look.button("Rigioca", func() -> void: retry_requested.emit()))
		var next := Look.button("Prossimo capitolo  →", func() -> void:
			if standalone:
				skip_requested.emit()
			else:
				next_requested.emit(), true)
		options.add_child(next)
		next.grab_focus()
	else:
		if battle.scenario.number < Campaign.CHAPTER_COUNT:
			options.add_child(Look.button("Salta capitolo", _confirm_skip))
		var retry := Look.button("Rigioca", func() -> void: retry_requested.emit(), true)
		options.add_child(retry)
		retry.grab_focus()


func _open_log() -> void:
	if _presenting or _modal != null:
		return
	var entries := _log_view("Cronaca")
	for entry: Dictionary in battle.events.slice(-40):
		if entry.type != "move_north":
			entries.add_child(Look.paragraph(entry.text, 15))


func _open_backlog() -> void:
	if _presenting or _show_log:
		return
	_clear_modal()
	var entries := _log_view("Backlog")
	var pages := earlier_dialogue.duplicate()
	for page: Dictionary in battle.dialogue_history():
		page["chapter"] = int(battle.scenario.number)
		pages.append(page)
	if pages.is_empty():
		entries.add_child(Look.paragraph("Nessun dialogo letto in questa partita.", 16, Look.MUTED))
	var last_chapter := 0
	for page: Dictionary in pages:
		var chapter := int(page.chapter)
		if chapter != last_chapter:
			entries.add_child(Look.label("Capitolo %02d" % chapter, 18, Look.GOLD))
			last_chapter = chapter
		var exchange := VBoxContainer.new()
		exchange.add_theme_constant_override("separation", 2)
		entries.add_child(exchange)
		exchange.add_child(Look.label(page.speaker, 15, Look.BLUE, true))
		exchange.add_child(Look.paragraph(page.text, 16))
		if page.has("choice"):
			exchange.add_child(Look.paragraph("Hai scelto · %s" % page.choice, 15, Look.GOLD))


func _log_view(title: String) -> VBoxContainer:
	_show_log = true
	var content := _modal_panel()
	content.add_child(Look.label(title, 30, Look.GOLD, true))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(525 if portrait_layout else 575, 310)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var entries := VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(entries)
	var close := Look.button("Chiudi", _close_log)
	content.add_child(close)
	close.grab_focus()
	scroll.set_deferred("scroll_vertical", 1000000)
	return entries


func _close_log() -> void:
	_show_log = false
	_clear_modal()
	_detail_signature = ""
	_guide_key = ""
	_dialogue_key = ""
	_refresh(false)


func _confirm_return() -> void:
	if _presenting or _modal != null:
		return
	_show_log = true
	var content := _modal_panel()
	content.add_child(Look.label("Menu di battaglia", 28, Look.GOLD, true))
	content.add_child(Look.saturation_control(field_saturation, _set_field_saturation))
	content.add_child(HSeparator.new())
	if portrait_layout:
		var saves := HBoxContainer.new()
		content.add_child(saves)
		saves.add_child(Look.button("Cronaca", func() -> void:
			_close_log()
			_open_log()))
		saves.add_child(Look.button("Backlog", func() -> void:
			_close_log()
			_open_backlog()))
		saves.add_child(Look.button("Salva", func() -> void:
			_close_log()
			_save_position()))
	var options: BoxContainer = VBoxContainer.new() if portrait_layout else HBoxContainer.new()
	content.add_child(options)
	var stay := Look.button("Resta qui", _close_log)
	options.add_child(stay)
	stay.grab_focus()
	if battle.scenario.number < Campaign.CHAPTER_COUNT:
		options.add_child(Look.button("Salta capitolo", _confirm_skip))
	if not portrait_layout:
		options.add_child(Look.spacer(true))
	options.add_child(Look.button("Torna al menu", func() -> void: return_requested.emit()))
	options.add_child(Look.button("Salva ed esci", func() -> void: saved.emit(true), true))


func _confirm_skip() -> void:
	if _presenting or battle.scenario.number >= Campaign.CHAPTER_COUNT:
		return
	_clear_modal()
	_show_log = true
	var content := _modal_panel()
	content.add_child(Look.label("Salta capitolo", 28, Look.GOLD, true))
	content.add_child(Look.paragraph("Aprirai il capitolo successivo alla stessa difficoltà.", 18))
	var options := HBoxContainer.new()
	content.add_child(options)
	var cancel := Look.button("Annulla", _close_log)
	options.add_child(cancel)
	options.add_child(Look.spacer(true))
	options.add_child(Look.button("Passa al prossimo capitolo", func() -> void: skip_requested.emit(), true))
	cancel.grab_focus()


func _set_field_saturation(percent: float) -> void:
	field_saturation = percent
	_board.set_field_saturation(percent / 100.0)
	field_saturation_changed.emit(percent)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton and event.pressed) or _presenting:
		return
	if event.is_action_pressed("ui_cancel"):
		if _show_log:
			_close_log()
		elif _controllable():
			if _toolbar_has_focus():
				_board.grab_focus()
			else:
				_cancel_order()
		else:
			return
	elif _controllable():
		if event.is_action_pressed("battle_cycle"):
			_cycle_pad_cell()
		elif event.is_action_pressed("battle_end_phase"):
			_end_turn()
		elif event.is_action_pressed("battle_menu"):
			_confirm_return()
		elif event.is_action_pressed("battle_toolbar"):
			if _toolbar_has_focus():
				_board.grab_focus()
			else:
				_threat_button.grab_focus()
		elif event.is_action_pressed("battle_zoom_in") or event.is_action_pressed("battle_zoom_out"):
			_board.zoom_with_pad(1.17 if event.is_action_pressed("battle_zoom_in") else 1.0 / 1.17)
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _toolbar_has_focus() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused != null and _toolbar.is_ancestor_of(focused)


func _cycle_pad_cell() -> void:
	var ids: Array[String] = []
	if not _mode.is_empty():
		if _pad_attack_mode():
			_step_attack_target(1)
			return
		ids = _legal_targets()
		if not ids.is_empty():
			_select_target(ids[(ids.find(_target) + 1) % ids.size()])
		return
	for id: String in battle.units:
		if battle.units[id].side == "P" and battle.can_act(id):
			ids.append(id)
	if not ids.is_empty():
		var current: String = _unit_at(_board.cursor).get("id", "")
		_menu_requested = false
		_refresh(false)
		_board.grab_focus()
		_board.focus_cell(battle.units[ids[(ids.find(current) + 1) % ids.size()]].pos)


func _unhandled_key_input(event: InputEvent) -> void:
	if _presenting or not event.pressed or event.echo:
		return
	if _show_log:
		if event.keycode == KEY_ESCAPE:
			_close_log()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_B:
		_open_backlog()
	elif not battle.dialogue().is_empty() and event.keycode == KEY_SPACE and battle.dialogue().choices.is_empty():
		_dialogue_advance()
	elif _controllable() and event.keycode == KEY_ESCAPE and (not _mode.is_empty() or not _inspect.is_empty()):
		_cancel_order()
	elif _controllable() and event.keycode == KEY_E:
		_end_turn()
	elif _controllable() and event.keycode == KEY_HOME:
		_overview.set_pressed_no_signal(not _overview.button_pressed)
		_toggle_overview()
	elif _controllable() and event.keycode == KEY_ESCAPE:
		_confirm_return()
	else:
		return
	get_viewport().set_input_as_handled()
