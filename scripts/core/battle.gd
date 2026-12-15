extends RefCounted

const Tactics = preload("res://scripts/core/tactics.gd")
const PHASE_NAMES = {"P": "Squadra", "A": "Alleati", "E": "Avversari"}

var scenario: Dictionary
var units := {}
var flags: Dictionary
var phase := "P"
var turn := 1
var outcome := "playing"
var history: Array[Dictionary] = []
var events: Array[Dictionary] = []
var strikes: Array[Dictionary] = []
var pending_revives := {}
var ice := {}
var damage_dealt := false
var ritual_progress := 0
var boss_phase := 0
var boss_change := {}
var lesson_index := 0

var _dialogues: Array[Dictionary] = []
var _read_dialogue: Array[Dictionary] = []
var _line := 0
var _triggered := {}
var _reinforcements: Dictionary
var _rng := RandomNumberGenerator.new()
var _guide_limit: int
var _difficulty: String
var _move_undo := {}


func _init(data: Dictionary, initial_flags: Dictionary = {}, career: Dictionary = {},
		difficulty: String = "normal", full_guide: bool = false) -> void:
	scenario = data
	_difficulty = difficulty
	flags = initial_flags.duplicate(true)
	_reinforcements = data.reinforcements.duplicate()
	_rng.seed = int(data.seed)
	_guide_limit = data.lessons.size() if full_guide else int(data.get("guided_commands", 0))
	for definition: Dictionary in data.units:
		if not _reinforcements.has(definition.id):
			units[definition.id] = _make_unit(definition, career, difficulty)
	_apply_aid()
	_emit("start", "*", data.title)


static func command(action: String, actor: String = "", target: String = "",
		point: Vector2i = Vector2i.ZERO, choice: int = 0) -> Dictionary:
	return {"action": action, "actor": actor, "target": target, "pos": [point.x, point.y], "choice": choice}


func _make_unit(definition: Dictionary, career: Dictionary, difficulty: String) -> Dictionary:
	var unit := definition.duplicate(true)
	unit.merge({"tradition": "", "form_name": "", "form_rank": -1, "form_ability": "",
		"status": {}, "level": 1, "xp": 0, "acted": false, "moved": false,
		"evacuated": false, "revived": false, "banished": false, "transformed": false})
	unit.pos = Tactics.grid_pos(definition.pos)
	for property: String in ["max_hp", "strength", "defense", "speed", "move", "max_mana", "potions", "rank", "form_rank"]:
		unit[property] = int(unit[property])
	if unit.side == "E" and scenario.lessons.is_empty() and difficulty != "normal":
		var direction := -1 if difficulty == "easy" else 1
		unit.max_hp = maxi(1, roundi(unit.max_hp * (1.0 + direction * 0.15)))
		unit.strength = maxi(0, unit.strength + direction * 2)
		unit.defense = maxi(0, unit.defense + direction)
	if unit.side == "P" and career.has(unit.id):
		var earned: Dictionary = career[unit.id]
		var bonus := clampi(int(earned.level) - 1, 0, 8)
		unit.level = 1 + bonus
		unit.xp = int(earned.xp)
		unit.max_hp += bonus * 3
		unit.strength += bonus
		unit.defense += bonus
	unit.hp = unit.max_hp
	unit.mana = unit.max_mana
	return unit


func _apply_aid() -> void:
	if not scenario.has("choice_aid"):
		return
	var aid: Dictionary = scenario.choice_aid
	if flags.get(aid.flag, -1) == 1:
		units[aid.civilian].pos = Tactics.grid_pos(aid.safe_position)
	elif flags.get(aid.flag, -1) == 0:
		_reinforcements[aid.reinforcement] += 1


func _emit(event: String, subject: String, message: String, value: int = 0, details: Dictionary = {}) -> void:
	var record := {"type": event, "subject": subject, "text": message, "value": value}
	record.merge(details)
	events.append(record)
	for dialogue: Dictionary in scenario.dialogues:
		if dialogue.event != event or (dialogue.subject != "*" and dialogue.subject != subject):
			continue
		if _triggered.has(dialogue.id) or value < dialogue.threshold:
			continue
		if dialogue.flag != "-" and flags.get(dialogue.flag) != dialogue.value:
			continue
		_triggered[dialogue.id] = true
		_dialogues.append(dialogue)


func dialogue() -> Dictionary:
	if _dialogues.is_empty():
		return {}
	var current: Dictionary = _dialogues.front()
	var page: Dictionary = current.lines[_line].duplicate()
	if units.has(page.get("speaker_unit", "")):
		page.speaker = units[page.speaker_unit].name
	page["choices"] = current.choices if _line == current.lines.size() - 1 else []
	page["id"] = current.id
	page["line"] = _line
	return page


