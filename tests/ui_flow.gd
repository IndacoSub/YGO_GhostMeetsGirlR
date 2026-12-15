extends SceneTree

const Prologue = preload("res://scripts/ui/prologue.gd")
const BattleScreen = preload("res://scripts/ui/battle_screen.gd")
const Cue = preload("res://scripts/ui/lesson_cue.gd")
const Art = preload("res://scripts/ui/battle_art.gd")
const Campaign = preload("res://scripts/core/campaign.gd")
const Tactics = preload("res://scripts/core/tactics.gd")
const FieldArt = preload("res://scripts/ui/field_art.gd")
const FieldSurface = preload("res://scripts/ui/field_surface.gd")
const Look = preload("res://scripts/ui/palette.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_exercise")


func _check(predicate: bool, description: String) -> void:
	if not predicate:
		failures += 1
		printerr(description)


func _button(root_node: Node, title: String) -> Button:
	if root_node is Button and root_node.text.begins_with(title):
		return root_node
	for child: Node in root_node.get_children():
		var result := _button(child, title)
		if result != null:
			return result
	return null


func _click(scene: Node, title: String) -> void:
	var button := _button(scene, title)
	_check(button != null and not button.disabled, "Pulsante non disponibile: " + title)
	if button != null and not button.disabled:
		button.pressed.emit()


