extends RefCounted
## One map with its combatants, goal and rewards, parsed from data/missions.

const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")
const EventDef := preload("res://scripts/data/event_def.gd")
const MapObject := preload("res://scripts/map_object.gd")
const ObjectRules := preload("res://scripts/data/object_rules.gd")
const Objective := preload("res://scripts/objective.gd")
const Reader := preload("res://scripts/data/data_reader.gd")
const Unit := preload("res://scripts/unit.gd")

const MAX_SIZE := Vector2i(16, 12)
const BEHAVIORS: Array[String] = ["aggressive", "guard", "hold"]


## Where and how one enemy enters the battle.
class Spawn:
	## Template; each battle works on its own copy.
	var character: Character
	var cell: Vector2i
	var behavior: String
	var is_leader: bool
	## Later forms, for a foe that rises again when struck down.
	var phases: Array[Unit.Phase] = []
	## A campaign flag that must be set, or must not be, for the foe to appear.
	var requires := ""
	var unless := ""

	func appears(flags: Dictionary) -> bool:
		return (requires == "" or flags.has(requires)) and (unless == "" or not flags.has(unless))


## Enemies that arrive at the start of a player turn.
class Wave:
	var turn: int
	var spawns: Array[Spawn] = []


var id: String
var name: String
var briefing: String
var rows: PackedStringArray = []
## Cells taken by the party, in roster order.
var deployment: Array[Vector2i] = []
var enemies: Array[Spawn] = []
var waves: Array[Wave] = []
var objective := Objective.new()
## Turns a quick victory takes, for medals: given as `par`, or reckoned from
## the objective and the width of the map.
var par := 0
var reward_gold := 0
## Item -> number awarded.
var reward_items := {}
var recruits: Array[Character] = []
## Campaign flags set by winning, which later missions may look at.
var sets_flags: Array[String] = []
## The weather the battle is fought in, or null for none in particular.
var weather: Defs.WeatherDef
## The enemy commander's temperament, or null for an even-handed one.
var commander: Defs.CommanderDef
## Scripted moments: talk, reinforcements, new goals, gates that open.
var events: Array[EventDef] = []
## Levers, chests, traps, ballistae and ladders, as each battle starts them.
var objects: Array[MapObject] = []


func _init(
	mission_id: String, reader: Reader, terrain: Dictionary, classes: Dictionary, items: Dictionary,
	weather_table: Dictionary = {}, commander_table: Dictionary = {}, object_rules: ObjectRules = null
) -> void:
	var errors_before := reader.error_count()
	id = mission_id
	name = reader.text("name")
	briefing = reader.text("briefing")
	_read_map(reader, terrain)
	deployment = reader.cells("deployment")
	for entry: Reader in reader.children("enemies"):
		enemies.append(_read_spawn(entry, classes, items))
	for entry: Reader in reader.children("reinforcements", []):
		var wave := Wave.new()
		wave.turn = entry.integer("turn")
		if wave.turn < 2:
			entry.error("reinforcements arrive on turn 2 at the earliest")
		for unit: Reader in entry.children("enemies"):
			wave.spawns.append(_read_spawn(unit, classes, items))
		entry.finish()
		waves.append(wave)
	objective.read(reader.child("objective"))
	par = reader.integer("par", _usual_par())
	if par < 1:
		reader.error("'par' must be at least 1")
	var reward := reader.child("reward", {}) as Reader
	reward_gold = reward.integer("gold", 0)
	reward_items = read_stock(reward, "items", items)
	for entry: Reader in reward.children("recruits", []):
		recruits.append(read_character(entry, classes, items))
		entry.finish()
	reward.finish()
	sets_flags = reader.strings("sets", [])
	var sky := reader.choice("weather", weather_table.keys(), "")
	weather = weather_table.get(sky)
	commander = commander_table.get(reader.choice("commander", commander_table.keys(), ""))
	for entry: Reader in reader.children("events", []):
		events.append(EventDef.new(entry, _read_spawn.bind(classes, items)))
	for entry: Reader in reader.children("objects", []):
		if object_rules == null:
			entry.error("objects need the rules in data/objects.json")
		var placed := MapObject.new()
		placed.read(entry, items, terrain, object_rules)
		objects.append(placed)
	reader.finish()
	_name_enemies()
	if reader.error_count() == errors_before:
		_validate_positions(reader, terrain)
		_validate_events(reader, terrain)
		for problem in object_problems(rows, deployment, objects, terrain):
			reader.error(problem)