func dialogue_history() -> Array[Dictionary]:
	var entries := _read_dialogue.duplicate(true)
	var page := dialogue()
	if not page.is_empty():
		entries.append({"speaker": page.speaker, "text": page.text})
	return entries


func boss_reveal_pending() -> bool:
	for index in range(_dialogues.size()):
		var entry := _dialogues[index]
		if entry.id == "phase":
			var cursor := _line if index == 0 else 0
			return entry.lines[cursor].get("before_reveal", false)
	return false


func guide_limit() -> int:
	return _guide_limit


func lesson() -> Dictionary:
	return scenario.lessons[lesson_index] if lesson_index < _guide_limit else {}


func is_night() -> bool:
	return scenario.light == "night" or (scenario.light == "cycle" and posmod(turn - 1, 4) >= 2)


func walkable(id: String) -> Dictionary:
	var unit: Dictionary = units.get(id, {})
	if not Tactics.alive(unit) or unit.side != phase:
		return {}
	return Tactics.reachable(scenario, Tactics.occupied(units), unit)


func enemy_area(occupied: Dictionary) -> Dictionary:
	var cells := {}
	for unit: Dictionary in units.values():
		if not Tactics.alive(unit) or unit.side != "E":
			continue
		var candidate := unit.duplicate()
		candidate.acted = false
		candidate.moved = false
		var origins := Tactics.reachable(scenario, occupied, candidate).keys()
		var weapon: Dictionary = scenario.weapons[unit.weapon]
		cells.merge(Tactics.range_zone(scenario, origins, weapon.min_range, weapon.max_range))
		var skill: Dictionary = scenario.abilities.get(unit.ability, {})
		var replenished := mini(unit.max_mana, unit.mana + (2 if is_night() and unit.tradition == "mayakashi" else 1))
		if skill.get("effect") in ["fire", "frost"] and replenished >= skill.mana:
			cells.merge(Tactics.range_zone(scenario, origins, 0, skill.range))
	return cells


func can_act(id: String) -> bool:
	return _available(units.get(id, {}))


func can_undo_move(id: String) -> bool:
	return _move_undo.get("actor", "") == id and not id.is_empty() and phase == "P" \
		and outcome == "playing" and _dialogues.is_empty() and can_act(id)


func undo_move(id: String) -> String:
	if not can_undo_move(id):
		return "Annulla l’ultimo spostamento prima di agire."
	var actor: Dictionary = units[id]
	actor.pos = _move_undo.position
	actor.moved = false
	lesson_index = _move_undo.lesson
	events.resize(_move_undo.events)
	history.pop_back()
	_move_undo.clear()
	return ""


func resonance_bonus(unit: Dictionary) -> int:
	if not scenario.resonance or unit.tradition.is_empty():
		return 0
	for other: Dictionary in units.values():
		if Tactics.alive(other) and Tactics.friendly(unit.side, other.side) and not other.tradition.is_empty():
			if other.tradition != unit.tradition and Tactics.manhattan(unit.pos, other.pos) <= 2:
				return 3
	return 0


func forecast(attacker: Dictionary, defender: Dictionary) -> Dictionary:
	if not Tactics.alive(attacker) or not Tactics.alive(defender) or attacker.profile == "civilian":
		return {}
	if Tactics.friendly(attacker.side, defender.side):
		return {}
	var weapon: Dictionary = scenario.weapons[attacker.weapon]
	var reply: Dictionary = scenario.weapons[defender.weapon]
	if not Tactics.in_range(scenario, attacker.pos, defender.pos, weapon.min_range, weapon.max_range):
		return {}
	var fixed: bool = not scenario.lessons.is_empty()
	var resonance := resonance_bonus(attacker)
	var result := Tactics.hit_values(Tactics.terrain(scenario, defender.pos), attacker, defender,
		weapon, reply, is_night(), fixed, resonance)
	result["resonance"] = resonance
	result["counter"] = {}
	if defender.profile != "civilian" and not defender.status.has("stun"):
		if Tactics.in_range(scenario, defender.pos, attacker.pos, reply.min_range, reply.max_range):
			result.counter = Tactics.hit_values(Tactics.terrain(scenario, attacker.pos), defender, attacker,
				reply, weapon, is_night(), fixed, resonance_bonus(defender))
	return result