func _exercise() -> void:
	var application := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(application)
	await process_frame
	var symbols := "←→↓−○□◇⌜"
	for font: Font in [Look.SANS, Look.SERIF]:
		for index in symbols.length():
			var code := symbols.unicode_at(index)
			_check(font.has_char(code), "Simbolo assente nei font inclusi: %s" % char(code))
	_check(_button(application, "Nuova campagna") == null, "L’avviso deve precedere il menu iniziale.")
	_click(application, "Entra")
	_click(application, "Crediti e avvertenze")
	_click(application, "Torna al menu")
	_click(application, "Nuova campagna")
	var prologue: Prologue = application._screen
	_check(prologue is Prologue, "Nuova campagna non apre il racconto.")
	_check(application._campaign.battle == null, "Il prologo ha creato una battaglia.")
	var cast_sizes: Array[int] = []
	for index in range(prologue.pages.size() - 1):
		_click(prologue, "Avanti")
		_check(prologue.page_index == index + 1, "La tavola non avanza.")
		if prologue._cast.visible:
			cast_sizes.append(prologue._cast.get_child_count())
	_check(cast_sizes == [2, 4] and not prologue._cast.visible,
		"Il prologo deve mostrare i due Mayakashi e i quattro Shiranui nelle rispettive tavole.")
	_click(prologue, "←  Indietro")
	_check(prologue.page_index == prologue.pages.size() - 2, "La tavola precedente non è accessibile.")
	_click(prologue, "Avanti")
	_click(prologue, "Al santuario")
	_click(application, "Normale")
	var screen: BattleScreen = application._screen
	_check(screen.battle.scenario.number == 1, "La nuova partita non comincia dal capitolo I.")
	var page := screen.battle.dialogue()
	_click(screen._modal, "Backlog")
	screen._dialogue_advance()
	_check(screen._show_log and screen.battle.dialogue() == page, "Il backlog ha avanzato il dialogo sottostante.")
	_click(screen._modal, "Chiudi")
	_check(not screen._show_log and screen.battle.dialogue() == page and _button(screen._modal, "Continua") != null,
		"La chiusura del backlog non ripristina la battuta attiva.")
	for entry in range(5):
		_click(screen, "Continua")
	_check(screen.battle.dialogue().is_empty(), "Il dialogo introduttivo non si chiude.")
	_check(screen._board.guided_cell == screen.battle.units.smith.pos and screen._board._guide_glow.visible,
		"Il tutorial non evidenzia Smith.")
	_check(not screen._board.show_impassable, "Il tratteggio non deve comparire prima di scegliere un’unità.")
	screen._cell_clicked(screen.battle.units.founder.pos)
	_check(screen._selected == "founder" and screen._lesson_phase == Cue.Phase.ACTOR and not screen._action_menu.visible,
		"La guida impedisce di ispezionare un altro alleato.")
	await process_frame
	await process_frame
	var camera := Rect2(Vector2.ZERO, screen._board.size)
	for id: String in ["tengu", "gasha"]:
		var castle_guard: Dictionary = screen.battle.units[id]
		var sprite: Sprite2D = screen._board._units.get(id)
		_check(camera.encloses(screen._board.cell_rect(castle_guard.pos)) and sprite != null and sprite.visible,
			"Lo sprite di %s deve essere interamente visibile all’inizio della guida." % castle_guard.name)
		for facing in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP]:
			var texture: AtlasTexture = Art.unit_texture(castle_guard, facing)
			var frame := texture.atlas.get_image().get_region(Rect2i(texture.region))
			var ink := frame.get_used_rect()
			_check(ink.has_area() and Rect2i(Vector2i.ZERO, frame.get_size()).grow(-6).encloses(ink),
				"Sagoma senza margine nel foglio di %s, direzione %s." % [castle_guard.name, facing])
	screen._board._zoom = 4.0
	screen._board._update_view()
	var outside := false
	for id: String in screen.battle.units:
		var cell := screen._board.cell_rect(screen.battle.units[id].pos)
		if not camera.encloses(cell):
			outside = true
			_check(screen._board._units[id].visible, "La camera nasconde l’intero sprite al bordo.")
	_check(outside, "Il test della camera non raggiunge il bordo.")
	var target_cell := Vector2i(1, 1)
	var framing: Array[Vector2i] = [target_cell]
	screen._board.reveal(framing)
	_check(is_equal_approx(screen._board._zoom, 4.0) and camera.encloses(screen._board.cell_rect(target_cell)),
		"La camera deve spostarsi verso una casella fuori vista senza cambiare zoom.")
	screen._frame_battle()
	var smith_cell := screen._board.cell_rect(screen.battle.units.smith.pos)
	await process_frame
	_check(screen._selected == "founder" and not screen._action_menu.visible
		and not screen._board.reachable.is_empty() and not screen._board.attack_area.is_empty(),
		"L’ispezione di un altro alleato deve mostrare le portate prima delle azioni.")
	_check(screen._board._field._shader.get_shader_parameter("show_impassable") == true,
		"Il tratteggio deve apparire durante la scelta del movimento.")
	var tactical: Image = screen._board._field._tactics
	var blue: Vector2i = screen._board.reachable.keys().front()
	_check(roundi(tactical.get_pixelv(blue).r * 255.0) == 1, "Lo shader perde la portata di movimento.")
	var red := 0
	for cell: Vector2i in screen._board.attack_area:
		if not screen._board.reachable.has(cell) and roundi(tactical.get_pixelv(cell).r * 255.0) == 2:
			red += 1
	_check(red > 0, "Lo shader perde la portata d’attacco.")
	screen._cell_clicked(screen.battle.units.smith.pos)
	_check(screen._lesson_phase == Cue.Phase.MENU and screen._action_menu.visible
		and screen._action_menu.get_parent() == screen._board,
		"La guida da fermo deve aprire le azioni al primo clic.")
	_check(screen._board.cell_rect(screen.battle.units.smith.pos).is_equal_approx(smith_cell),
		"L’interfaccia ha spostato la casella al primo clic.")
	_check(screen._board._field._shader.get_shader_parameter("show_impassable") == false,
		"Il menu azioni deve nascondere il tratteggio degli ostacoli.")
	var barrier := _button(screen._action_menu, "Barriera spirituale")
	_check(barrier != null and screen._guided_button == barrier, "L’azione accanto a Smith non è evidenziata.")
	_check(screen._board.get_rect().size.x > 0 and Rect2(Vector2.ZERO, screen._board.size).encloses(screen._action_menu.get_rect()),
		"Il menu azioni fuoriesce dal campo.")
	_click(screen._action_menu, "Barriera spirituale")
	_check(not screen._action_menu.visible and screen._board.guided_cell == screen.battle.units.founder.pos,
		"La guida non passa da Barriera al Fondatore.")
	screen._cell_clicked(Vector2i(0, 0))
	_check(screen._target.is_empty(), "La guida accetta una casella vuota come bersaglio.")
	await process_frame
	var founder_cell := screen._board.cell_rect(screen.battle.units.founder.pos)
	screen._cell_clicked(screen.battle.units.founder.pos)
	await process_frame
	_check(screen._lesson_phase == Cue.Phase.CONFIRM and screen._board._guide_glow.visible
		and screen._board.guided_cell == screen.battle.units.founder.pos and screen._lesson_tip.visible,
		"La conferma non è evidenziata sul Fondatore.")
	_check(not screen.battle.units.founder.status.has("guard") and _button(screen._orders, "Conferma") == null,
		"La prima selezione non deve applicare la barriera né mostrare un pulsante di conferma.")
	_check(screen._board.cell_rect(screen.battle.units.founder.pos).is_equal_approx(founder_cell),
		"L’anteprima ha spostato la casella del bersaglio.")
	screen._cell_clicked(Vector2i(0, 0))
	_check(screen._lesson_phase == Cue.Phase.CONFIRM and not screen.battle.units.founder.status.has("guard"),
		"La guida consente di confermare su una casella sbagliata.")
	screen._cell_clicked(screen.battle.units.founder.pos)
	_check(screen.battle.units.founder.status.has("guard") and screen.battle.lesson_index == 1,
		"La conferma del bersaglio non ha attivato la barriera.")
	_click(screen, "Salva")
	_check(FileAccess.file_exists("user://campaign.json"), "Il bottone Salva non ha scritto la partita.")
	_click(screen, "Menu")
	_click(screen, "Torna al menu")
	_click(application, "Continua")
	screen = application._screen
	_check(screen.battle.units.founder.status.has("guard") and screen.battle.lesson_index == 1,
		"Continua non ripristina la battaglia.")
	screen._cell_clicked(screen.battle.units.founder.pos)
	var destination := Vector2i(6, 13)
	_check(screen._lesson_phase == Cue.Phase.DESTINATION and screen._board.guided_cell == destination,
		"La guida non illumina la destinazione.")
	screen._cell_clicked(destination)
	_check(screen._lesson_phase == Cue.Phase.MENU and screen.battle.units.founder.pos == destination,
		"Dopo il movimento non si apre la guida all’attacco.")
	_check(screen._board._facings.get("founder") == Vector2i.UP, "Dopo il passo verso nord lo sprite non si gira.")
	_click(screen._action_menu, "Annulla movimento")
	_check(screen.battle.units.founder.pos == Vector2i(6, 14) and screen._lesson_phase == Cue.Phase.DESTINATION
		and not screen.battle.units.founder.moved, "Annulla movimento non ripristina la casella e il passo della guida.")
	screen._cell_clicked(destination)
	_click(screen._action_menu, "Attacca")
	var enemy: Dictionary = screen.battle.units.wraith
	var enemy_hp: int = enemy.hp
	screen._cell_clicked(enemy.pos)
	screen._cell_clicked(enemy.pos)
	var strikes := screen.battle.strikes
	_check(strikes.size() == 2, "Lo scontro non registra attacco e risposta.")
	if strikes.size() == 2:
		_check(strikes[0].defender.hp == enemy_hp and strikes[0].remaining_hp == enemy.hp
			and strikes[0].damage == enemy_hp - enemy.hp and strikes[1].attacker.id == enemy.id,
			"I dati della scena di scontro non corrispondono alla risoluzione.")
	_check(screen._board._facings.get("founder") == Vector2i.UP and screen._board._facings.get("wraith") == Vector2i.DOWN,
		"I due combattenti sulla mappa non si fronteggiano.")
	_check(screen._lesson_phase == Cue.Phase.NONE and not screen._board._guide_glow.visible
		and not screen._guide_count.visible and screen._feed.text.begins_with("Ora decidi tu.")
		and screen.battle.phase == "P" and not screen._pass.disabled,
		"Dopo il primo attacco la guida deve lasciare la squadra e Fine fase al giocatore.")
	_check(Art.duel_flip(screen.battle.units.spirit, true) and not Art.duel_flip(screen.battle.units.spirit, false),
		"Il ritratto di Spiritmaster non si volta verso l’avversario.")
	var smith: Dictionary = screen.battle.units.smith
	screen._cell_clicked(screen.battle.units.spirit.pos)
	screen._cell_clicked(screen.battle.units.spirit.pos)
	_click(screen._action_menu, "Attendi")
	_check(screen.battle.units.spirit.acted and screen._mode.is_empty() and screen.battle.phase == "P",
		"Attendi apre una conferma o cede la fase.")
	var spirit_position: Vector2i = screen.battle.units.spirit.pos
	screen._cell_clicked(spirit_position)
	_check(screen._selected.is_empty() and screen._board.reachable.is_empty(),
		"L’unità che ha atteso ha ancora caselle di movimento.")
	screen._cell_clicked(screen.battle.units.solitaire.pos)
	_check(screen._selected == "solitaire" and not screen._board.reachable.is_empty()
		and not screen._action_menu.visible and smith.acted,
		"Attendi impedisce di muovere un altro alleato.")
	_test_pad_aim(application, screen)
	_test_field()
	_test_field_controls(application)
	_test_escort_display(application)
	_test_awakened_cell(application)
	_test_skip_and_pad(application)
	application.queue_free()
	await process_frame
	await process_frame
	print("Flusso UI: %s errori." % failures)
	quit(1 if failures else 0)


