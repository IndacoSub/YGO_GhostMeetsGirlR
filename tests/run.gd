extends SceneTree

const Battle = preload("res://scripts/core/battle.gd")
const Art = preload("res://scripts/ui/battle_art.gd")
const Campaign = preload("res://scripts/core/campaign.gd")
const Commander = preload("res://scripts/core/commander.gd")
const Tactics = preload("res://scripts/core/tactics.gd")

var failures := 0


func _initialize() -> void:
	_test_data()
	_test_guide_and_save()
	_test_legacy_guide_save()
	_test_undo_move()
	_test_squire_forms()
	_test_character_art()
	_test_zero_phase()
	_test_legacy_finale_save()
	_test_practice_finale()
	_test_dialogue_backlog()
	_test_skip_chapter()
	_test_aid()
	_test_escort()
	_test_memorial()
	_test_terrain()
	_test_attack_zone()
	_test_ice_warning()
	for mode: String in ["normal", "easy", "hard"]:
		for route in range(2):
			_simulate(mode, route)
	print("Esito test: %s errori." % failures)
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		failures += 1
		printerr(message)
	return condition


func _test_data() -> void:
	var pages = JSON.parse_string(FileAccess.get_file_as_string("res://data/prologue.json"))
	if not _check(pages is Array and pages.size() >= 4, "Prologo incompleto."):
		return
	for page: Dictionary in pages:
		_check(page.has_all(["title", "text", "image", "tone"]) and not str(page.text).is_empty(), "Tavola senza testo.")
	for index in range(1, Campaign.CHAPTER_COUNT + 1):
		var data := Campaign.load_chapter(index)
		if not _check(not data.is_empty(), "Capitolo %s non leggibile." % index):
			continue
		var ids := {}
		var cells := {}
		for unit: Dictionary in data.units:
			var cell := Tactics.grid_pos(unit.pos)
			_check(not ids.has(unit.id) and not cells.has(cell), "Identità o posizione duplicata: " + unit.id)
			_check(Tactics.inside(data, cell) and Tactics.terrain(data, cell).cost > 0, "Spawn invalido: " + unit.id)
			_check(data.weapons.has(unit.weapon) and (unit.ability == "-" or data.abilities.has(unit.ability)), "Arma o abilità assente.")
			ids[unit.id] = true
			cells[cell] = true
		_check(ids.has_all([data.hero, data.boss] + data.protect), "Protagonista o boss non definito.")
		for row: String in data.rows:
			_check(row.length() == data.rows[0].length(), "Mappa non rettangolare.")
			for kind in row:
				_check(data.terrain.has(kind), "Terreno sconosciuto.")


func _test_guide_and_save() -> void:
	for chapter in [1, 3]:
		var campaign := Campaign.new()
		campaign.start(chapter, "normal")
		var battle := campaign.battle
		while not battle.dialogue().is_empty():
			battle.execute(Battle.command("advance"))
		var initial := battle.history.size()
		var attempted := battle.execute(Battle.command("move", battle.scenario.hero, "", Vector2i(-1, -1)))
		_check(not attempted.is_empty() and battle.history.size() == initial and battle.lesson_index == 0,
			"La guida ha accettato un comando sbagliato.")
		while not battle.lesson().is_empty():
			var error := battle.execute(Commander.choose(battle))
			if not _check(error.is_empty(), error):
				break
		var lesson_count: int = 3 if chapter == 1 else battle.scenario.lessons.size()
		_check(battle.guide_limit() == lesson_count and battle.lesson_index == lesson_count,
			"Fine della sequenza guidata errata.")
		if chapter == 1:
			_check(battle.phase == "P" and battle.turn == 1 and battle.can_act("spirit") and battle.can_act("solitaire"),
				"La guida dev’essere conclusa prima che il giocatore scelga come difendere il santuario.")
		var saved: Variant = JSON.parse_string(JSON.stringify(campaign.save_data()))
		var restored := Campaign.new()
		if _check(restored.restore(saved).is_empty(), "Ripresa della partita fallita."):
			_check(restored.battle.units == battle.units and restored.battle.history == battle.history,
				"Il salvataggio non ha ricostruito la battaglia.")
			_check(restored.battle.lesson_index == battle.lesson_index and restored.battle.flags == battle.flags,
				"Il salvataggio ha perso la guida o le scelte.")
		var corrupted := {"version": Campaign.VERSION, "chapter": chapter, "difficulty": "normal",
			"flags": {}, "career": {}, "orders": [Battle.command("attack", "intruso")]}
		_check(not restored.restore(corrupted).is_empty(), "Un salvataggio malformato è passato.")
	_check_free_choice()