func _skill_possible(actor: Dictionary, target: Dictionary) -> bool:
	if not Tactics.alive(target) or actor.ability == "-":
		return false
	var skill: Dictionary = scenario.abilities[actor.ability]
	if actor.mana < skill.mana or not Tactics.in_range(scenario, actor.pos, target.pos, 0, skill.range):
		return false
	var same_team := Tactics.friendly(actor.side, target.side)
	match skill.effect:
		"heal": return same_team and target.hp < target.max_hp
		"guard": return same_team and not target.status.has("guard")
		"transform": return actor.id == target.id and not actor.transformed and not actor.form_ability.is_empty()
		"fire", "frost": return not same_team
	return false


func _can_transform(actor: Dictionary) -> bool:
	if actor.mana < 3:
		return false
	if actor.transformed:
		return actor.name == actor.form_name and not str(actor.get("followup_form_name", "")).is_empty()
	return actor.tradition == "mayakashi" and actor.rank < 0 and not actor.form_ability.is_empty() \
		and (is_night() or turn >= 2) and (actor.ability == "-" or scenario.abilities[actor.ability].effect != "transform")


static func next_form_name(actor: Dictionary) -> String:
	var name: String = actor.get("followup_form_name", "") if actor.transformed else actor.form_name
	return actor.name if name.is_empty() else name


func _can_banish(actor: Dictionary, target: Dictionary) -> bool:
	if actor.tradition != "shiranui" or actor.mana < 2 or not Tactics.in_range(scenario, actor.pos, target.pos, 0, 2):
		return false
	if target.hp > 0 or target.evacuated or target.banished:
		return false
	if Tactics.friendly(actor.side, target.side):
		return target.tradition == "shiranui"
	return target.rank >= 0 and not target.revived


func joint_partner(actor: Dictionary, target: Dictionary) -> Dictionary:
	if actor.mana < 2 or not lesson().is_empty() or forecast(actor, target).is_empty():
		return {}
	var ids := units.keys()
	ids.sort()
	for id: String in ids:
		var candidate: Dictionary = units[id]
		if id == actor.id or candidate.side != actor.side or not _available(candidate) or candidate.mana < 2:
			continue
		if Tactics.manhattan(actor.pos, candidate.pos) == 1 and not forecast(candidate, target).is_empty():
			return candidate
	return {}


func _available(actor: Dictionary) -> bool:
	return Tactics.alive(actor) and actor.side == phase and not actor.acted and not actor.status.has("stun")


func targets(id: String, action: String) -> Array[String]:
	var result: Array[String] = []
	var actor: Dictionary = units.get(id, {})
	if not _available(actor) or actor.profile == "civilian":
		return result
	for other: Dictionary in units.values():
		var allowed := false
		match action:
			"attack": allowed = not forecast(actor, other).is_empty()
			"skill": allowed = _skill_possible(actor, other)
			"banish": allowed = _can_banish(actor, other)
			"joint": allowed = not joint_partner(actor, other).is_empty()
			"transform": allowed = actor.id == other.id and _can_transform(actor)
		if allowed:
			result.append(other.id)
	return result


func _ritual_available(actor: Dictionary, action: String) -> bool:
	if not scenario.has("seals") or boss_phase == 0:
		return false
	var seals: Dictionary = scenario.seals
	if action == "sever" and actor.id == scenario.hero and not flags.get("severed", false):
		return Tactics.manhattan(actor.pos, Tactics.grid_pos(seals.squire)) <= seals.range
	if action == "seal" and actor.id == "yoko" and flags.get("severed", false):
		return int(units[scenario.boss].hp) <= int(seals.weak_hp) and Tactics.manhattan(actor.pos, Tactics.grid_pos(seals.yoko)) <= seals.range
	return false


func actions(id: String) -> Dictionary:
	var actor: Dictionary = units.get(id, {})
	if not _available(actor):
		return {}
	var result := {"wait": "Attendi"}
	if actor.profile == "civilian":
		return result
	for action: String in ["attack", "skill", "transform", "banish", "joint"]:
		if targets(id, action).is_empty():
			continue
		match action:
			"attack": result[action] = "Attacca"
			"skill": result[action] = scenario.abilities[actor.ability].name
			"transform": result[action] = "Risveglia %s" % next_form_name(actor) if actor.transformed else "Metamorphosis"
			"banish": result[action] = "Purifica / eredita"
			"joint": result[action] = "Attacco congiunto"
	if actor.potions > 0 and actor.hp < actor.max_hp:
		result["item"] = "Pozione · %s" % actor.potions
	if _ritual_available(actor, "sever"):
		result["sever"] = "Recidi il legame"
	if _ritual_available(actor, "seal"):
		result["seal"] = "Spezza il nucleo"
	return result