func _test_pad_aim(application: Control, screen: BattleScreen) -> void:
	screen._cell_clicked(Vector2i(5, 13))
	_click(screen._action_menu, "Attacca")
	var history := screen.battle.history.size()
	var motion := InputEventMouseMotion.new()
	for id in ["wraith", "spider"]:
		motion.position = screen._board.cell_rect(screen.battle.units[id].pos).get_center()
		screen._board._gui_input(motion)
		_check(screen._board.attack_preview == id and screen._target.is_empty()
			and screen.battle.history.size() == history, "Il mouse deve spostare la mira prima del clic.")
	var accept := InputEventJoypadButton.new()
	accept.device = 1
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	application._input(accept)
	var first := screen._board.attack_preview
	_check(first in ["wraith", "spider"] and screen._target.is_empty(),
		"Con il pad, Attacca deve inquadrare subito un bersaglio prima della conferma.")
	screen._board._step_pad(Vector2i.RIGHT)
	var next := screen._board.attack_preview
	_check(next in ["wraith", "spider"] and next != first
		and screen._guide.text.contains(screen.battle.units[next].name)
		and screen.battle.history.size() == history,
		"La croce deve cambiare mirino e anteprima senza attaccare.")
	screen._board._gui_input(accept)
	_check(screen._target == next and screen.battle.history.size() == history,
		"Il primo A deve selezionare il bersaglio evidenziato.")
	screen._board._step_pad(Vector2i.LEFT)
	_check(screen._board.attack_preview == first and screen._target.is_empty(),
		"Cambiare bersaglio deve richiedere una nuova conferma.")
	screen._board._gui_input(accept)
	screen._board._gui_input(accept)
	_check(screen.battle.history.size() == history + 1 and screen.battle.history[-1].target == first,
		"La conferma deve colpire il bersaglio col nome evidenziato.")
	var mouse := InputEventMouseButton.new()
	mouse.pressed = true
	mouse.button_index = MOUSE_BUTTON_LEFT
	application._input(mouse)


