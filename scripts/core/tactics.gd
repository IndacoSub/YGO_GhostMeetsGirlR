extends RefCounted

const NEIGHBORS = [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
const TRIANGLE = {"sword": "axe", "axe": "lance", "lance": "sword"}


static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func grid_pos(pair: Array) -> Vector2i:
	return Vector2i(int(pair[0]), int(pair[1]))


static func inside(scenario: Dictionary, point: Vector2i) -> bool:
	return point.x >= 0 and point.y >= 0 and point.y < scenario.rows.size() and point.x < scenario.rows[0].length()


static func terrain(scenario: Dictionary, point: Vector2i) -> Dictionary:
	return scenario.terrain[scenario.rows[point.y][point.x]]


static func alive(unit: Dictionary) -> bool:
	return not unit.is_empty() and unit.hp > 0 and not unit.evacuated


static func friendly(a: String, b: String) -> bool:
	return (a == "E") == (b == "E")


static func occupied(units: Dictionary) -> Dictionary:
	var cells := {}
	for unit: Dictionary in units.values():
		if alive(unit):
			cells[unit.pos] = unit.id
	return cells


static func reachable(scenario: Dictionary, blocked: Dictionary, unit: Dictionary) -> Dictionary:
	var start: Vector2i = unit.pos
	var cost := {start: 0}
	if unit.moved or unit.acted or unit.status.has("root") or unit.status.has("stun"):
		return cost
	var budget: int = unit.move
	var buckets: Array[Array] = []
	for total in range(budget + 1):
		buckets.append([])
	buckets[0].append(start)
	for total in range(budget + 1):
		for point: Vector2i in buckets[total]:
			if cost[point] != total:
				continue
			for delta: Vector2i in NEIGHBORS:
				var next := point + delta
				if not inside(scenario, next) or blocked.has(next):
					continue
				var step: int = terrain(scenario, next).cost
				var candidate := total + step
				if step > 0 and candidate <= budget and candidate < cost.get(next, budget + 1):
					cost[next] = candidate
					buckets[candidate].append(next)
	return cost


static func movement_path(scenario: Dictionary, costs: Dictionary, finish: Vector2i) -> Array[Vector2i]:
	if not costs.has(finish):
		return []
	var point := finish
	var path: Array[Vector2i] = [finish]
	while int(costs[point]) > 0:
		var remaining: int = int(costs[point]) - int(terrain(scenario, point).cost)
		var current := point
		for direction: Vector2i in NEIGHBORS:
			var previous := point + direction
			if costs.get(previous, -1) == remaining:
				point = previous
				path.push_front(point)
				break
		if point == current:
			return []
	return path


static func range_zone(scenario: Dictionary, origins: Array, minimum: int, maximum: int) -> Dictionary:
	var cells := {}
	for origin: Vector2i in origins:
		for y in range(origin.y - maximum, origin.y + maximum + 1):
			for x in range(origin.x - maximum, origin.x + maximum + 1):
				var point := Vector2i(x, y)
				if not cells.has(point) and inside(scenario, point) and terrain(scenario, point).cost > 0 \
						and in_range(scenario, origin, point, minimum, maximum):
					cells[point] = true
	return cells


static func distance_field(scenario: Dictionary, seeds: Array[Vector2i]) -> Dictionary:
	var queue := seeds.duplicate()
	var steps := {}
	for seed: Vector2i in seeds:
		steps[seed] = 0
	var head := 0
	while head < queue.size():
		var point: Vector2i = queue[head]
		head += 1
		for delta: Vector2i in NEIGHBORS:
			var next := point + delta
			if not steps.has(next) and inside(scenario, next) and terrain(scenario, next).cost > 0:
				steps[next] = steps[point] + 1
				queue.append(next)
	return steps


static func in_zone(scenario: Dictionary, point: Vector2i) -> bool:
	return scenario.has("goal") and manhattan(grid_pos(scenario.goal), point) <= scenario.goal_radius


static func has_line(scenario: Dictionary, start: Vector2i, finish: Vector2i) -> bool:
	var point := start
	var dx := absi(finish.x - start.x)
	var dy := -absi(finish.y - start.y)
	var x_step := 1 if start.x < finish.x else -1
	var y_step := 1 if start.y < finish.y else -1
	var error := dx + dy
	while point != finish:
		var doubled := 2 * error
		if doubled >= dy:
			error += dy
			point.x += x_step
		if doubled <= dx:
			error += dx
			point.y += y_step
		if point != finish and terrain(scenario, point).blocks_sight:
			return false
	return true


static func in_range(scenario: Dictionary, a: Vector2i, b: Vector2i, minimum: int, maximum: int) -> bool:
	var distance := manhattan(a, b)
	return distance >= minimum and distance <= maximum and has_line(scenario, a, b)


static func hit_values(ground: Dictionary, attacker: Dictionary, defender: Dictionary,
		weapon: Dictionary, defender_weapon: Dictionary, night: bool, fixed: bool, resonance: int) -> Dictionary:
	var advantage := 0
	if TRIANGLE.get(weapon.kind) == defender_weapon.kind:
		advantage = 1
	elif TRIANGLE.get(defender_weapon.kind) == weapon.kind:
		advantage = -1
	var affinity := 0
	if (night and attacker.tradition == "mayakashi") or (not night and attacker.tradition == "shiranui"):
		affinity = 2
	var defense: int = defender.defense + ground.defense + (4 if defender.status.has("guard") else 0)
	var power: int = attacker.strength + weapon.power + 2 * advantage + affinity + resonance
	if attacker.status.has("burn"):
		power -= 2
	return {
		"damage": maxi(0, power - defense),
		"hit": 100 if fixed else clampi(weapon.hit + advantage * 15 + attacker.speed - defender.speed - ground.evasion, 0, 100),
		"crit": 0 if fixed else clampi(weapon.crit + floori(attacker.speed / 3.0) - floori(defender.speed / 4.0), 0, 100),
		"strikes": 2 if attacker.speed >= defender.speed + 4 else 1,
	}