func execute(order: Dictionary) -> String:
	# Return an explanation for a rejected command. Rejections never advance RNG or history.
	if not _dialogues.is_empty():
		var current: Dictionary = _dialogues.front()
		var line := dialogue()
		var read := {"speaker": line.speaker, "text": line.text}
		if order.action == "advance" and _line < current.lines.size() - 1:
			_line += 1
		elif order.action == "advance" and current.choices.is_empty():
			_next_dialogue()
		elif order.action == "choose" and _line == current.lines.size() - 1 				and order.choice >= 0 and order.choice < current.choices.size():
			var choice: Dictionary = current.choices[int(order.choice)]
			flags[choice.flag] = choice.value
			read["choice"] = choice.label
			_next_dialogue()
			_emit("choice", current.id, choice.label, int(choice.value))
		else:
			return "Concludi il dialogo."
		_read_dialogue.append(read)
		history.append(order.duplicate(true))
		_move_undo.clear()
		return ""
	if outcome != "playing":
		return "Questa battaglia è terminata."
	var step := lesson()
	var follows_guide := not step.is_empty() and _matches_lesson(step, order)
	if not step.is_empty() and not follows_guide and phase != "P":
		return "Segui l’azione evidenziata."
	var before := {}
	if order.action == "move" and phase == "P" and units.has(order.actor):
		before = {"actor": order.actor, "position": units[order.actor].pos,
			"lesson": lesson_index, "events": events.size()}
	var error := _execute_action(order)
	if not error.is_empty():
		return error
	if follows_guide:
		lesson_index += 1
		if lesson_index == _guide_limit and scenario.has("next_hint"):
			_emit("guide_complete", "*", scenario.next_hint)
	elif not step.is_empty():
		lesson_index = _guide_limit
		_emit("guide_handoff", "*", "Guida conclusa. Ora puoi decidere come raggiungere l’obiettivo.")
	history.append(order.duplicate(true))
	_check_outcome()
	# A move only alters location and its spent flag unless it opens a dialogue or resolves the battle.
	_move_undo = before if _dialogues.is_empty() and outcome == "playing" else {}
	return ""


func _next_dialogue() -> void:
	_dialogues.pop_front()
	_line = 0


func _matches_lesson(step: Dictionary, order: Dictionary) -> bool:
	return phase == step.side and order.action == step.action and order.actor == step.actor 		and order.target == step.target and (step.action != "move" or Tactics.grid_pos(order.pos) == Tactics.grid_pos(step.pos))


func _execute_action(order: Dictionary) -> String:
	if order.action == "endturn":
		_end_phase()
		return ""
	var actor: Dictionary = units.get(order.actor, {})
	if not _available(actor):
		return "Unità non disponibile in questa fase."
	var target: Dictionary = units.get(order.target, {})
	match order.action:
		"move":
			var point := Tactics.grid_pos(order.pos)
			if point == actor.pos or not walkable(actor.id).has(point):
				return "Quella casella non è raggiungibile."
			actor.pos = point
			actor.moved = true
			_evacuate(actor)
			_emit("move", actor.id, "%s avanza." % actor.name, point.x)
			_emit("move_north", actor.id, "%s avanza a nord." % actor.name, scenario.rows.size() - 1 - point.y)
		"wait":
			actor.acted = true
			_evacuate(actor)
		"attack", "joint", "skill", "transform", "banish":
			if not targets(actor.id, order.action).has(order.target):
				return "Bersaglio o comando non disponibile."
			if order.action != "joint":
				actor.acted = true
			match order.action:
				"attack": _exchange(actor, target)
				"joint": _joint_exchange(actor, target)
				"skill": _use_skill(actor, target)
				"transform":
					actor.mana -= 3
					_transform(actor, 4)
					_earn(actor, 25)
				"banish": _banish(actor, target)
		"item":
			if actor.profile == "civilian" or actor.potions <= 0 or actor.hp >= actor.max_hp:
				return "Pozione non disponibile."
			actor.potions -= 1
			actor.acted = true
			_heal(actor, 15, " con una pozione")
		"sever", "seal":
			if not _ritual_available(actor, order.action):
				return "Non puoi intervenire sul rituale da qui."
			actor.acted = true
			if order.action == "sever":
				flags["severed"] = true
				units[scenario.boss].ability = "-"
				for unit: Dictionary in units.values():
					if unit.side != "E":
						unit.status.erase("root")
				var passage := ritual_passage()
				for cell: Vector2i in passage:
					ice.erase(cell)
				var message := "Il gelo lascia libere le unità immobilizzate." if passage.is_empty() \
					else "Il legame si spezza. Il ghiaccio cede lungo la via di Yoko."
				_emit("ritual_sever", actor.id, message)
			else:
				flags["sealed"] = true
				_emit("ritual_seal", actor.id, "Yoko spezza il nucleo. Le ombre si dissolvono.")
		_: return "Comando sconosciuto."
	return ""


