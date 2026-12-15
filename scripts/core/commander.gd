extends RefCounted

const Tactics = preload("res://scripts/core/tactics.gd")
const Battle = preload("res://scripts/core/battle.gd")


static func choose(battle: Battle, story_choice: int = 0) -> Dictionary:
	var page := battle.dialogue()
	if not page.is_empty():
		return Battle.command("advance") if page.choices.is_empty() else Battle.command("choose", "", "", Vector2i.ZERO, story_choice)
	var guide := battle.lesson()
	if not guide.is_empty():
		return Battle.command(guide.action, guide.actor, guide.target, Tactics.grid_pos(guide.pos))
	if battle.phase == "A" and battle.scenario.has("escort"):
		var plans := escort_plan(battle)
		if not plans.is_empty():
			var id: String = plans.keys().front()
			var path: Array[Vector2i] = plans[id].path
			return Battle.command("move", id, "", path[-1]) if path.size() > 1 else Battle.command("wait", id)
	for actor: Dictionary in battle.units.values():
		if actor.side == battle.phase and Tactics.alive(actor) and not actor.acted and not actor.status.has("stun"):
			return _best_for(battle, actor)
	return Battle.command("endturn")


static func escort_plan(battle: Battle) -> Dictionary:
	var scenario := battle.scenario
	if not scenario.has("escort") or battle.phase == "E" or battle.outcome != "playing":
		return {}
	var occupied := Tactics.occupied(battle.units)
	var line_of_defense := occupied.duplicate()
	for unit: Dictionary in battle.units.values():
		# Predict the enemy's reach without counting the civilians or Dakki as a fixed defense.
		if unit.side == "A" and Tactics.alive(unit):
			line_of_defense.erase(unit.pos)
	var exposed := battle.enemy_area(line_of_defense)
	var goal := Tactics.grid_pos(scenario.goal)
	var radius: int = scenario.goal_radius
	var exits: Array[Vector2i] = []
	for y in range(goal.y - radius, goal.y + radius + 1):
		for x in range(goal.x - radius, goal.x + radius + 1):
			var cell := Vector2i(x, y)
			if Tactics.inside(scenario, cell) and Tactics.in_zone(scenario, cell) and Tactics.terrain(scenario, cell).cost > 0:
				exits.append(cell)
	var distances := Tactics.distance_field(scenario, exits)
	var plans := {}
	for civilian: Dictionary in battle.units.values():
		if civilian.profile != "civilian" or civilian.side != "A" or not Tactics.alive(civilian):
			continue
		if civilian.status.has("stun") or (battle.phase == "A" and civilian.acted):
			continue
		var projected := civilian.duplicate()
		if battle.phase == "P":
			projected.moved = false
			projected.acted = false
			if projected.status.get("root", 0) == 1:
				projected.status = projected.status.duplicate()
				projected.status.erase("root")
		var moves := Tactics.reachable(scenario, occupied, projected)
		var destination: Vector2i = civilian.pos
		var remaining: int = distances.get(destination, 999)
		var best := INF
		for cell: Vector2i in moves:
			var distance: int = distances.get(cell, 999)
			if distance >= remaining:
				continue
			var score: float = distance + moves[cell] * 0.01
			if distance > 0 and exposed.has(cell):
				score += scenario.escort.danger_cost
			if score < best:
				best = score
				destination = cell
		var safe := Tactics.in_zone(scenario, destination)
		plans[civilian.id] = {"path": Tactics.movement_path(scenario, moves, destination),
			"evacuates": safe, "exposed": not safe and exposed.has(destination)}
		occupied.erase(civilian.pos)
		if not safe:
			occupied[destination] = civilian.id
	return plans


