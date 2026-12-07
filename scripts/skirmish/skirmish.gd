extends RefCounted
## One generated battle. The seed alone decides the ground and the objective;
## the seed, difficulty and company together decide the foes. The result is an
## ordinary mission, written out the way data/missions files are and checked by
## the same reader, so a battle from it follows every rule a campaign one does.

const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const Character := preload("res://scripts/character.gd")
const CustomMap := preload("res://scripts/skirmish/custom_map.gd")
const Defs := preload("res://scripts/data/defs.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const MapGenerator := preload("res://scripts/skirmish/map_generator.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const Reader := preload("res://scripts/data/data_reader.gd")
const Records := preload("res://scripts/skirmish/records.gd")
const SkirmishRules := preload("res://scripts/data/skirmish_rules.gd")

## Most heroes that take the field.
const MAX_HEROES := 6
const MAX_ENEMIES := 10
## Squad points an even fight sets against each hero.
const POINTS_PER_HERO := 4
const SURVIVE_TURNS := Vector2i(5, 7)
## Reinforcements in a "survive" fight arrive on these turns, if still in time.
const WAVE_TURNS: Array[int] = [3, 5]
## Turns allowed beyond a brisk march to the goal in a "reach" fight.
const REACH_SPARE_TURNS := 4
## How far a hero is reckoned to march in a turn, when setting a turn limit.
const MARCH_PER_TURN := 4
## Offsets that keep the squad's random stream apart from the map's.
const SQUAD_STREAM := 7919
const DIFFICULTY_STREAM := 104729
const OBJECT_STREAM := 15485863
## Chance of each kind of object being placed, and how many traps at most.
const CHEST_CHANCE := 0.75
const BALLISTA_CHANCE := 0.5
const LADDER_CHANCE := 0.6
const MAX_TRAPS := 2
## A chest holds this share of the battle's gold, and one consumable.
const CHEST_GOLD_PERCENT := 40

var data: GameData
var seed_text: String
var seed_value: int
var difficulty: SkirmishRules.Difficulty
## The company that fights. When `practice` is set it is a stand-in whose
## progress is thrown away.
var company: Campaign
var practice: bool
var layout: MapGenerator.Layout
## The map drawn in the editor that the battle is fought on, or null for a
## generated one.
var custom: CustomMap
var mission: MissionDef
## Problems the mission reader found, which would be a generator fault.
var errors: Array[String] = []

var _map_rng := RandomNumberGenerator.new()
var _squad_rng := RandomNumberGenerator.new()
## Objects have a stream of their own, so maps from before them keep their foes.
var _object_rng := RandomNumberGenerator.new()
var _taken := {}


## With `drawn`, the battle is fought on that map; the seed still draws the
## foes, the objective and the weather.
func _init(
	game_data: GameData, text: String, chosen: SkirmishRules.Difficulty, fighters: Campaign, stand_in := false,
	drawn: CustomMap = null
) -> void:
	data = game_data
	seed_text = text.strip_edges()
	seed_value = seed_from_text(seed_text)
	difficulty = chosen
	company = fighters
	practice = stand_in
	custom = drawn
	if custom != null:
		layout = custom.to_layout(data.terrain)
	else:
		layout = MapGenerator.new(data.skirmish_rules, data.terrain).generate(seed_value)
	# The map generator used its own stream; this one carries on from the seed
	# for everything else that belongs to the ground, such as the objective.
	_map_rng.seed = seed_value + 1
	var difficulty_index := data.skirmish_rules.difficulties.find(difficulty)
	_squad_rng.seed = seed_value * SQUAD_STREAM + difficulty_index * DIFFICULTY_STREAM + level()
	_object_rng.seed = seed_value * OBJECT_STREAM
	mission = MissionDef.new(
		"", Reader.new(_describe(), "skirmish %s" % seed_text, errors), data.terrain, data.classes, data.items,
		data.weather, data.commanders, data.object_rules
	)
	for problem in errors:
		push_error("Skirmish generator: " + problem)


## Numbers are used as they are; any other text stands for its hash.
static func seed_from_text(text: String) -> int:
	var clean := text.strip_edges()
	return clean.to_int() if clean.is_valid_int() else clean.hash()


## How many heroes take the field: no more than the heroes' zone holds.
func party_size() -> int:
	var room := layout.player_zone.size() if not layout.player_zone.is_empty() else MAX_HEROES
	return mini(company.roster.size(), mini(MAX_HEROES, room))


## The level enemies are made at: the heroes' average, moved by the difficulty.
func level() -> int:
	var total := 0
	for i in party_size():
		total += company.roster[i].level
	var average := roundi(float(total) / maxi(party_size(), 1))
	return clampi(average + difficulty.level, 1, Character.MAX_LEVEL)


func create_battle() -> Battle:
	return company.battle_for(mission)


## What the best record of this fight is kept under.
func record_key() -> String:
	return Records.key_for(custom.name if custom != null else "", seed_text, difficulty.id)


func finish(battle: Battle) -> Campaign.Report:
	return company.finish_skirmish(battle, mission)


## The mission as a data/missions entry.
func _describe() -> Dictionary:
	var source := {
		"name": "%s %s" % [custom.name if custom != null else "Skirmish", seed_text],
		"briefing": _briefing(),
		"map": Array(layout.rows),
		"deployment": _deployment(),
		"reward": {"gold": difficulty.gold},
	}
	var objective := _draw_objective()
	var goal := Vector2i(-1, -1)
	if objective == "reach":
		goal = _goal()
		_taken[goal] = true
	# Placed before the foes, so that the difficulty never moves them. A drawn
	# map has the objects it was drawn with.
	var objects: Array = []
	if custom != null:
		objects = custom.objects.duplicate(true)
		for entry: Dictionary in objects:
			_taken[Vector2i(entry["at"][0], entry["at"][1])] = true
	elif data.object_rules != null:
		objects = _objects()
	var enemies: Array = []
	if objective == "defeat_leader":
		enemies.append(_leader())
	enemies.append_array(_squad(_budget() - _leader_cost(enemies), objective))
	source["enemies"] = enemies
	source["objective"] = _objective(objective, goal, source["deployment"][0])
	if objective == "survive":
		source["reinforcements"] = _waves(source["objective"]["turns"])
	# Drawn last, so that the weather never changes the rest of the battle.
	var sky := _draw_weather()
	if sky != SkirmishRules.CLEAR:
		source["weather"] = sky
	var temperaments := data.commanders.keys()
	temperaments.sort()
	if not temperaments.is_empty():
		source["commander"] = temperaments[_map_rng.randi_range(0, temperaments.size() - 1)]
	if not objects.is_empty():
		source["objects"] = objects
	return source


## A few objects in the ground between the lines: a chest worth the detour,
## traps the enemy has laid, a ballista on their side and a ladder over a
## ruined wall. Nothing is put where a hero starts or on the goal, and foes are
## placed around what is put down.
func _objects() -> Array:
	var result: Array = []
	var used := _taken
	@warning_ignore("integer_division")
	var thirds := Vector2i(layout.size.x / 3, layout.size.x * 2 / 3)
	var middle := _free_cells(thirds.x, thirds.y, used)
	if not middle.is_empty() and _object_rng.randf() < CHEST_CHANCE:
		var cell := _pick(middle, used)
		var chest := {"type": "chest", "at": [cell.x, cell.y]}
		@warning_ignore("integer_division")
		chest["gold"] = maxi(difficulty.gold * CHEST_GOLD_PERCENT / 100, 10)
		var supplies := _consumables()
		if not supplies.is_empty():
			chest["items"] = {supplies[_object_rng.randi_range(0, supplies.size() - 1)]: 1}
		result.append(chest)
	for i in _object_rng.randi_range(0, MAX_TRAPS):
		var spots := _free_cells(thirds.x, thirds.y, used)
		if spots.is_empty():
			break
		var cell := _pick(spots, used)
		result.append({"type": "trap", "at": [cell.x, cell.y], "team": "enemy"})
	if _object_rng.randf() < BALLISTA_CHANCE:
		var posts := _free_cells(thirds.y + 1, layout.size.x - 2, used)
		if not posts.is_empty():
			var cell := _pick(posts, used)
			result.append({"type": "ballista", "at": [cell.x, cell.y]})
	if _object_rng.randf() < LADDER_CHANCE:
		var walls := _climbable_walls()
		if not walls.is_empty():
			var cell := walls[_object_rng.randi_range(0, walls.size() - 1)]
			result.append({"type": "ladder", "at": [cell.x, cell.y], "team": "player"})
	return result


## Reachable cells in columns `first` to `last` that hold nothing yet, and
## that someone on foot can walk.
func _free_cells(first: int, last: int, used: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell in layout.reachable_columns(first, last):
		var ground: Defs.TerrainDef = data.terrain[layout.rows[cell.y][cell.x]]
		if not used.has(cell) and ground.cost_for("foot") > 0:
			result.append(cell)
	return result


func _pick(cells: Array[Vector2i], used: Dictionary) -> Vector2i:
	var cell := cells[_object_rng.randi_range(0, cells.size() - 1)]
	used[cell] = true
	return cell


## Item ids of consumables, in a fixed order.
func _consumables() -> Array[String]:
	var result: Array[String] = []
	for id: String in data.items:
		if data.items[id].slot == "consumable":
			result.append(id)
	result.sort()
	return result


## Wall cells with reachable ground on both their left and right, where a
## ladder gives the company a short cut.
func _climbable_walls() -> Array[Vector2i]:
	var wall := _symbol("wall")
	var result: Array[Vector2i] = []
	for y in layout.size.y:
		for x in range(1, layout.size.x - 1):
			if layout.rows[y][x] != wall:
				continue
			if layout.reachable.has(Vector2i(x - 1, y)) and layout.reachable.has(Vector2i(x + 1, y)):
				result.append(Vector2i(x, y))
	return result


func _briefing() -> String:
	var ground := "Open fields"
	if layout.coverage(_symbol("water")) + layout.coverage(_symbol("marsh")) > 0.22:
		ground = "Wet lowland, slow going through the marsh"
	elif layout.coverage(_symbol("forest")) > 0.25:
		ground = "Thick woods that favour the defender"
	elif layout.coverage(_symbol("hill")) > 0.15:
		ground = "Broken hill country"
	if layout.coverage(_symbol("shrine")) > 0.0:
		ground += ", with a shrine between the lines"
	return "%s, %d by %d. %s difficulty: foes around level %d." % [
		ground, layout.size.x, layout.size.y, difficulty.name, level(),
	]


func _symbol(role: String) -> String:
	return data.skirmish_rules.terrain[role]


## The heroes line up along their own edge, nearest the middle row first, or
## in the zone drawn for them.
func _deployment() -> Array:
	var cells := layout.reachable_columns(0, MapGenerator.ZONE_DEPTH - 1)
	if not layout.player_zone.is_empty():
		cells = layout.player_zone.duplicate()
	var middle := layout.player_anchor.y
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var a_key := a.x * 100 + absi(a.y - middle)
		var b_key := b.x * 100 + absi(b.y - middle)
		return a_key < b_key or (a_key == b_key and a.y < b.y)
	)
	var result: Array = []
	for cell in cells.slice(0, party_size()):
		result.append([cell.x, cell.y])
		_taken[cell] = true
	return result


func _draw_objective() -> String:
	var weights: Dictionary = data.skirmish_rules.objectives
	var total := 0
	for kind: String in weights:
		total += weights[kind]
	var roll := _map_rng.randi_range(1, total)
	for kind: String in weights:
		roll -= weights[kind]
		if roll <= 0:
			return kind
	return "rout"


func _draw_weather() -> String:
	var weights: Dictionary = data.skirmish_rules.weather
	var total := 0
	for sky: String in weights:
		total += weights[sky]
	if total <= 0:
		return SkirmishRules.CLEAR
	var roll := _map_rng.randi_range(1, total)
	for sky: String in weights:
		roll -= weights[sky]
		if roll <= 0:
			return sky
	return SkirmishRules.CLEAR


## A cell near the far edge, or in the foes' zone, for a "reach" fight.
func _goal() -> Vector2i:
	var cells := layout.reachable_columns(layout.size.x - 2, layout.size.x - 1)
	if not layout.enemy_zone.is_empty():
		cells = layout.enemy_zone
	return cells[_map_rng.randi_range(0, cells.size() - 1)]


func _objective(kind: String, goal: Vector2i, first_hero: Array) -> Dictionary:
	match kind:
		"survive":
			return {"type": kind, "turns": _map_rng.randi_range(SURVIVE_TURNS.x, SURVIVE_TURNS.y)}
		"reach":
			var grid := Grid.new(layout.rows, data.terrain)
			var start := Vector2i(first_hero[0], first_hero[1])
			var walk: int = grid.search(start, 1 << 20, "foot")[goal]["cost"]
			var limit := ceili(float(walk) / MARCH_PER_TURN) + REACH_SPARE_TURNS
			return {"type": kind, "cell": [goal.x, goal.y], "turn_limit": limit}
	return {"type": kind}


## Squad points to spend on enemies.
func _budget() -> int:
	@warning_ignore("integer_division")
	return maxi(POINTS_PER_HERO * party_size() * difficulty.strength / 100, 1)


func _leader_cost(enemies: Array) -> int:
	if enemies.is_empty():
		return 0
	return data.skirmish_rules.leaders[enemies[0]["class"]]


## The leader stands deepest in the enemy lines and waits there.
func _leader() -> Dictionary:
	var choices: Array = data.skirmish_rules.leaders.keys()
	var id: String = choices[_squad_rng.randi_range(0, choices.size() - 1)]
	var cells := _enemy_cells(data.classes[id].starting_move_type())
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x > b.x)
	var cell := cells[0]
	_taken[cell] = true
	return {"class": id, "level": level(), "at": [cell.x, cell.y], "behavior": "guard", "leader": true}


