extends RefCounted
## Terrain data and movement search for a rectangular battle map.

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

## Movement cost per terrain symbol. A symbol that is missing here is impassable.
const MOVE_COST := {".": 1, "f": 2, "h": 2}
const DEFENSE_BONUS := {".": 0, "f": 2, "h": 1}

var width := 0
var height := 0
var _rows: PackedStringArray = []


func _init(rows: PackedStringArray) -> void:
	assert(not rows.is_empty(), "A map needs at least one row")
	_rows = rows
	height = rows.size()
	width = rows[0].length()
	for row in rows:
		assert(row.length() == width, "All map rows must have the same length")


func contains(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func terrain_at(cell: Vector2i) -> String:
	return _rows[cell.y][cell.x]


func is_passable(cell: Vector2i) -> bool:
	return contains(cell) and MOVE_COST.has(terrain_at(cell))


func defense_at(cell: Vector2i) -> int:
	return DEFENSE_BONUS.get(terrain_at(cell), 0)


## Cheapest routes from `start` costing at most `budget`.
## Returns {cell: {"cost": int, "from": Vector2i}}. Cells in `blocked` cannot be entered.
func search(start: Vector2i, budget: int, blocked: Dictionary = {}) -> Dictionary:
	var found := {start: {"cost": 0, "from": start}}
	var frontier: Array[Vector2i] = [start]
	while not frontier.is_empty():
		var best := 0
		for i in range(1, frontier.size()):
			if found[frontier[i]]["cost"] < found[frontier[best]]["cost"]:
				best = i
		var current: Vector2i = frontier.pop_at(best)
		for direction in DIRECTIONS:
			var next: Vector2i = current + direction
			if not is_passable(next) or blocked.has(next):
				continue
			var cost: int = found[current]["cost"] + MOVE_COST[terrain_at(next)]
			if cost > budget:
				continue
			if found.has(next) and found[next]["cost"] <= cost:
				continue
			found[next] = {"cost": cost, "from": current}
			if not frontier.has(next):
				frontier.append(next)
	return found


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