static func _best_for(battle: Battle, actor: Dictionary) -> Dictionary:
	var scenario := battle.scenario
	var moves := battle.walkable(actor.id)
	var choice := Battle.command("wait", actor.id)
	var best := 0.0
	if actor.profile == "civilian":
		var exit := Tactics.grid_pos(scenario.goal)
		var paths := Tactics.distance_field(scenario, [exit])
		var distance: int = paths.get(actor.pos, 999)
		for cell: Vector2i in moves:
			var score: float = distance - paths.get(cell, 999) - moves[cell] * 0.01
			if cell != actor.pos and score > best:
				best = score
				choice = Battle.command("move", actor.id, "", cell)
		return choice

	var available := battle.actions(actor.id)
	var mission_goal := _mission_goal(battle, actor)
	var mission_paths := {}
	if mission_goal.x >= 0:
		mission_paths = Tactics.distance_field(scenario, [mission_goal])
	if available.has("sever"):
		return Battle.command("sever", actor.id)
	if available.has("seal"):
		return Battle.command("seal", actor.id)
	if available.has("transform") or (available.has("skill") and scenario.abilities[actor.ability].effect == "transform"):
		return Battle.command("transform" if available.has("transform") else "skill", actor.id, actor.id)

	if available.has("item"):
		var score := mini(15, actor.max_hp - actor.hp) * 1.7
		if actor.hp * 2 < actor.max_hp:
			score += 15
		if score > best:
			best = score
			choice = Battle.command("item", actor.id)

	for target_id: String in battle.targets(actor.id, "banish"):
		var score := 14.0
		if battle.pending_revives.has(target_id):
			score = 52.0
		if score > best:
			best = score
			choice = Battle.command("banish", actor.id, target_id)

	for target_id: String in battle.targets(actor.id, "skill"):
		var score := _skill_score(battle, actor, battle.units[target_id])
		if score > best:
			best = score
			choice = Battle.command("skill", actor.id, target_id)

	var hostile: Array[Dictionary] = []
	for other: Dictionary in battle.units.values():
		if Tactics.alive(other) and not Tactics.friendly(actor.side, other.side):
			if scenario.objective == "seal" and actor.side == "P" and battle.boss_phase > 0 \
					and other.id == scenario.boss and other.hp <= scenario.seals.weak_hp:
				continue
			hostile.append(other)
	var old_distance := _nearest(actor.pos, hostile)
	for cell: Vector2i in moves:
		var projected := actor.duplicate()
		projected.pos = cell
		var attack := 0.0
		var exposure := 0.0
		for target: Dictionary in hostile:
			var preview := battle.forecast(projected, target)
			if not preview.is_empty():
				var score := _attack_score(preview, target, actor, scenario.objective)
				attack = maxf(score, attack)
				if cell == actor.pos and score + 5.0 > best:
					best = score + 5.0
					choice = Battle.command("attack", actor.id, target.id)
			if cell != actor.pos:
				var reply := battle.forecast(target, projected)
				if not reply.is_empty():
					exposure += reply.damage * reply.hit / 100.0
		if cell == actor.pos:
			continue
		var improvement: int = old_distance - _nearest(cell, hostile)
		var score: float = attack + 2.8 * improvement - exposure * 0.28 			+ Tactics.terrain(scenario, cell).defense * 1.2 - moves[cell] * 0.13
		if mission_goal.x >= 0:
			score += 14.0 * (mission_paths.get(actor.pos, 999) - mission_paths.get(cell, 999))
			if scenario.objective == "ritual":
				if Tactics.in_zone(scenario, cell):
					score += 25.0
				elif Tactics.in_zone(scenario, actor.pos):
					score -= 100.0
		if battle.ice.has(cell) and battle.phase == "P":
			score -= 19.0
		if score > best:
			best = score
			choice = Battle.command("move", actor.id, "", cell)
	return choice


static func _nearest(point: Vector2i, hostile: Array[Dictionary]) -> int:
	var distance := 999
	for foe in hostile:
		distance = mini(distance, Tactics.manhattan(point, foe.pos))
	return distance


static func _mission_goal(battle: Battle, actor: Dictionary) -> Vector2i:
	if actor.side != "P":
		return Vector2i(-1, -1)
	var scenario := battle.scenario
	if scenario.objective == "ritual":
		if Tactics.in_zone(scenario, actor.pos):
			return actor.pos
		if battle.zone_status() != 1 and actor.id == scenario.hero:
			return Tactics.grid_pos(scenario.goal)
	if scenario.objective in ["escape", "escape_duo"] and (actor.id == scenario.hero or actor.id in scenario.protect):
		if scenario.objective == "escape" or battle.hostile_count() == 0:
			return Tactics.grid_pos(scenario.goal) if not Tactics.in_zone(scenario, actor.pos) else actor.pos
	if scenario.objective == "seal" and battle.boss_phase > 0 and actor.id in ["squire", "yoko"]:
		if actor.id == "yoko" or not battle.flags.get("severed", false):
			return Tactics.grid_pos(scenario.seals[actor.id])
	return Vector2i(-1, -1)


static func _attack_score(preview: Dictionary, target: Dictionary, actor: Dictionary, objective: String) -> float:
	var expected: float = preview.damage * preview.strikes * preview.hit / 100.0
	var reply: Dictionary = preview.counter
	var threat: float = reply.get("damage", 0) * reply.get("hit", 0) / 100.0
	var score := expected * 2.1 - threat * (1.3 if actor.profile == "defensive" else 0.7)
	if expected >= target.hp:
		score += 48.0
	if target.role == "Healer":
		score += 6.0
	if objective == "evacuate" and actor.side == "E" and target.profile == "civilian":
		score += 26.0
	return score


static func _skill_score(battle: Battle, actor: Dictionary, target: Dictionary) -> float:
	var ability: Dictionary = battle.scenario.abilities[actor.ability]
	match ability.effect:
		"heal": return 2.8 * mini(ability.power, target.max_hp - target.hp)
		"guard": return 9.0
		"fire", "frost":
			var score := 0.0
			for unit: Dictionary in battle.units.values():
				if Tactics.alive(unit) and not Tactics.friendly(actor.side, unit.side) 						and Tactics.manhattan(target.pos, unit.pos) <= ability.radius:
					score += 2.5 * mini(ability.power, unit.hp)
					if ability.power >= unit.hp:
						score += 30.0
			return score
	return 0.0
