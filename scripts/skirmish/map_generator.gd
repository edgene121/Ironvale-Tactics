extends RefCounted
## Lays out a random battlefield from a seed. Two noise fields decide where the
## ground rises into hills and sinks into marsh and water, a cellular automaton
## grows woods into clumps, and a few ruined walls are scattered between the
## lines. Both deployment zones are then cleared and joined by the cheapest
## route, breaching walls and fording water where it must, so that every cell
## the generator hands out can be walked to from the company's side.
##
## The same seed always gives the same map.

const Grid := preload("res://scripts/battle_grid.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const SkirmishRules := preload("res://scripts/data/skirmish_rules.gd")

const MIN_SIZE := Vector2i(12, 9)
## Columns at each side where a force sets up.
const ZONE_DEPTH := 3
## Noise thresholds. Simplex noise without fractal layers spans about -1 to 1.
const WATER_LEVEL := 0.55
const MARSH_LEVEL := 0.42
const HILL_LEVEL := 0.5
## Open ground this dry grows long grass, which burns.
const GRASS_LEVEL := -0.25
const NOISE_FREQUENCY := 0.13
## Share of open ground seeded with trees before the woods are smoothed.
const FOREST_SEED_CHANCE := 0.45
const SMOOTHING_PASSES := 4
## Trees appear on open ground with at least this many wooded neighbours...
const FOREST_BIRTH := 5
## ...and survive with at least this many.
const FOREST_SURVIVAL := 3
const MAX_RUINS := 3
const SHRINE_CHANCE := 0.5
## Price of breaking through a blocked cell when joining the two sides.
const BREACH_COST := 6
const NEIGHBOURS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]


## A finished map and what is known about getting around it.
class Layout:
	var size: Vector2i
	var rows: PackedStringArray = []
	## Where each side gathers, on the middle row of its edge.
	var player_anchor: Vector2i
	var enemy_anchor: Vector2i
	## Every cell a hero can walk to from the player anchor, as {cell: true}.
	var reachable := {}
	## Where each side starts on a map drawn in the editor; empty on a
	## generated one, whose sides start along their edges.
	var player_zone: Array[Vector2i] = []
	var enemy_zone: Array[Vector2i] = []

	## Reachable cells whose column lies within [first, last], in reading order.
	func reachable_columns(first: int, last: int) -> Array[Vector2i]:
		var result: Array[Vector2i] = []
		for y in size.y:
			for x in range(maxi(first, 0), mini(last + 1, size.x)):
				if reachable.has(Vector2i(x, y)):
					result.append(Vector2i(x, y))
		return result

	## Share of the map covered by `symbol`, from 0 to 1.
	func coverage(symbol: String) -> float:
		var count := 0
		for row in rows:
			count += row.count(symbol)
		return float(count) / (size.x * size.y)


var _rules: SkirmishRules
var _terrain: Dictionary
## Role -> symbol, copied from the rules for brevity.
var _symbols: Dictionary
## Cells dry enough for long grass, by index, from the last ground laid.
var _dry := {}


func _init(rules: SkirmishRules, terrain_table: Dictionary) -> void:
	_rules = rules
	_terrain = terrain_table
	_symbols = rules.terrain


func generate(seed_value: int) -> Layout:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var layout := Layout.new()
	layout.size = Vector2i(
		rng.randi_range(MIN_SIZE.x, MissionDef.MAX_SIZE.x), rng.randi_range(MIN_SIZE.y, MissionDef.MAX_SIZE.y)
	)
	@warning_ignore("integer_division")
	var middle := layout.size.y / 2
	layout.player_anchor = Vector2i(0, middle)
	layout.enemy_anchor = Vector2i(layout.size.x - 1, middle)
	var cells := _lay_ground(rng, layout.size)
	_grow_forest(rng, cells, layout.size)
	_raise_ruins(rng, cells, layout.size)
	_place_shrine(rng, cells, layout.size)
	_clear_zones(cells, layout.size)
	_join(cells, layout.size, layout.player_anchor, layout.enemy_anchor)
	_grow_grass(cells)
	for y in layout.size.y:
		layout.rows.append("".join(PackedStringArray(cells.slice(y * layout.size.x, (y + 1) * layout.size.x))))
	var grid := Grid.new(layout.rows, _terrain)
	layout.reachable = grid.search(layout.player_anchor, 1 << 20, "foot")
	return layout


## Open ground, hills, marsh and water from two independent noise fields.
func _lay_ground(rng: RandomNumberGenerator, size: Vector2i) -> Array[String]:
	var height := _noise(rng.randi())
	var damp := _noise(rng.randi())
	_dry.clear()
	var cells: Array[String] = []
	cells.resize(size.x * size.y)
	for y in size.y:
		for x in size.x:
			var wet := damp.get_noise_2d(x, y)
			if wet < GRASS_LEVEL:
				_dry[y * size.x + x] = true
			var role := "open"
			if wet > WATER_LEVEL:
				role = "water"
			elif wet > MARSH_LEVEL:
				role = "marsh"
			elif height.get_noise_2d(x, y) > HILL_LEVEL:
				role = "hill"
			cells[y * size.x + x] = _symbols[role]
	return cells