func _exchange(actor: Dictionary, target: Dictionary) -> void:
	var values := forecast(actor, target)
	_emit("attack", target.id, "%s attacca %s." % [actor.name, target.name])
	_strike(actor, target, values)
	_strike(target, actor, values.counter)
	if values.strikes > 1:
		_strike(actor, target, values)
	if values.counter.get("strikes", 0) > 1:
		_strike(target, actor, values.counter)


func joint_forecast(actor: Dictionary, target: Dictionary) -> Dictionary:
	var partner := joint_partner(actor, target)
	if partner.is_empty():
		return {}
	var first := forecast(actor, target)
	var second := forecast(partner, target)
	for hit: Dictionary in [first, second]:
		hit.damage = floori(hit.damage * 0.8)
		hit.crit = 0
	return {
		"partner_id": partner.id, "partner_name": partner.name, "first": first, "second": second,
		"counter": second.counter if first.counter.is_empty() else first.counter,
		"counter_target": partner.id if first.counter.is_empty() else actor.id,
	}


func _joint_exchange(actor: Dictionary, target: Dictionary) -> void:
	var exchange := joint_forecast(actor, target)
	var partner: Dictionary = units[exchange.partner_id]
	actor.acted = true
	partner.acted = true
	actor.mana -= 2
	partner.mana -= 2
	_emit("attack", target.id, "%s e %s attaccano insieme." % [actor.name, partner.name])
	_strike(actor, target, exchange.first)
	_strike(partner, target, exchange.second)
	_strike(target, units[exchange.counter_target], exchange.counter)


func _strike(actor: Dictionary, target: Dictionary, hit: Dictionary) -> void:
	if hit.is_empty() or not Tactics.alive(actor) or not Tactics.alive(target):
		return
	var fixed: bool = not scenario.lessons.is_empty()
	var trace := {"attacker": actor.duplicate(true), "defender": target.duplicate(true),
		"hit": false, "critical": false, "damage": 0, "remaining_hp": target.hp}
	if not fixed and _rng.randi_range(0, 99) >= hit.hit:
		strikes.append(trace)
		_emit("miss", actor.id, "%s manca il bersaglio." % actor.name)
		return
	var critical: bool = not fixed and _rng.randi_range(0, 99) < hit.crit
	var damage: int = hit.damage * (3 if critical else 1)
	trace.hit = true
	trace.critical = critical
	strikes.append(trace)
	trace.damage = _damage(target, damage)
	trace.remaining_hp = int(trace.defender.hp) - int(trace.damage)
	_earn(actor, 15 if Tactics.alive(target) else 60)


func _damage(unit: Dictionary, amount: int) -> int:
	var before: int = unit.hp
	var floor_hp := 1 if scenario.objective == "seal" and unit.id == scenario.boss and boss_phase > 0 else 0
	unit.hp = maxi(floor_hp, unit.hp - amount)
	var dealt := before - int(unit.hp)
	damage_dealt = damage_dealt or dealt > 0
	_emit("damage", unit.id, "%s perde %s PS." % [unit.name, dealt], dealt)
	if unit.id == scenario.boss and scenario.phase_hp > 0 and boss_phase == 0 and unit.hp <= scenario.phase_hp:
		_awaken_boss(unit)
		return dealt
	if unit.hp == 0 and before > 0:
		_emit("death", unit.id, "%s cade." % unit.name)
		var lower := revival_candidate(unit)
		if not lower.is_empty():
			var delay := revival_turns(unit)
			pending_revives[lower.id] = turn + delay
			var when := "al prossimo turno" if delay == 1 else "fra %d turni" % delay
			_emit("revive_pending", lower.id, "%s può tornare %s." % [lower.name, when], delay)
	return dealt


func revival_candidate(unit: Dictionary) -> Dictionary:
	if unit.rank < 1:
		return {}
	for lower: Dictionary in units.values():
		if lower.side == unit.side and lower.rank == unit.rank - 1 and lower.hp == 0 				and not lower.revived and not lower.banished and not pending_revives.has(lower.id):
			return lower
	return {}


