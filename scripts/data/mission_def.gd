extends RefCounted
## One map with its combatants, goal and rewards, parsed from data/missions.

const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")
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


func _init(
	mission_id: String, reader: Reader, terrain: Dictionary, classes: Dictionary, items: Dictionary,
	weather_table: Dictionary = {}, commander_table: Dictionary = {}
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
	reader.finish()
	_name_enemies()
	if reader.error_count() == errors_before:
		_validate_positions(reader, terrain)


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


func all_spawns() -> Array[Spawn]:
	var result := enemies.duplicate()
	for wave in waves:
		result.append_array(wave.spawns)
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
	if objective.kind == "reach":
		_check_standing(reader, terrain, objective.cell, "foot", {})
	if objective.kind == "defeat_leader" and not all_spawns().any(
		func(spawn: Spawn) -> bool: return spawn.is_leader
	):
		reader.error("the objective needs an enemy marked as leader")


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