func _check_free_choice() -> void:
	var campaign := Campaign.new()
	campaign.start(1, "normal")
	var battle := campaign.battle
	while not battle.dialogue().is_empty():
		battle.execute(Battle.command("advance"))
	var wait := battle.execute(Battle.command("wait", "smith"))
	_check(wait.is_empty() and battle.phase == "P" and battle.units.smith.acted and battle.can_act("founder"),
		"Attendi durante la guida deve consumare una sola unità.")
	_check(battle.lesson().is_empty(), "La guida non restituisce il controllo dopo una scelta libera.")
	var old := Vector2i(battle.units.smith.pos)
	var moved := battle.execute(Battle.command("move", "smith", "", old + Vector2i.UP))
	_check(not moved.is_empty() and battle.units.smith.pos == old, "Smith si muove dopo Attendi.")
	var free_step := battle.execute(Battle.command("move", "founder", "", Vector2i(6, 13)))
	_check(free_step.is_empty(), "La scelta di Smith ha impedito il movimento del Fondatore.")
	var loaded := Campaign.new()
	var saved: Variant = JSON.parse_string(JSON.stringify(campaign.save_data()))
	if _check(loaded.restore(saved).is_empty(), "Il salvataggio dopo la guida libera non si apre."):
		_check(loaded.battle.lesson().is_empty() and loaded.battle.units == battle.units,
			"Lo storico non riproduce le azioni libere.")


func _test_legacy_guide_save() -> void:
	for version: int in [1, 4]:
		var campaign := Campaign.new()
		campaign.start(1, "normal")
		var scenario := Campaign.load_chapter(1, version)
		var limit := 3 if version == 1 else 19
		scenario.guided_commands = limit
		campaign.battle = Battle.new(scenario)
		for index in range(scenario.dialogues[0].lines.size() + 4):
			var order := Commander.choose(campaign.battle)
			if not _check(campaign.battle.execute(order).is_empty(), "Comando del salvataggio storico respinto."):
				return
		var saved := campaign.save_data()
		saved.version = version
		if version == 1:
			saved.erase("guide_limit")
		var loaded := Campaign.new()
		if _check(loaded.restore(saved).is_empty(), "Il salvataggio storico non si apre."):
			_check(loaded.battle.guide_limit() == limit and loaded.battle.history == campaign.battle.history
				and loaded.battle.lesson() == campaign.battle.lesson(), "La ripresa ha cambiato la guida già avviata.")
			var read := loaded.battle.dialogue_history()
			_check(read[0].speaker == "Fondatore" and read[0].text.begins_with("Siamo in quattro."),
				"La ripresa ha riscritto una battuta già letta.")
			var reloaded := Campaign.new()
			_check(reloaded.restore(loaded.save_data()).is_empty() and reloaded.battle.dialogue_history() == read,
				"Un nuovo salvataggio deve preservare il dialogo storico.")


func _test_aid() -> void:
	var festival := Campaign.load_chapter(5)
	var civilians := Battle.new(festival, {"mercy": 1})
	var scouts := Battle.new(festival, {"mercy": 0})
	_check(civilians.units.civil1.pos == Vector2i(4, 7), "La via civile non è stata applicata.")
	_check(scouts.upcoming().wave == 3 and civilians.upcoming().wave == 2, "Il rinforzo non segue il percorso scelto.")
	_check(scouts.units.civil1.pos != civilians.units.civil1.pos, "Le due scelte hanno lo stesso schieramento.")