func revival_turns(unit: Dictionary) -> int:
	if scenario.has("memorial_revival") and unit.side == "P" and unit.tradition == "mayakashi" and Tactics.in_zone(scenario, unit.pos):
		return int(scenario.memorial_revival)
	return 3


func ritual_passage() -> Dictionary:
	var bounds: Array = scenario.get("seals", {}).get("thaw", [])
	if bounds.is_empty() or not flags.get("severed", false):
		return {}
	var first := Tactics.grid_pos(bounds[0])
	var last := Tactics.grid_pos(bounds[1])
	var cells := {}
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if Tactics.terrain(scenario, cell).cost > 0:
				cells[cell] = true
	return cells


func _awaken_boss(unit: Dictionary) -> void:
	var before := unit.duplicate(true)
	boss_phase = 1
	var phase_form: String = scenario.get("phase_form", unit.form_name)
	if not phase_form.is_empty():
		unit.name = phase_form
		unit.transformed = true
	unit.hp = mini(unit.max_hp, int(scenario.get("phase_recovery", unit.max_hp)))
	unit.mana = unit.max_mana
	unit.strength += 3
	unit.defense += 2
	var width: int = scenario.rows[0].length()
	for y in range(scenario.rows.size()):
		for x in range(width):
			var cell := Vector2i(x, y)
			if (y % 4 == 1 or Tactics.manhattan(cell, unit.pos) <= 3) and Tactics.terrain(scenario, cell).cost > 0:
				ice[cell] = true
	boss_change = _form_change(before, unit)
	boss_change["type"] = "phase"
	boss_change["title"] = scenario.get("phase_title", "Nucleo del gelo")
	_emit("phase", unit.id, "%s · Il gelo invade la mappa." % unit.name, 1, boss_change)


func _use_skill(actor: Dictionary, target: Dictionary) -> void:
	var skill: Dictionary = scenario.abilities[actor.ability]
	actor.mana -= skill.mana
	_emit("skill", actor.id, "%s usa %s." % [actor.name, skill.name])
	match skill.effect:
		"transform": _transform(actor, skill.power)
		"heal": _heal(target, skill.power)
		"guard": _add_status(target, "guard", skill.duration)
		"fire", "frost":
			var power: int = skill.power + resonance_bonus(actor)
			for unit: Dictionary in units.values():
				if Tactics.alive(unit) and not Tactics.friendly(actor.side, unit.side) 						and Tactics.manhattan(target.pos, unit.pos) <= skill.radius:
					_damage(unit, power)
					if Tactics.alive(unit):
						_add_status(unit, "root" if skill.effect == "frost" else "burn", skill.duration)
	_earn(actor, 25)


func _transform(actor: Dictionary, power: int) -> void:
	var before := actor.duplicate(true)
	actor.name = next_form_name(actor)
	actor.transformed = true
	actor.ability = actor.form_ability
	actor.rank = actor.form_rank
	actor.strength += power
	actor.defense += 2
	actor.max_hp += 8
	actor.hp += 8
	_emit("transform", actor.id, "%s assume una nuova forma." % actor.name, int(before.transformed), _form_change(before, actor))


func _form_change(before: Dictionary, actor: Dictionary) -> Dictionary:
	return {"before": before, "after": actor.duplicate(true), "after_strike": strikes.size()}


func _banish(actor: Dictionary, target: Dictionary) -> void:
	actor.mana -= 2
	target.banished = true
	pending_revives.erase(target.id)
	if Tactics.friendly(actor.side, target.side):
		actor.strength += 2
		actor.defense += 2
		_heal(actor, 8)
		_emit("inherit", target.id, "%s eredita lo spirito di %s." % [actor.name, target.name])
	else:
		_earn(actor, 20)
		_emit("banish", target.id, "%s è stato purificato." % target.name)


func _add_status(unit: Dictionary, kind: String, duration: int) -> void:
	unit.status[kind] = maxi(unit.status.get(kind, 0), duration)


func _heal(unit: Dictionary, amount: int, reason: String = "") -> void:
	var recovered := mini(unit.max_hp - unit.hp, amount)
	unit.hp += recovered
	_emit("heal", unit.id, "%s recupera %s PS%s." % [unit.name, recovered, reason], recovered)


func _earn(unit: Dictionary, amount: int) -> void:
	if not Tactics.alive(unit):
		return
	unit.xp += amount
	while unit.xp >= 100:
		unit.xp -= 100
		unit.level += 1
		unit.max_hp += 3
		unit.hp += 3
		unit.strength += 1
		unit.defense += 1
		_emit("level", unit.id, "%s sale al livello %s." % [unit.name, unit.level])