func _test_field() -> void:
	var field := FieldSurface.new()
	root.add_child(field)
	var weather := {}
	for chapter in range(1, Campaign.CHAPTER_COUNT + 1):
		var data := Campaign.load_chapter(chapter)
		field.configure(data, false, true)
		weather[FieldArt.region(chapter).weather] = true
		var materials := {}
		for y in range(data.rows.size()):
			for x in range(data.rows[y].length()):
				var pixel := field._layout.get_pixel(x, y)
				var surface := roundi(pixel.g * 255.0)
				materials[roundi(pixel.r * 255.0)] = true
				_check((surface == FieldArt.Surface.WATER) == (data.rows[y][x] == "W"),
					"L’acqua visiva deve coincidere con il terreno della battaglia.")
				_check((pixel.b > 0.0) == (data.terrain[data.rows[y][x]].cost == 0), "Il segnale invalicabile deve seguire il costo del terreno.")
				if surface == FieldArt.Surface.BRIDGE:
					_check(data.rows[y][x] == "R", "Un ponte deve seguire un passaggio reale.")
		_check(materials.size() >= 4, "Materiali insufficienti nel capitolo %s." % chapter)
	_check(weather.size() == Campaign.CHAPTER_COUNT, "Ogni capitolo richiede la propria atmosfera.")
	field.configure(Campaign.load_chapter(4), false, true)
	_check(field.terrain_name(Vector2i(9, 7), "R", "Passaggio") == "Ponte", "Il ponte di Mizunose non è riconosciuto.")
	var frosted := Vector2i(3, 5)
	field.set_state({frosted: true}, {}, {frosted: true}, false)
	var marked := field._tactics.get_pixelv(frosted)
	_check(roundi(marked.r * 255.0) == 1 and roundi(marked.g * 255.0) == 1,
		"Una portata non deve cancellare il gelo attivo.")
	field.queue_free()