func _test_terrain() -> void:
	var data := Campaign.load_chapter(5)
	var battle := Battle.new(data)
	var unit: Dictionary = battle.units.squire
	var reach := battle.walkable(unit.id)
	for point: Vector2i in reach:
		_check(Tactics.terrain(data, point).cost > 0, "Il movimento ha attraversato una casella invalicabile.")
	_check(not reach.has(battle.units.smith.pos), "Il movimento ha accettato una casella occupata.")


func _test_escort() -> void:
	for route in range(2):
		var battle := Battle.new(Campaign.load_chapter(5), {"mercy": route})
		while not battle.dialogue().is_empty():
			battle.execute(Battle.command("advance"))
		var initial := Commander.escort_plan(battle)
		if not _check(initial.size() == 5, "La previsione deve includere tutti i civili."):
			continue
		var previous: Vector2i = initial.civil3.path[-1]
		var blocked := Battle.new(battle.scenario, {"mercy": route})
		blocked.units.smith.pos = previous
		_check(Commander.escort_plan(blocked).civil3.path[-1] != previous, "La scorta non reagisce a un passaggio occupato.")
		var orders := battle.history.size()
		_check(Commander.escort_plan(battle) == initial and battle.history.size() == orders,
			"L’anteprima della scorta altera la battaglia.")
		_check(battle.execute(Battle.command("endturn")).is_empty(), "Impossibile iniziare la fase alleata della scorta.")
		var moved := {}
		for i in range(12):
			var order := Commander.choose(battle)
			if order.actor == "dakki" or order.action == "endturn":
				break
			if order.action == "move":
				moved[order.actor] = Tactics.grid_pos(order.pos)
			if not _check(battle.execute(order).is_empty(), "Il percorso della scorta non è percorribile."):
				break
		for id: String in initial:
			var path: Array[Vector2i] = initial[id].path
			_check(moved.get(id, path[0]) == path[-1], "La previsione della scorta differisce dall’ordine eseguito.")


func _test_memorial() -> void:
	var data := Campaign.load_chapter(6)
	var battle := Battle.new(data)
	var spider: Dictionary = battle.units.spider
	var oboro: Dictionary = battle.units.oboro
	while not battle.dialogue().is_empty():
		battle.execute(Battle.command("advance"))
	_check(battle.revival_turns(spider) == 3, "Fuori dal memoriale il ritorno deve richiedere tre turni.")
	battle._damage(oboro, oboro.hp)
	_check(battle.revival_candidate(spider) == oboro, "Tsuchigumo deve poter richiamare Oboro caduto.")
	spider.pos = Tactics.grid_pos(data.goal)
	_check(battle.revival_turns(spider) == 1, "Il memoriale deve anticipare il ritorno.")
	battle._damage(spider, spider.hp)
	_check(battle.pending_revives.get(oboro.id) == battle.turn + 1, "Il ritorno effettivo differisce dalla previsione.")
	for phase in range(3):
		battle.execute(Battle.command("endturn"))
		while not battle.dialogue().is_empty():
			battle.execute(Battle.command("advance"))
	_check(oboro.revived and oboro.hp == floori(oboro.max_hp / 3.0) and oboro.acted,
		"Al turno successivo Oboro deve tornare con un terzo dei PS e attendere la propria fase successiva.")
	var legacy := Battle.new(Campaign.load_chapter(6, 3))
	_check(not legacy.units.has("spider") and not legacy.scenario.has("memorial_revival"),
		"Un salvataggio del VI precedente deve mantenere il suo schieramento.")