static func _noise(noise_seed: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.frequency = NOISE_FREQUENCY
	return noise


## Scatters trees on open ground and lets them settle into woods: a cell is
## wooded next round when enough of its eight neighbours are.
func _grow_forest(rng: RandomNumberGenerator, cells: Array[String], size: Vector2i) -> void:
	var open: String = _symbols["open"]
	var wooded := {}
	for i in cells.size():
		if cells[i] == open and rng.randf() < FOREST_SEED_CHANCE:
			wooded[i] = true
	for _pass in SMOOTHING_PASSES:
		var next := {}
		for i in cells.size():
			if cells[i] != open:
				continue
			var around := _wooded_neighbours(wooded, i, size)
			if around >= FOREST_BIRTH or (wooded.has(i) and around >= FOREST_SURVIVAL):
				next[i] = true
		wooded = next
	for i: int in wooded:
		cells[i] = _symbols["forest"]


## Open ground left on the dry side turns to long grass.
func _grow_grass(cells: Array[String]) -> void:
	for i: int in _dry:
		if cells[i] == _symbols["open"]:
			cells[i] = _symbols["grass"]


static func _wooded_neighbours(wooded: Dictionary, index: int, size: Vector2i) -> int:
	@warning_ignore("integer_division")
	var cell := Vector2i(index % size.x, index / size.x)
	var count := 0
	for offset in NEIGHBOURS:
		var other := cell + offset
		if other.x >= 0 and other.y >= 0 and other.x < size.x and other.y < size.y:
			if wooded.has(other.y * size.x + other.x):
				count += 1
	return count


## Short lengths of wall in no man's land, never across water.
func _raise_ruins(rng: RandomNumberGenerator, cells: Array[String], size: Vector2i) -> void:
	for _ruin in rng.randi_range(0, MAX_RUINS):
		var direction := Vector2i.RIGHT if rng.randf() < 0.5 else Vector2i.DOWN
		var cell := Vector2i(
			rng.randi_range(ZONE_DEPTH + 1, size.x - ZONE_DEPTH - 2), rng.randi_range(1, size.y - 2)
		)
		for step in rng.randi_range(2, 4):
			var at := cell + direction * step
			if at.x >= size.x - ZONE_DEPTH or at.y >= size.y:
				break
			var index := at.y * size.x + at.x
			if cells[index] != _symbols["water"] and cells[index] != _symbols["marsh"]:
				cells[index] = _symbols["wall"]


## Sometimes a shrine near the centre, worth fighting over.
func _place_shrine(rng: RandomNumberGenerator, cells: Array[String], size: Vector2i) -> void:
	if rng.randf() >= SHRINE_CHANCE:
		return
	@warning_ignore("integer_division")
	var x := rng.randi_range(size.x / 2 - 2, size.x / 2 + 1)
	var y := rng.randi_range(1, size.y - 2)
	cells[y * size.x + x] = _symbols["shrine"]


## Nothing blocks a deployment zone, so each is one walkable block.
func _clear_zones(cells: Array[String], size: Vector2i) -> void:
	for y in size.y:
		for x in size.x:
			if x < ZONE_DEPTH or x >= size.x - ZONE_DEPTH:
				_open_up(cells, y * size.x + x)


## Opens the cheapest route from `start` to `goal`, where crossing a blocked
## cell costs `BREACH_COST` and turns it walkable.
func _join(cells: Array[String], size: Vector2i, start: Vector2i, goal: Vector2i) -> void:
	var cost := {start: 0}
	var came_from := {start: start}
	var frontier: Array[Vector2i] = [start]
	while not frontier.is_empty():
		var current := _pop_cheapest(frontier, cost)
		if current == goal:
			break
		for direction in Grid.DIRECTIONS:
			var next: Vector2i = current + direction
			if next.x < 0 or next.y < 0 or next.x >= size.x or next.y >= size.y:
				continue
			var step: int = _terrain[cells[next.y * size.x + next.x]].costs.get("foot", BREACH_COST)
			var total: int = cost[current] + step
			if cost.has(next) and cost[next] <= total:
				continue
			cost[next] = total
			came_from[next] = current
			if not frontier.has(next):
				frontier.append(next)
	var cell := goal
	while came_from.has(cell) and came_from[cell] != cell:
		_open_up(cells, cell.y * size.x + cell.x)
		cell = came_from[cell]


static func _pop_cheapest(frontier: Array[Vector2i], cost: Dictionary) -> Vector2i:
	var best := 0
	for i in range(1, frontier.size()):
		if cost[frontier[i]] < cost[frontier[best]]:
			best = i
	return frontier.pop_at(best)


## Water becomes a marshy ford and anything else impassable becomes open ground.
func _open_up(cells: Array[String], index: int) -> void:
	if not _terrain[cells[index]].costs.is_empty():
		return
	cells[index] = _symbols["marsh"] if cells[index] == _symbols["water"] else _symbols["open"]