func _test_field_controls(application: Control) -> void:
	application._campaign.start(4, "normal", true)
	application._show_battle()
	var screen: BattleScreen = application._screen
	while not screen.battle.dialogue().is_empty():
		screen._dialogue_advance(-1 if screen.battle.dialogue().choices.is_empty() else 0)
	var hero: Dictionary = screen.battle.units.squire
	screen._cell_clicked(hero.pos)
	screen._cell_clicked(hero.pos)
	_check(screen.battle.targets(hero.id, "attack").is_empty(), "Il test di portata deve iniziare senza bersagli.")
	_click(screen._action_menu, "Attacca")
	_check(screen._mode == "attack" and screen._board.reachable.is_empty() and not screen._board.attack_area.is_empty(),
		"Attacca deve mostrare la portata dalla casella attuale anche senza nemici a bersaglio.")
	_check(not screen._board.show_impassable, "Il tratteggio non deve coprire la portata di Attacca.")
	var weapon: Dictionary = screen.battle.scenario.weapons[hero.weapon]
	for cell: Vector2i in screen._board.attack_area:
		_check(Tactics.in_range(screen.battle.scenario, hero.pos, cell, weapon.min_range, weapon.max_range),
			"La vista Attacca include una casella fuori portata.")
	_click(screen, "Menu")
	var sliders := screen._modal.find_children("*", "HSlider", true, false)
	_check(sliders.size() == 1, "Il menu di battaglia non offre la saturazione.")
	if not sliders.is_empty():
		var slider := sliders[0] as HSlider
		slider.value = 35.0
		_check(application._field_saturation == 35.0
			and screen._board._field._shader.get_shader_parameter("field_saturation") == 0.35
			and screen._board._scenery_material.get_shader_parameter("field_saturation") == 0.35,
			"La saturazione deve aggiornare terreno, scenografia e preferenze.")
	_click(screen._modal, "Resta qui")
	var board: Control = screen._board
	board.input_locked = true
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = board.size * 0.5
	wheel.pressed = true
	for i in range(24):
		board._gui_input(wheel)
	_check(board._zoom == 8.0, "La rotella deve arrivare a 8× durante un movimento avversario.")
	var middle := wheel.duplicate() as InputEventMouseButton
	middle.button_index = MOUSE_BUTTON_MIDDLE
	board._gui_input(middle)
	var before: Vector2 = board._camera
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(70.0, 0.0)
	drag.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	board._gui_input(drag)
	_check(board._camera != before, "Il trascinamento deve spostare la camera mentre gli ordini sono sospesi.")
	var cursor: Vector2i = board.cursor
	var click := middle.duplicate() as InputEventMouseButton
	click.button_index = MOUSE_BUTTON_LEFT
	board._gui_input(click)
	_check(board.cursor == cursor, "Il clic di selezione deve restare bloccato durante il movimento.")


func _test_escort_display(application: Control) -> void:
	application._campaign.start(5, "normal", true)
	application._show_battle()
	var screen: BattleScreen = application._screen
	while not screen.battle.dialogue().is_empty():
		screen._dialogue_advance()
	_check(screen._board.escort_routes.size() == 5 and not screen._board.show_impassable,
		"La scorta deve mostrare i cinque tragitti senza il tratteggio degli ostacoli.")
	screen._cell_clicked(screen.battle.units.squire.pos)
	_check(screen._board.escort_routes.is_empty() and screen._board.show_impassable,
		"Scegliere un movimento deve mostrare solo le portate, la griglia e gli indicatori della casella.")
	screen._cancel_order()
	_check(screen._board.escort_routes.size() == 5 and not screen._board.show_impassable,
		"Annullare la scelta del movimento deve ripristinare i percorsi della scorta.")