func _test_undo_move() -> void:
	var campaign := Campaign.new()
	campaign.start(1, "normal")
	var battle := campaign.battle
	while not battle.dialogue().is_empty():
		battle.execute(Battle.command("advance"))
	var before := battle.history.size()
	var events_before := battle.events.size()
	var origin: Vector2i = battle.units.founder.pos
	var move := Battle.command("move", "founder", "", Vector2i(6, 13))
	_check(battle.execute(move).is_empty() and battle.lesson().is_empty(),
		"Il test non ha eseguito lo spostamento fuori guida.")
	var reloaded := Campaign.new()
	var data: Variant = JSON.parse_string(JSON.stringify(campaign.save_data()))
	if _check(reloaded.restore(data).is_empty(), "Il salvataggio subito dopo il movimento è incompatibile."):
		_check(reloaded.battle.undo_move("founder").is_empty(), "Dopo il caricamento l’ultimo movimento non è annullabile.")
		_check(reloaded.battle.units.founder.pos == origin and not reloaded.battle.units.founder.moved,
			"Lo spostamento annullato non ripristina la posizione o il movimento disponibile.")
		_check(reloaded.battle.history.size() == before and reloaded.battle.events.size() == events_before
			and reloaded.battle.lesson_index == 0, "L’annullamento lascia tracce nello storico o nella guida.")
	battle.execute(Battle.command("wait", "founder"))
	_check(not battle.can_undo_move("founder") and not battle.undo_move("founder").is_empty(),
		"È stato possibile annullare un movimento dopo aver agito.")

	var scenario := Campaign.load_chapter(1)
	scenario.dialogues.append({"id": "test_north", "event": "move_north", "subject": "founder", "threshold": 0,
		"flag": "-", "value": 0, "lines": [{"speaker": "Fondatore", "text": "Avanziamo."}], "choices": []})
	var story := Battle.new(scenario)
	while not story.dialogue().is_empty():
		story.execute(Battle.command("advance"))
	story.execute(move)
	_check(story.dialogue().id == "test_north" and not story.can_undo_move("founder"),
		"Un movimento che avvia un dialogo è annullabile.")
	story.execute(Battle.command("advance"))
	_check(not story.can_undo_move("founder"), "Dopo il dialogo è tornato disponibile l’annullamento.")


func _test_squire_forms() -> void:
	var campaign := Campaign.new()
	campaign.start(7, "normal", true)
	var battle := campaign.battle
	while not battle.dialogue().is_empty():
		battle.execute(Commander.choose(battle))
	var squire: Dictionary = battle.units.squire
	var skillsaga := Battle.command("transform", "squire", "squire")
	_check(not battle.execute(skillsaga).is_empty() and squire.name == "Squire",
		"Skillsaga deve essere inaccessibile prima di Squiresaga.")
	_check(battle.actions("squire").get("skill") == "Risveglia Squiresaga"
		and battle.execute(Battle.command("skill", "squire", "squire")).is_empty(), "Il primo risveglio deve essere disponibile.")
	_check(squire.name == "Squiresaga" and squire.ability == "fire" and squire.mana == 9,
		"Squiresaga deve conservare il potere e il costo del primo risveglio.")
	_check(battle.dialogue().speaker == "Squiresaga", "Nel dialogo deve comparire Squiresaga.")
	battle.execute(Battle.command("advance"))
	_check(not battle.execute(skillsaga).is_empty(), "Il secondo risveglio deve consumare una nuova azione.")
	battle.execute(Battle.command("endturn"))
	for i in range(100):
		if battle.phase == "P" and battle.dialogue().is_empty():
			break
		if not _check(battle.execute(Commander.choose(battle)).is_empty(), "Errore nel passaggio di turno di Squiresaga."):
			return
	var mana: int = squire.mana
	var strength: int = squire.strength
	_check(battle.actions("squire").get("transform") == "Risveglia Skillsaga" and battle.execute(skillsaga).is_empty(),
		"Skillsaga deve essere un’azione opzionale dalla fase successiva.")
	_check(squire.name == "Skillsaga" and squire.strength == strength + 4 and squire.mana == mana - 3,
		"Il secondo risveglio deve avere nome, bonus e costo propri.")
	var restored := Campaign.new()
	_check(restored.restore(campaign.save_data()).is_empty() and restored.battle.units.squire.name == "Skillsaga",
		"Il salvataggio deve riprodurre entrambi i risvegli.")
	squire.acted = false
	_check(not battle.targets("squire", "transform").has("squire"), "Skillsaga non deve avere un terzo risveglio.")