## Troops bought at random from what the budget allows, always at least one.
func _squad(budget: int, objective: String) -> Array:
	var costs: Dictionary = data.skirmish_rules.troops
	var picks: Array[String] = []
	var left := budget
	while picks.size() < MAX_ENEMIES:
		var affordable: Array = costs.keys().filter(func(id: String) -> bool: return costs[id] <= left)
		if affordable.is_empty():
			break
		var id: String = affordable[_squad_rng.randi_range(0, affordable.size() - 1)]
		picks.append(id)
		left -= costs[id]
	if picks.is_empty():
		picks.append(_cheapest(costs))
	var result: Array = []
	for id in picks:
		var cells := _enemy_cells(data.classes[id].starting_move_type())
		if cells.is_empty():
			break
		var cell := cells[_squad_rng.randi_range(0, cells.size() - 1)]
		_taken[cell] = true
		result.append({"class": id, "level": level(), "at": [cell.x, cell.y], "behavior": _behavior(objective)})
	return result


static func _cheapest(costs: Dictionary) -> String:
	var best := ""
	for id: String in costs:
		if best == "" or costs[id] < costs[best]:
			best = id
	return best


## Defenders of a goal tend to stay put; elsewhere some wait to be found.
func _behavior(objective: String) -> String:
	match objective:
		"reach":
			return "guard" if _squad_rng.randf() < 0.5 else "aggressive"
		"rout":
			return "guard" if _squad_rng.randf() < 0.25 else "aggressive"
	return "aggressive"