## Reads who a character is. A name is required unless `default_name` is given.
## The class is null when it was unknown. The caller finishes the reader.
static func read_identity(reader: Reader, classes: Dictionary, default_name: Variant = null) -> Character:
	var definition: Defs.ClassDef = classes.get(reader.choice("class", classes.keys()))
	var level := reader.integer("level", 1)
	if level < 1:
		reader.error("'level' must be at least 1")
	var character := Character.new(reader.text("name", default_name), definition, level)
	if definition != null and definition.advances_from != "":
		character.promoted_at = reader.integer("promoted_at", Character.PROMOTION_LEVEL)
		if character.promoted_at < Character.PROMOTION_LEVEL or character.promoted_at > level:
			reader.error("'promoted_at' must be between %d and the level" % Character.PROMOTION_LEVEL)
	return character


## An identity plus equipment. Slots not mentioned hold the class's usual kit.
static func read_character(
	reader: Reader, classes: Dictionary, items: Dictionary, default_name: Variant = null
) -> Character:
	var character := read_identity(reader, classes, default_name)
	if character.class_def != null and reader.has("equipment"):
		var chosen := character.class_def.read_equipment(reader.child("equipment") as Reader, items)
		character.equipment.merge(chosen, true)
	return character


## Reads an optional {item id: count} object as {item: count}.
static func read_stock(reader: Reader, key: String, items: Dictionary) -> Dictionary:
	var result := {}
	var counts := reader.int_map(key, items.keys(), {})
	for id: String in counts:
		if counts[id] < 1:
			reader.error("'%s.%s' must be at least 1" % [key, id])
		result[items[id]] = counts[id]
	return result


## Enemies on the field, in waves and brought by events.
func all_spawns() -> Array[Spawn]:
	var result := enemies.duplicate()
	for wave in waves:
		result.append_array(wave.spawns)
	for event in events:
		for effect in event.effects_of("reinforce"):
			result.append_array(effect.spawns)
	return result


func _read_map(reader: Reader, terrain: Dictionary) -> void:
	for row in reader.strings("map"):
		rows.append(row)
	if rows.is_empty():
		reader.error("the map is empty")
		return
	if rows[0].length() > MAX_SIZE.x or rows.size() > MAX_SIZE.y:
		reader.error("maps are limited to %d by %d" % [MAX_SIZE.x, MAX_SIZE.y])
	for row in rows:
		if row.length() != rows[0].length():
			reader.error("all map rows must have the same length")
		for symbol in row:
			if not terrain.has(symbol):
				reader.error("unknown terrain '%s'" % symbol)


func _read_spawn(reader: Reader, classes: Dictionary, items: Dictionary) -> Spawn:
	var spawn := Spawn.new()
	spawn.character = read_character(reader, classes, items, "")
	spawn.cell = reader.cell("at")
	spawn.behavior = reader.choice("behavior", BEHAVIORS, "aggressive")
	spawn.is_leader = reader.boolean("leader")
	spawn.requires = reader.text("if", "")
	spawn.unless = reader.text("unless", "")
	for entry: Reader in reader.children("phases", []):
		var form := read_character(entry, classes, items, "")
		spawn.phases.append(Unit.Phase.new(form, entry.text("announce", "")))
		entry.finish()
	reader.finish()
	return spawn


## Gives unnamed enemies their class name, lettered when there are several.
func _name_enemies() -> void:
	var unnamed := all_spawns().filter(
		func(spawn: Spawn) -> bool: return spawn.character.name == "" and spawn.character.class_def != null
	)
	var totals := {}
	for spawn: Spawn in unnamed:
		totals[spawn.character.class_def] = totals.get(spawn.character.class_def, 0) + 1
	var used := {}
	for spawn: Spawn in unnamed:
		var definition: Variant = spawn.character.class_def
		var index: int = used.get(definition, 0)
		used[definition] = index + 1
		var suffix := " " + String.chr(65 + index) if totals[definition] > 1 else ""
		spawn.character.name = definition.name + suffix
	for spawn in all_spawns():
		for phase in spawn.phases:
			if phase.character.name == "":
				phase.character.name = spawn.character.name


func _validate_positions(reader: Reader, terrain: Dictionary) -> void:
	var taken := {}
	for cell in deployment:
		_check_standing(reader, terrain, cell, "foot", taken)
	for spawn in enemies:
		_check_standing(reader, terrain, spawn.cell, spawn.character.class_def.starting_move_type(), taken)
	for wave in waves:
		# Later arrivals may share cells with units that have since moved on.
		for spawn in wave.spawns:
			_check_standing(reader, terrain, spawn.cell, spawn.character.class_def.starting_move_type(), {})
	_check_objective(reader, terrain, objective)