func _test_character_art() -> void:
	var portraits := {}
	var poses := {}
	for name: String in Art.CHARACTERS:
		var unit := {"name": name}
		var portrait := Art.duel_portrait(unit)
		_check(Rect2(Vector2.ZERO, portrait.atlas.get_size()).encloses(portrait.region), "Ritratto fuori atlante: %s" % name)
		var artwork := portrait.atlas.get_image().get_region(Rect2i(portrait.region))
		var portrait_key := hash(artwork.get_data())
		_check(not portraits.has(portrait_key), "Due forme condividono il ritratto di %s." % name)
		portraits[portrait_key] = true
		for facing: Vector2i in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP]:
			var sprite := Art.unit_texture(unit, facing) as AtlasTexture
			_check(sprite.get_size() == Art.SPRITE_SIZE and Rect2(Vector2.ZERO, sprite.atlas.get_size()).encloses(sprite.region),
				"Pedina fuori atlante: %s" % name)
			var frame := sprite.atlas.get_image().get_region(Rect2i(sprite.region))
			var pose_key := hash(frame.get_data())
			var ink := frame.get_used_rect()
			_check(ink.has_area() and Rect2i(Vector2i.ZERO, frame.get_size()).grow(-6).encloses(ink),
				"Posa vuota o con margine insufficiente per %s." % name)
			_check(not poses.has(pose_key), "Posa riutilizzata per %s." % name)
			poses[pose_key] = true


func _test_zero_phase() -> void:
	var finale := Battle.new(Campaign.load_chapter(10))
	var boss: Dictionary = finale.units.zero
	var rank: int = boss.rank
	_check(boss.name == "Absolute Zero" and boss.transformed and finale.boss_phase == 0 and finale.ice.is_empty(),
		"Absolute Zero deve apparire all’inizio del capitolo X, prima del gelo attivo.")
	while not finale.dialogue().is_empty():
		finale.execute(Battle.command("advance"))
	finale._damage(boss, 0)
	_check(not finale.damage_dealt, "Un impatto senza perdita di PS non deve avviare la musica di battaglia.")
	finale._damage(finale.units.yoko, 1)
	_check(finale.damage_dealt and finale.boss_phase == 0, "Il primo danno positivo deve segnare l’inizio dello scontro.")
	finale._damage(boss, int(boss.hp) - int(finale.scenario.phase_hp))
	var change: Dictionary = finale.events[-1]
	_check(finale.boss_phase == 1 and boss.name == "Y.O.R.U." and boss.transformed and boss.rank == rank,
		"Y.O.R.U. deve potenziare la stessa unità e preservarne il rango.")
	_check(change.type == "phase" and change.before.name == "Absolute Zero" and change.after.name == "Y.O.R.U."
		and change.after.hp == finale.scenario.phase_recovery and change.after.strength == change.before.strength + 3
		and change.after.defense == change.before.defense + 2 and not finale.ice.is_empty(),
		"Il nucleo deve aumentare le statistiche e attivare il gelo alla soglia prevista.")
	for speaker: String in ["Yoko", "Absolute Zero"]:
		_check(finale.boss_reveal_pending() and finale.dialogue().speaker == speaker,
			"Yoko e Absolute Zero devono parlarsi prima di mostrare la metamorfosi.")
		finale.execute(Battle.command("advance"))
	var full_name: String = finale.scenario.phase_title
	_check(not finale.boss_reveal_pending() and finale.dialogue().speaker == full_name and Art.portrait(full_name) != null
		and finale.dialogue().text.contains("notte infinita") and finale.objective().begins_with("Y.O.R.U."),
		"Il nome della forma e la notte infinita devono comparire dopo le battute precedenti alla metamorfosi.")
	for speaker: String in ["Squire", full_name, "Squire", full_name]:
		finale.execute(Battle.command("advance"))
		_check(finale.dialogue().speaker == speaker and finale.dialogue().get("since_save_version") == 3,
			"Lo scambio sulla trasformazione deve seguire il risveglio.")
	finale.execute(Battle.command("advance"))
	_check(finale.dialogue().text.begins_with("Il ghiaccio si sta propagando"), "Il gelo deve restare spiegato dopo il risveglio.")
	while not finale.dialogue().is_empty():
		finale.execute(Battle.command("advance"))
	var squire: Dictionary = finale.units.squire
	var yoko: Dictionary = finale.units.yoko
	squire.pos = Tactics.grid_pos(finale.scenario.seals.squire)
	yoko.pos = squire.pos + Vector2i.UP
	yoko.status.root = 2
	var earlier := finale.ice.duplicate()
	_check(not finale.actions("yoko").has("seal") and finale.actions("squire").has("sever"),
		"Yoko deve attendere che Squire apra il varco.")
	_check(finale.execute(Battle.command("sever", "squire")).is_empty() and not yoko.status.has("root"),
		"Recidere deve liberare Yoko dall’immobilità.")
	var passage := finale.ritual_passage()
	_check(passage.has(yoko.pos) and passage.has(Tactics.grid_pos(finale.scenario.seals.yoko))
		and finale.ice.size() < earlier.size(), "Squire deve aprire una via verso il nucleo.")
	for cell: Vector2i in earlier:
		_check(finale.ice.has(cell) != passage.has(cell), "Il gelo deve cedere solo nel corridoio.")
	_check(not finale.actions("yoko").has("seal"), "Il nucleo deve ancora essere indebolito.")
	finale._damage(boss, int(boss.hp) - int(finale.scenario.seals.weak_hp))
	_check(finale.execute(Battle.command("seal", "yoko")).is_empty() and finale.outcome == "victory",
		"Yoko deve poter chiudere il rituale dopo l’intervento di Squire.")