## Free cells in the enemy's half, or zone, where a unit of `move_type` can stand.
func _enemy_cells(move_type: String) -> Array[Vector2i]:
	@warning_ignore("integer_division")
	var cells := layout.reachable_columns(layout.size.x / 2 + 1, layout.size.x - 1)
	if not layout.enemy_zone.is_empty():
		cells = layout.enemy_zone
	var result: Array[Vector2i] = []
	result.assign(cells.filter(func(cell: Vector2i) -> bool:
		var ground: Defs.TerrainDef = data.terrain[layout.rows[cell.y][cell.x]]
		return not _taken.has(cell) and ground.cost_for(move_type) > 0
	))
	return result


## Waves come in from the enemy's edge. They may share cells with units that
## have moved on, as the battle finds them room when they arrive.
func _waves(turns: int) -> Array:
	var edge := layout.reachable_columns(layout.size.x - 1, layout.size.x - 1)
	if not layout.enemy_zone.is_empty():
		edge = layout.enemy_zone
	var result: Array = []
	for turn in WAVE_TURNS:
		if turn > turns:
			continue
		var spawns: Array = []
		@warning_ignore("integer_division")
		var count := 1 + party_size() / 3
		for i in count:
			var id: String = _cheapest(data.skirmish_rules.troops) if i == 0 else _random_troop()
			# A rider cannot come in through the marsh, though others can.
			var move_type: String = data.classes[id].starting_move_type()
			var room := edge.filter(func(spot: Vector2i) -> bool:
				return data.terrain[layout.rows[spot.y][spot.x]].cost_for(move_type) > 0
			)
			if room.is_empty():
				continue
			var cell: Vector2i = room[_squad_rng.randi_range(0, room.size() - 1)]
			spawns.append({"class": id, "level": level(), "at": [cell.x, cell.y]})
		result.append({"turn": turn, "enemies": spawns})
	return result


func _random_troop() -> String:
	var ids: Array = data.skirmish_rules.troops.keys()
	return ids[_squad_rng.randi_range(0, ids.size() - 1)]