## A goal to reach must be ground a hero can stand on, and a leader to defeat
## must exist somewhere in the mission.
func _check_objective(reader: Reader, terrain: Dictionary, goal: Objective) -> void:
	if goal.kind == "reach":
		_check_standing(reader, terrain, goal.cell, "foot", {})
	if goal.kind == "defeat_leader" and not all_spawns().any(
		func(spawn: Spawn) -> bool: return spawn.is_leader
	):
		reader.error("the objective needs an enemy marked as leader")


## One object to a cell, each on ground that suits it: ladders against walls
## that cannot be broken, everything else on ground a hero can walk. The map
## editor checks its maps with this too.
static func object_problems(
	map_rows: PackedStringArray, starts: Array[Vector2i], placed_objects: Array[MapObject], terrain: Dictionary
) -> Array[String]:
	var problems: Array[String] = []
	var bounds := Rect2i(Vector2i.ZERO, Vector2i(map_rows[0].length(), map_rows.size()))
	var used := {}
	for placed in placed_objects:
		var where := "the %s at %s" % [placed.kind, placed.cell]
		if not bounds.has_point(placed.cell):
			problems.append("%s is outside the map" % where)
			continue
		if used.has(placed.cell):
			problems.append("%s shares its cell with another object" % where)
		used[placed.cell] = true
		var ground: Defs.TerrainDef = terrain[map_rows[placed.cell.y][placed.cell.x]]
		if placed.kind == "ladder":
			if not ground.costs.is_empty() or ground.durability > 0:
				problems.append("%s must stand against a wall that cannot be broken" % where)
		elif ground.cost_for("foot") == 0:
			problems.append("%s must be on ground a hero can walk" % where)
		for cell in placed.cells:
			if not bounds.has_point(cell):
				problems.append("%s changes %s, outside the map" % [where, cell])
		if placed.kind == "trap" and starts.has(placed.cell):
			problems.append("%s is under a hero's starting place" % where)
	return problems


## Events must name things that exist: cells on the map, terrain, foes, and
## flags some other event sets.
func _validate_events(reader: Reader, terrain: Dictionary) -> void:
	var ids := {}
	var flags := {}
	var names := {}
	for spawn in all_spawns():
		names[spawn.character.name] = true
	for event in events:
		if ids.has(event.id):
			reader.error("two events are called '%s'" % event.id)
		ids[event.id] = true
		for effect in event.effects_of("set"):
			flags[effect.flag] = true
	var bounds := Rect2i(Vector2i.ZERO, Vector2i(rows[0].length(), rows.size()))
	for event in events:
		var trigger := event.trigger
		var where := "event '%s'" % event.id
		if trigger.kind == "enters" and not bounds.encloses(trigger.area):
			reader.error("%s: the area goes off the map" % where)
		if trigger.kind == "falls" and not names.has(trigger.unit_name):
			reader.error("%s: no enemy is called '%s'" % [where, trigger.unit_name])
		if trigger.kind == "flag" and not flags.has(trigger.flag):
			reader.error("%s: no event sets the flag '%s'" % [where, trigger.flag])
		for effect in event.effects:
			match effect.kind:
				"reinforce":
					for spawn: Spawn in effect.spawns:
						_check_standing(reader, terrain, spawn.cell, spawn.character.class_def.starting_move_type(), {})
				"objective":
					_check_objective(reader, terrain, effect.objective)
				"terrain":
					if not terrain.has(effect.symbol):
						reader.error("%s: unknown terrain '%s'" % [where, effect.symbol])
					for cell in effect.cells:
						if not bounds.has_point(cell):
							reader.error("%s: %s is outside the map" % [where, cell])
				"orders":
					for unit_name in effect.units:
						if not names.has(unit_name):
							reader.error("%s: no enemy is called '%s'" % [where, unit_name])


func _check_standing(
	reader: Reader, terrain: Dictionary, cell: Vector2i, move_type: String, taken: Dictionary
) -> void:
	var inside := cell.x >= 0 and cell.y >= 0 and cell.y < rows.size() and cell.x < rows[0].length()
	if not inside:
		reader.error("%s is outside the map" % cell)
	elif terrain[rows[cell.y][cell.x]].cost_for(move_type) == 0:
		reader.error("nobody can stand at %s" % cell)
	elif taken.has(cell):
		reader.error("two units start at %s" % cell)
	taken[cell] = true


## A survival lasts its turns, a race leaves two turns of its limit spare, and
## anything else allows a turn for every three columns of map and two more.
func _usual_par() -> int:
	if objective.kind == "survive":
		return maxi(objective.turns, 1)
	if objective.turn_limit > 0:
		return maxi(objective.turn_limit - 2, 1)
	var width := rows[0].length() if not rows.is_empty() else 0
	return ceili(width / 3.0) + 2
