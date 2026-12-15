extends RefCounted

const Battle = preload("res://scripts/core/battle.gd")

const CHAPTER_COUNT := 10
const TACTICAL_REVISION := 4
const ONBOARDING_REVISION := 5
const VERSION := ONBOARDING_REVISION
const LEGACY_GUIDE_LIMIT := {1: 3, 3: 2}
const SAVE_PATH := "user://campaign.json"
const DIFFICULTIES := ["easy", "normal", "hard"]

var chapter := 1
var difficulty := "normal"
var standalone := false
var flags := {}
var career := {}
var battle: Battle
var earlier_dialogue: Array[Dictionary] = []
var _chapter_version := VERSION


static func load_chapter(number: int, chapter_version: int = VERSION) -> Dictionary:
	if number < 1 or number > CHAPTER_COUNT:
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/chapter%02d.json" % number))
	if not parsed is Dictionary:
		return {}
	if chapter_version < VERSION:
		for dialogue: Dictionary in parsed.dialogues:
			dialogue.lines = dialogue.lines.filter(func(line: Dictionary) -> bool:
				return int(line.get("since_save_version", 1)) <= chapter_version)
			for line: Dictionary in dialogue.lines:
				if chapter_version >= int(line.get("text_since_save_version", TACTICAL_REVISION)):
					continue
				if line.has("earlier_text"):
					line.text = line.earlier_text
				if line.has("earlier_speaker"):
					line.speaker = line.earlier_speaker
		parsed.units = parsed.units.filter(func(unit: Dictionary) -> bool:
			return int(unit.get("since_save_version", 1)) <= chapter_version)
	if chapter_version < TACTICAL_REVISION:
		match number:
			5:
				parsed.erase("escort")
				parsed.weapons.ashbolt.power = 5
			6: parsed.erase("memorial_revival")
			10:
				parsed.seals.erase("thaw")
				parsed.erase("phase_form")
				parsed.erase("phase_title")
	return parsed


func start(number: int, mode: String, practice := false) -> bool:
	chapter = number
	difficulty = mode if mode in DIFFICULTIES else "normal"
	standalone = practice
	flags.clear()
	career.clear()
	earlier_dialogue.clear()
	return retry()


func retry() -> bool:
	var data := load_chapter(chapter)
	if data.is_empty():
		return false
	if standalone:
		var levels: Dictionary = data.get("practice_levels", {})
		for id: String in levels:
			career[id] = {"level": int(levels[id]), "xp": 0}
	_chapter_version = VERSION
	battle = Battle.new(data, flags, career, difficulty)
	return true


func advance() -> bool:
	if standalone or chapter == CHAPTER_COUNT or battle.outcome != "victory" or not battle.dialogue().is_empty():
		return false
	return _enter_next_chapter()


func skip_chapter() -> bool:
	if battle == null or chapter >= CHAPTER_COUNT:
		return false
	if standalone:
		return start(chapter + 1, difficulty, true)
	return _enter_next_chapter()


func _enter_next_chapter() -> bool:
	var next := load_chapter(chapter + 1)
	if next.is_empty():
		return false
	flags = battle.flags.duplicate(true)
	for tag: String in ["severed", "sealed"]:
		flags.erase(tag)
	if battle.scenario.era != next.era:
		career.clear()
	else:
		for unit: Dictionary in battle.units.values():
			if unit.side == "P" and unit.hp > 0:
				career[unit.id] = {"level": unit.level, "xp": unit.xp}
	for entry: Dictionary in battle.dialogue_history():
		entry["chapter"] = chapter
		earlier_dialogue.append(entry)
	chapter += 1
	_chapter_version = VERSION
	battle = Battle.new(next, flags, career, difficulty)
	return true


func save_data() -> Dictionary:
	return {
		"version": _chapter_version, "chapter": chapter, "difficulty": difficulty,
		"standalone": standalone, "flags": flags, "career": career, "orders": battle.history,
		"guide_limit": battle.guide_limit(), "earlier_dialogue": earlier_dialogue,
	}


