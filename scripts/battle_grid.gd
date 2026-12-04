extends RefCounted
## Terrain layout and movement search for a rectangular battle map.

const Defs := preload("res://scripts/data/defs.gd")

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var width := 0
var height := 0
var _rows: PackedStringArray = []
var _terrain := {}


func _init(rows: PackedStringArray, terrain_table: Dictionary) -> void:
	assert(not rows.is_empty(), "A map needs at least one row")
	_rows = rows
	_terrain = terrain_table
	height = rows.size()
	width = rows[0].length()
	for row in rows:
		assert(row.length() == width, "All map rows must have the same length")


func contains(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func terrain_at(cell: Vector2i) -> Defs.TerrainDef:
	return _terrain[_rows[cell.y][cell.x]]


## Cost of entering `cell`, or 0 when this move type cannot go there.
func move_cost(cell: Vector2i, move_type: String) -> int:
	if not contains(cell):
		return 0
	return terrain_at(cell).costs.get(move_type, 0)


func is_passable(cell: Vector2i, move_type: String) -> bool:
	return move_cost(cell, move_type) > 0


func defense_at(cell: Vector2i) -> int:
	return terrain_at(cell).defense


func healing_at(cell: Vector2i) -> int:
	return terrain_at(cell).heal


## Cells on the map whose distance from `center` is within [near, far].
func cells_within(center: Vector2i, near: int, far: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(maxi(center.y - far, 0), mini(center.y + far + 1, height)):
		for x in range(maxi(center.x - far, 0), mini(center.x + far + 1, width)):
			var gap := distance(center, Vector2i(x, y))
			if gap >= near and gap <= far:
				result.append(Vector2i(x, y))
	return result


## Cheapest routes from `start` costing at most `budget`.
## Returns {cell: {"cost": int, "from": Vector2i}}. Cells in `blocked` cannot be entered.
func search(start: Vector2i, budget: int, move_type: String, blocked: Dictionary = {}) -> Dictionary:
	var found := {start: {"cost": 0, "from": start}}
	var frontier: Array[Vector2i] = [start]
	var cost_of := func(cell: Vector2i) -> int: return found[cell]["cost"]
	while not frontier.is_empty():
		var current := _pop_cheapest(frontier, cost_of)
		for direction in DIRECTIONS:
			var next: Vector2i = current + direction
			var step := move_cost(next, move_type)
			if step == 0 or blocked.has(next):
				continue
			var cost: int = found[current]["cost"] + step
			if cost > budget or (found.has(next) and found[next]["cost"] <= cost):
				continue
			found[next] = {"cost": cost, "from": current}
			if not frontier.has(next):
				frontier.append(next)
	return found


## Walking cost from every cell to the nearest goal. `goals` maps a cell to the
## cost it starts with, so some goals can be made less attractive than others.
func distance_field(goals: Dictionary, move_type: String, blocked: Dictionary = {}) -> Dictionary:
	var field := {}
	var frontier: Array[Vector2i] = []
	for goal: Vector2i in goals:
		if is_passable(goal, move_type) and not blocked.has(goal):
			field[goal] = float(goals[goal])
			frontier.append(goal)
	var cost_of := func(cell: Vector2i) -> float: return field[cell]
	while not frontier.is_empty():
		var current := _pop_cheapest(frontier, cost_of)
		# Walking from a neighbour to here means paying to enter this cell.
		var cost: float = field[current] + move_cost(current, move_type)
		for direction in DIRECTIONS:
			var previous: Vector2i = current + direction
			if not is_passable(previous, move_type) or blocked.has(previous):
				continue
			if field.get(previous, INF) <= cost:
				continue
			field[previous] = cost
			if not frontier.has(previous):
				frontier.append(previous)
	return field


static func _pop_cheapest(frontier: Array[Vector2i], cost_of: Callable) -> Vector2i:
	var best := 0
	for i in range(1, frontier.size()):
		if cost_of.call(frontier[i]) < cost_of.call(frontier[best]):
			best = i
	return frontier.pop_at(best)


## Rebuilds the route to `target` from a search result, including both ends.
func path_to(found: Dictionary, target: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not found.has(target):
		return path
	var current := target
	path.append(current)
	while found[current]["from"] != current:
		current = found[current]["from"]
		path.push_front(current)
	return path


static func distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)