func zone_status() -> int:
	var ally := false
	for unit: Dictionary in units.values():
		if not Tactics.alive(unit) or not Tactics.in_zone(scenario, unit.pos):
			continue
		if unit.side == "E":
			return 2
		ally = true
	return 1 if ally else 0


func _evacuate(unit: Dictionary) -> void:
	if scenario.objective == "evacuate" and unit.profile == "civilian" and unit.side == "A" 			and Tactics.alive(unit) and Tactics.in_zone(scenario, unit.pos):
		unit.acted = true
		unit.evacuated = true
		_emit("evacuate", unit.id, "%s è in salvo." % unit.name, rescued())


func rescued() -> int:
	var count := 0
	for unit: Dictionary in units.values():
		if unit.evacuated:
			count += 1
	return count


func hostile_count() -> int:
	var count := 0
	for unit: Dictionary in units.values():
		if unit.side == "E" and Tactics.alive(unit):
			count += 1
	return count


func upcoming() -> Dictionary:
	return _reinforcements.duplicate()


func _end_phase() -> void:
	match phase:
		"P":
			phase = "E"
			for unit: Dictionary in units.values():
				if unit.side == "A" and Tactics.alive(unit):
					phase = "A"
					break
		"A": phase = "E"
		"E":
			phase = "P"
			turn += 1
			_round_start()
	for unit: Dictionary in units.values():
		if not Tactics.alive(unit) or unit.side != phase:
			continue
		unit.moved = false
		unit.acted = false
		unit.mana = mini(unit.max_mana, unit.mana + (2 if is_night() and unit.tradition == "mayakashi" else 1))
		if phase != "E" and ice.has(unit.pos):
			_damage(unit, int(scenario.get("ice_damage", 5)))
		if not Tactics.alive(unit):
			continue
		if unit.tradition == "shiranui" and not is_night():
			unit.status.erase("burn")
		if unit.status.has("burn"):
			_damage(unit, 3)
		if unit.status.has("stun"):
			unit.acted = true
		for status: String in unit.status.keys():
			unit.status[status] -= 1
			if unit.status[status] <= 0:
				unit.status.erase(status)
		if Tactics.alive(unit) and unit.tradition == "shiranui" and scenario.rows[unit.pos.y][unit.pos.x] == "C" and unit.hp < unit.max_hp:
			_heal(unit, clampi(floori(unit.max_hp / 10.0), 1, 5), " all’altare")
	_arrivals()
	_emit("turn", phase, "%s · Turno %s" % [PHASE_NAMES[phase], turn], turn)


func _round_start() -> void:
	if scenario.objective == "ritual":
		if zone_status() == 1:
			ritual_progress += 1
			_emit("ritual", "*", "Il rito avanza: %s/%s." % [ritual_progress, int(scenario.goal_count)], ritual_progress)
		elif ritual_progress > 0:
			ritual_progress = 0
			_emit("ritual", "*", "Il rito si interrompe.")
	if scenario.objective == "escape_duo":
		ice.merge(_advancing_ice(turn))
		_emit("ice_advance", "*", "Il gelo avanza di due righe da sud.", turn)


func upcoming_ice() -> Dictionary:
	return _advancing_ice(turn + 1) if scenario.objective == "escape_duo" and outcome == "playing" else {}


func _advancing_ice(round_number: int) -> Dictionary:
	var cells := {}
	var height: int = scenario.rows.size()
	for y in range(maxi(0, height - 2 * (round_number - 1)), height):
		for x in range(scenario.rows[0].length()):
			var cell := Vector2i(x, y)
			if not ice.has(cell) and Tactics.terrain(scenario, cell).cost > 0:
				cells[cell] = true
	return cells


func _arrivals() -> void:
	for id: String in pending_revives.keys():
		var unit: Dictionary = units[id]
		if unit.banished or unit.revived or Tactics.alive(unit):
			pending_revives.erase(id)
		elif unit.side == phase and turn >= pending_revives[id]:
			var cell := _nearest_empty(unit.pos)
			if cell.x >= 0:
				unit.pos = cell
				unit.revived = true
				unit.hp = maxi(1, floori(unit.max_hp / 3.0))
				unit.status.clear()
				unit.acted = true
				unit.moved = true
				pending_revives.erase(id)
				_emit("revive", id, "%s ritorna." % unit.name, unit.hp)
	if phase != "E":
		return
	for definition: Dictionary in scenario.units:
		if not _reinforcements.has(definition.id) or _reinforcements[definition.id] > turn:
			continue
		var cell := _nearest_empty(Tactics.grid_pos(definition.pos))
		if cell.x >= 0:
			var unit := _make_unit(definition, {}, _difficulty)
			unit.pos = cell
			unit.acted = true
			unit.moved = true
			units[unit.id] = unit
			_reinforcements.erase(unit.id)
			_emit("reinforcement", unit.id, "%s arriva come rinforzo." % unit.name, turn)