func restore(data: Variant) -> String:
	if not data is Dictionary or not _number(data.get("version")) or int(data.version) < 1 or int(data.version) > VERSION:
		return "Salvataggio non riconosciuto."
	if not data.get("orders") is Array or not data.get("flags") is Dictionary or not data.get("career") is Dictionary:
		return "Salvataggio incompleto."
	if data.orders.size() > 20000 or data.get("difficulty") not in DIFFICULTIES or not _number(data.get("chapter")):
		return "Salvataggio non valido."
	var number := int(data.get("chapter", 0))
	var saved_version := int(data.version)
	var scenario := load_chapter(number, saved_version)
	if scenario.is_empty():
		return "Capitolo non disponibile."
	var past: Variant = data.get("earlier_dialogue", [])
	if not past is Array or past.size() > 20000:
		return "Registro dialoghi non valido."
	var earlier: Array[Dictionary] = []
	for entry in past:
		if not entry is Dictionary or not _number(entry.get("chapter")) or entry.chapter < 1 or entry.chapter >= number \
				or not entry.get("speaker") is String or not entry.get("text") is String or not entry.get("choice", "") is String:
			return "Voce del registro dialoghi non valida."
		var record: Dictionary = entry.duplicate(true)
		record["chapter"] = int(entry.chapter)
		earlier.append(record)
	var limit: Variant = LEGACY_GUIDE_LIMIT.get(number, 0) if saved_version == 1 else data.get("guide_limit")
	if not _number(limit) or limit < 0 or limit > scenario.lessons.size():
		return "Progresso della guida non valido."
	scenario.guided_commands = int(limit)
	for record in data.career.values():
		if not record is Dictionary or not record.has_all(["level", "xp"]):
			return "Carriera danneggiata."
		if not _number(record.level) or not _number(record.xp) or record.level < 1 or record.xp < 0 or record.xp > 99:
			return "Carriera non valida."
	var restored := Battle.new(scenario, data.flags, data.career, data.difficulty)
	for order in data.orders:
		if not order is Dictionary or not order.has_all(["action", "actor", "target", "pos", "choice"]):
			return "Sequenza di comandi danneggiata."
		if not order.action is String or not order.actor is String or not order.target is String or not _number(order.choice):
			return "Comando malformato."
		if not order.pos is Array or order.pos.size() != 2 or not _number(order.pos[0]) or not _number(order.pos[1]):
			return "Coordinate del comando non valide."
		var canonical := Battle.command(order.action, order.actor, order.target,
			Vector2i(int(order.pos[0]), int(order.pos[1])), int(order.choice))
		if not restored.execute(canonical).is_empty():
			return "Il salvataggio contiene un comando incompatibile."
	_chapter_version = VERSION
	if number == 1 and saved_version < ONBOARDING_REVISION:
		_chapter_version = saved_version
	elif saved_version < TACTICAL_REVISION and number in [5, 6, 10]:
		# Preserve the rules and dialogue length used by the recorded orders of an active chapter.
		_chapter_version = maxi(2, saved_version)
		if number == CHAPTER_COUNT and restored.boss_phase == 0:
			# The new finale rules only take effect after Notte Infinita awakens.
			restored.scenario = load_chapter(number)
			restored.scenario.guided_commands = int(limit)
			_chapter_version = VERSION
	chapter = number
	difficulty = data.difficulty
	standalone = bool(data.get("standalone", false))
	flags = data.flags.duplicate(true)
	career = data.career.duplicate(true)
	earlier_dialogue = earlier
	battle = restored
	return ""


static func _number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floor(value))


func save() -> Error:
	var temp := SAVE_PATH + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(save_data()))
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	var original := ProjectSettings.globalize_path(SAVE_PATH)
	var backup := original + ".bak"
	if FileAccess.file_exists(original):
		error = DirAccess.copy_absolute(original, backup)
		if error != OK:
			return error
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), original)


func load_save() -> String:
	if FileAccess.file_exists(SAVE_PATH):
		var error := restore(JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH)))
		if error.is_empty() or not FileAccess.file_exists(SAVE_PATH + ".bak"):
			return error
	if FileAccess.file_exists(SAVE_PATH + ".bak"):
		return restore(JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH + ".bak")))
	return "Nessun salvataggio disponibile."