func _test_legacy_finale_save() -> void:
	var legacy := Battle.new(Campaign.load_chapter(10, 2))
	var save := {"version": 2, "chapter": 10, "difficulty": "normal", "standalone": true,
		"flags": {}, "career": {}, "orders": legacy.history, "guide_limit": 0}
	while not legacy.dialogue().is_empty():
		legacy.execute(Battle.command("advance"))
	var before := Campaign.new()
	_check(before.restore(save).is_empty() and before.save_data().version == Campaign.VERSION
		and before.battle.scenario.dialogues == Campaign.load_chapter(10).dialogues and before.battle.scenario.phase_form == "Y.O.R.U.",
		"Prima del risveglio il vecchio salvataggio deve adottare il dialogo aggiornato.")
	for step in range(1000):
		if legacy.boss_phase == 1 and legacy.dialogue().is_empty():
			break
		if not _check(legacy.execute(Commander.choose(legacy)).is_empty(), "Riproduzione del finale precedente fallita."):
			return
	var after := Campaign.new()
	if not _check(legacy.boss_phase == 1 and after.restore(save).is_empty() and after.battle.dialogue().is_empty(),
			"Il vecchio salvataggio dopo il risveglio deve mantenere il passo del dialogo."):
		return
	var round_trip := Campaign.new()
	_check(after.save_data().version == 2 and round_trip.restore(after.save_data()).is_empty()
		and round_trip.battle.units.zero.name == "Notte Infinita" and not round_trip.battle.scenario.seals.has("thaw")
		and round_trip.battle.dialogue_history() == legacy.dialogue_history(), "Il nuovo salvataggio ha alterato il dialogo già letto.")


func _test_practice_finale() -> void:
	for mode: String in Campaign.DIFFICULTIES:
		var campaign := Campaign.new()
		campaign.start(10, mode, true)
		var battle := campaign.battle
		for id: String in battle.scenario.practice_levels:
			_check(battle.units[id].level == int(battle.scenario.practice_levels[id]),
				"Livello iniziale errato nella partita singola: " + id)
		for step in range(1200):
			if battle.outcome != "playing" and battle.dialogue().is_empty():
				break
			var error := battle.execute(Commander.choose(battle))
			if not _check(error.is_empty(), "Partita singola X, %s: %s" % [mode, error]):
				return
		_check(battle.outcome == "victory" and battle.flags.get("severed", false) and battle.flags.get("sealed", false),
			"Il finale in partita singola deve permettere di chiudere entrambi i sigilli: " + mode)
		var restored := Campaign.new()
		var save: Dictionary = JSON.parse_string(JSON.stringify(campaign.save_data()))
		if _check(restored.restore(save).is_empty() and restored.standalone, "Impossibile riprendere la partita singola."):
			_check(restored.battle.units == battle.units, "La ripresa ha alterato i livelli della partita singola.")
			_check(restored.retry() and restored.battle.units.squire.level == int(battle.scenario.practice_levels.squire),
				"Rigioca deve ricreare la squadra iniziale del finale.")
		print("Partita singola X / %s: %s al turno %d" % [mode, battle.outcome, battle.turn])
	var campaign := Campaign.new()
	campaign.start(10, "normal", false)
	var old := campaign.save_data().duplicate(true)
	old["standalone"] = true
	var restored := Campaign.new()
	_check(campaign.battle.units.squire.level == 1 and restored.restore(old).is_empty()
		and restored.battle.units.squire.level == 1, "I livelli da partita singola non valgono per la campagna o per i salvataggi già avviati.")