func _nearest_empty(from: Vector2i) -> Vector2i:
	var blocked := Tactics.occupied(units)
	var best := Vector2i(-1, -1)
	var distance := 9999
	for y in range(scenario.rows.size()):
		for x in range(scenario.rows[0].length()):
			var cell := Vector2i(x, y)
			var steps := Tactics.manhattan(from, cell)
			if steps < distance and not blocked.has(cell) and Tactics.terrain(scenario, cell).cost > 0:
				distance = steps
				best = cell
	return best


func _protected() -> Array:
	return [scenario.hero] + scenario.protect


func _all_at_exit() -> bool:
	for id: String in _protected():
		if not Tactics.alive(units[id]) or not Tactics.in_zone(scenario, units[id].pos):
			return false
	return true


func _foes_left() -> bool:
	if hostile_count() > 0 or not _reinforcements.is_empty():
		return true
	for id: String in pending_revives:
		if units[id].side == "E":
			return true
	return false


func _check_outcome() -> void:
	for id: String in _protected():
		if not Tactics.alive(units[id]):
			_finish("defeat", "%s è cadut%s." % [units[id].name, "a" if id in ["squire", "yoko"] else "o"])
			return
	var won := false
	match scenario.objective:
		"rout":
			won = not _foes_left()
			if scenario.has("require_transform"):
				won = won and units[scenario.require_transform].transformed
		"survive": won = turn > scenario.goal_count or not _foes_left()
		"escape": won = _all_at_exit()
		"escape_duo":
			if turn > scenario.goal_count:
				_finish("defeat", "Il varco si è chiuso.")
				return
			won = _all_at_exit() and not _foes_left()
		"ritual": won = ritual_progress >= scenario.goal_count
		"evacuate":
			var can_save := 0
			for unit: Dictionary in units.values():
				if unit.profile == "civilian" and (Tactics.alive(unit) or unit.evacuated):
					can_save += 1
			if can_save < scenario.goal_count:
				_finish("defeat", "Troppi civili sono caduti.")
				return
			won = rescued() >= scenario.goal_count and (phase != "A" or rescued() == can_save)
			if won:
				flags["rescued"] = rescued()
		"seal": won = flags.get("sealed", false)
		"boss": won = not Tactics.alive(units[scenario.boss])
	if won:
		_finish("victory", "Obiettivo completato.")
	elif turn > scenario.turn_limit:
		_finish("defeat", "Tempo scaduto.")


func _finish(result: String, message: String) -> void:
	outcome = result
	pending_revives.clear()
	_emit(result, "*", message)


func objective() -> String:
	match scenario.objective:
		"survive":
			return "Resisti fino all’alba · %s/%s turni" % [mini(turn - 1, scenario.goal_count), int(scenario.goal_count)]
		"escape": return "Porta %s all’uscita dorata" % units[scenario.hero].name
		"escape_duo": return "Apri il varco con Yoko e Squire · turno %s/%s · %s echi" % [turn, int(scenario.goal_count), hostile_count()]
		"ritual": return "Presidia il sigillo · %s/%s turni" % [ritual_progress, int(scenario.goal_count)]
		"evacuate": return "Scorta i civili · %s/%s in salvo" % [rescued(), int(scenario.goal_count)]
		"seal":
			var boss: Dictionary = units[scenario.boss]
			if boss_phase == 0 or boss_reveal_pending():
				if boss_phase > 0:
					return "%s · Il nucleo sta cedendo" % boss_change.before.name
				return "Indebolisci %s · proteggi Squire e Yoko" % boss.name
			if not flags.get("severed", false):
				return "%s · Recidi il legame con Squire al sigillo" % boss.name
			var threshold: int = scenario.seals.weak_hp
			if boss.hp > threshold:
				return "Indebolisci il nucleo per Yoko · %d PS → %d o meno" % [boss.hp, threshold]
			return "Porta Yoko al nucleo dorato e spezzalo"
		"boss": return "Sconfiggi %s" % units[scenario.boss].name
	if scenario.has("require_transform") and not units[scenario.require_transform].transformed:
		var actor: Dictionary = units[scenario.require_transform]
		return "Risveglia %s con %s · %s avversari" % [next_form_name(actor), actor.name, hostile_count()]
	return "Libera il campo · %s avversari" % hostile_count()