func _test_awakened_cell(application: Control) -> void:
	application._campaign.start(10, "normal", true)
	application._show_battle()
	var screen: BattleScreen = application._screen
	while not screen.battle.dialogue().is_empty():
		screen._dialogue_advance()
	var boss: Dictionary = screen.battle.units.zero
	var yoko: Dictionary = screen.battle.units.yoko
	var echo: Dictionary = screen.battle.units.wraith
	yoko.pos = echo.pos + Vector2i.DOWN
	screen._cell_clicked(yoko.pos)
	screen._cell_clicked(yoko.pos)
	_click(screen._action_menu, "Attacca")
	_check(screen._board.aiming_attack and screen._board.targets.has(echo.id) and screen._board.targets.size() == 1,
		"Il mirino deve distinguere l’unico avversario che Yoko può colpire dalle caselle vuote.")
	var pending := screen.battle.history.size()
	_click(screen._orders, echo.name)
	_check(screen._target == echo.id and screen.battle.history.size() == pending,
		"La selezione dall’elenco deve mostrare l’anteprima e attendere la conferma.")
	screen._cancel_action()
	screen._board.cursor = boss.pos
	screen._cell_hovered(boss.pos)
	_check(screen._hover.text.begins_with("Absolute Zero · %s PS" % boss.hp), "Il boss deve apparire come Absolute Zero dall’inizio.")
	_check(application._current_track == "finale", "Manca la traccia di apertura.")
	screen.battle._damage(boss, 0)
	screen._refresh()
	_check(application._current_track == "finale", "La traccia cambia prima di un danno effettivo.")
	screen.battle._damage(yoko, 1)
	screen._refresh()
	_check(application._current_track == "finale_battle", "La musica non cambia al primo danno effettivo.")
	screen.battle._damage(boss, int(boss.hp) - int(screen.battle.scenario.phase_hp))
	screen._refresh()
	_check(screen.battle.dialogue().speaker == "Yoko" and screen._board._boss_before.name == "Absolute Zero"
		and not screen._hover.text.contains("Gelo") and application._current_track == "finale_battle",
		"Il dialogo prima del risveglio deve mantenere ritratto, campo e traccia di Absolute Zero.")
	screen._dialogue_advance()
	_check(screen.battle.dialogue().speaker == "Absolute Zero" and not screen._board._boss_before.is_empty(),
		"La seconda battuta deve precedere la rivelazione.")
	screen._dialogue_advance()
	_check(application._current_track == "finale_climax" and screen._board._boss_before.is_empty(),
		"La rivelazione di Y.O.R.U. deve cambiare musica e pedina.")
	_check(screen._hover.text.begins_with("Y.O.R.U. · %s PS" % boss.hp)
		and screen._hover.text.contains("Gelo: %d PS" % screen.battle.scenario.ice_damage),
		"Il cursore fermo sulla casella deve mostrare nome, PS e gelo dopo il risveglio.")


func _test_skip_and_pad(application: Control) -> void:
	application._campaign.start(3, "hard")
	application._show_battle()
	var screen: BattleScreen = application._screen
	var page := screen.battle.dialogue()
	_click(screen._modal, "Salta capitolo")
	_click(screen._modal, "Annulla")
	_check(screen.battle.dialogue() == page, "Annulla deve ripristinare il dialogo in corso.")
	_click(screen._modal, "Salta capitolo")
	_click(screen._modal, "Passa al prossimo capitolo")
	screen = application._screen
	_check(screen.battle.scenario.number == 4 and application._campaign.difficulty == "hard",
		"Salta capitolo deve passare alla missione successiva alla stessa difficoltà.")
	while not screen.battle.dialogue().is_empty():
		screen._dialogue_advance(-1 if screen.battle.dialogue().choices.is_empty() else 0)
	var accept := InputEventJoypadButton.new()
	accept.device = 1
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	application._input(accept)
	screen._board._gui_input(accept)
	_check(screen._pad_prompts.visible and not screen._selected.is_empty() and not screen._action_menu.visible,
		"La prima pressione di A deve selezionare l’unità e mostrare le portate.")
	screen._board._gui_input(accept)
	_check(screen._action_menu.visible and screen._action_menu.is_ancestor_of(root.gui_get_focus_owner()),
		"La seconda pressione deve aprire le azioni e assegnare il focus al menu.")
	var cancel := InputEventJoypadButton.new()
	cancel.device = 1
	cancel.button_index = JOY_BUTTON_B
	cancel.pressed = true
	screen._unhandled_input(cancel)
	_check(screen._selected.is_empty() and not screen._action_menu.visible and screen.battle.phase == "P",
		"B deve chiudere le azioni e lasciare la fase al giocatore.")