func _test_dialogue_backlog() -> void:
	var campaign := Campaign.new()
	campaign.start(4, "normal")
	var battle := campaign.battle
	var first := battle.dialogue_history()
	_check(first.size() == 1 and first[0].text == battle.dialogue().text, "Il backlog mostra battute ancora non lette.")
	_check(not battle.execute(Battle.command("choose")).is_empty() and battle.dialogue_history() == first,
		"Una scelta respinta è entrata nel backlog.")
	while not battle.dialogue().is_empty() and battle.dialogue().choices.is_empty():
		battle.execute(Battle.command("advance"))
	if not _check(battle.dialogue().get("choices", []).size() >= 2, "Manca la scelta di Mizunose."):
		return
	var label: String = battle.dialogue().choices[1].label
	battle.execute(Battle.command("choose", "", "", Vector2i.ZERO, 1))
	_check(battle.dialogue_history()[-2].get("choice", "") == label, "Il backlog non registra la scelta fatta.")
	var save: Dictionary = JSON.parse_string(JSON.stringify(campaign.save_data()))
	save.erase("earlier_dialogue")
	var loaded := Campaign.new()
	_check(loaded.restore(save).is_empty() and loaded.battle.dialogue_history() == battle.dialogue_history(),
		"Un salvataggio senza backlog non ricostruisce le battute del capitolo corrente.")


func _test_skip_chapter() -> void:
	var campaign := Campaign.new()
	campaign.start(4, "hard")
	var battle := campaign.battle
	while not battle.dialogue().is_empty() and battle.dialogue().choices.is_empty():
		battle.execute(Battle.command("advance"))
	_check(battle.execute(Battle.command("choose", "", "", Vector2i.ZERO, 0)).is_empty(),
		"La scelta di Mizunose deve precedere il salto.")
	_check(campaign.skip_chapter() and campaign.chapter == 5 and campaign.difficulty == "hard",
		"Salta capitolo deve mantenere la difficoltà e avanzare di una missione.")
	_check(battle.outcome == "playing" and campaign.battle.flags.get("mercy") == 1
		and campaign.battle.units.civil1.pos == Vector2i(4, 7), "Il salto deve conservare le scelte già fatte.")
	var restored := Campaign.new()
	_check(restored.restore(campaign.save_data()).is_empty() and restored.chapter == 5
		and restored.earlier_dialogue == campaign.earlier_dialogue, "La ripresa deve ricostruire il salto e il backlog.")
	campaign.start(9, "easy", true)
	_check(campaign.skip_chapter() and campaign.chapter == 10 and campaign.standalone and campaign.battle.units.squire.level == 8,
		"In partita singola il salto deve avviare la missione successiva con il suo schieramento.")
	_check(not campaign.skip_chapter(), "Il finale è l’ultimo capitolo disponibile.")


func _test_attack_zone() -> void:
	var scenario := {"rows": ["PPPPPPP", "PPPPPPP", "PPPPPPP", "PPPPXPP", "PPPPPPP", "PPPPPPP", "PPPPPPP"],
		"terrain": {"P": {"cost": 1, "blocks_sight": false}, "X": {"cost": 0, "blocks_sight": true}}}
	var origin := Vector2i(3, 3)
	var melee := Tactics.range_zone(scenario, [origin], 1, 1)
	_check(melee.has(Vector2i(3, 2)) and not melee.has(Vector2i(4, 4)) and not melee.has(Vector2i(4, 3)),
		"La portata 1 deve mostrare solo vicini ortogonali valicabili.")
	var bow := Tactics.range_zone(scenario, [origin], 2, 3)
	_check(bow.has(Vector2i(2, 2)) and bow.has(Vector2i(1, 2)) and bow.has(Vector2i(3, 0))
		and not bow.has(Vector2i(3, 2)) and not bow.has(Vector2i(5, 3)),
		"L’arco deve rispettare portata minima, diagonali, distanza a L e ostacoli.")


func _test_ice_warning() -> void:
	var battle := Battle.new(Campaign.load_chapter(8))
	var forecast := battle.upcoming_ice()
	_check(not forecast.is_empty() and battle.ice.is_empty(), "Manca la previsione del gelo all’inizio del capitolo VIII.")
	battle.turn += 1
	battle._round_start()
	_check(forecast == battle.ice, "La previsione deve coincidere con il terreno che gela il turno dopo.")
	for cell: Vector2i in battle.upcoming_ice():
		_check(not battle.ice.has(cell) and Tactics.terrain(battle.scenario, cell).cost > 0,
			"L’avviso deve coprire solo le prossime caselle valicabili.")


func _simulate(mode: String, route: int) -> void:
	var campaign := Campaign.new()
	campaign.start(1, mode)
	var victories := 0
	var final_turn := 0
	for chapter in range(1, Campaign.CHAPTER_COUNT + 1):
		var battle := campaign.battle
		var commands := 0
		while (battle.outcome == "playing" or not battle.dialogue().is_empty()) and commands < 4000:
			var order := Commander.choose(battle, route)
			var error := battle.execute(order)
			if not _check(error.is_empty(), "%s/%s capitolo %s: %s — %s" % [mode, route, chapter, order, error]):
				return
			if chapter == 10 and mode == "normal" and route == 0 and battle.dialogue().get("speaker") == "Absolute Zero" \
					and battle.dialogue().get("before_reveal", false):
				var reloaded := Campaign.new()
				_check(reloaded.restore(campaign.save_data()).is_empty() and reloaded.battle.boss_reveal_pending()
					and reloaded.battle.dialogue() == battle.dialogue() and reloaded.battle.boss_change == battle.boss_change,
					"La ripresa deve tornare alla battuta precedente alla metamorfosi.")
			commands += 1
		if not _check(battle.outcome == "victory" and battle.dialogue().is_empty(),
				"%s/%s capitolo %s: %s al turno %s" % [mode, route, chapter, battle.outcome, battle.turn]):
			for entry: Dictionary in battle.events.slice(-8):
				printerr(entry.text)
			return
		victories += 1
		final_turn = battle.turn
		if chapter == 7:
			_check(battle.units.squire.name in ["Squiresaga", "Skillsaga"], "Il VII si è chiuso prima di Squiresaga.")
		if chapter == 10:
			_check(battle.flags.get("severed", false) and battle.flags.get("sealed", false),
				"Il finale non è passato per entrambe le azioni.")
			var restored := Campaign.new()
			_check(restored.restore(campaign.save_data()).is_empty() and restored.battle.damage_dealt
				and restored.battle.boss_phase == 1 and restored.battle.units.zero.name == "Y.O.R.U.",
				"Il salvataggio non riproduce le fasi musicali del finale.")
		if chapter < Campaign.CHAPTER_COUNT:
			var backlog_size := campaign.earlier_dialogue.size() + battle.dialogue_history().size()
			if not _check(campaign.advance(), "Transizione al capitolo successivo fallita."):
				return
			_check(campaign.earlier_dialogue.size() == backlog_size and campaign.earlier_dialogue[-1].chapter == chapter,
				"La transizione ha perso le battute lette nel capitolo precedente.")
			if chapter == 4:
				var loaded := Campaign.new()
				_check(loaded.restore(JSON.parse_string(JSON.stringify(campaign.save_data()))).is_empty()
					and loaded.earlier_dialogue == campaign.earlier_dialogue, "Il salvataggio ha perso il backlog dei capitoli conclusi.")
	print("%s / scelta %s: %s capitoli vinti · finale al turno %s" % [mode, route, victories, final_turn])
