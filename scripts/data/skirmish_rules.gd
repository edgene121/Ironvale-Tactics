extends RefCounted
## What the skirmish generator may put on a random battlefield, parsed from
## data/skirmish.json.

const Objective := preload("res://scripts/objective.gd")
const Reader := preload("res://scripts/data/data_reader.gd")

## The kinds of ground the map generator lays out, each given a terrain symbol.
const ROLES: Array[String] = ["open", "forest", "hill", "wall", "marsh", "water", "shrine", "grass"]
## Roles the generator relies on being walkable, or on blocking the way.
const WALKABLE: Array[String] = ["open", "forest", "hill", "marsh", "shrine", "grass"]
## The weather key for none in particular.
const CLEAR := "clear"
const BLOCKING: Array[String] = ["wall", "water"]


class Difficulty:
	var id: String
	var name: String
	## Enemy level relative to the company's average.
	var level := 0
	## Enemy numbers, in percent of an even fight.
	var strength := 100
	var gold := 0


var difficulties: Array[Difficulty] = []
## Class id -> squad points it costs.
var troops := {}
## Class id -> squad points, for the enemy leader in "defeat_leader" fights.
var leaders := {}
## Objective kind -> how often it is drawn, relative to the others.
var objectives := {}
## Role -> terrain symbol.
var terrain := {}
## Weather id -> how often it is drawn, relative to the others. "clear" is
## a battle with no weather in particular.
var weather := {}


func _init(reader: Reader, terrain_table: Dictionary, classes: Dictionary, weather_table := {}) -> void:
	var levels := reader.keyed_children("difficulties")
	for id: String in levels:
		var entry: Reader = levels[id]
		var difficulty := Difficulty.new()
		difficulty.id = id
		difficulty.name = entry.text("name")
		difficulty.level = entry.integer("level", 0)
		difficulty.strength = entry.integer("strength", 100)
		difficulty.gold = entry.integer("gold", 0)
		if difficulty.strength < 1 or difficulty.gold < 0:
			entry.error("strength must be positive and gold not negative")
		entry.finish()
		difficulties.append(difficulty)
	if difficulties.is_empty():
		reader.error("at least one difficulty is needed")
	troops = _squad_costs(reader, "troops", classes)
	if troops.is_empty():
		reader.error("'troops' cannot be empty")
	leaders = _squad_costs(reader, "leaders", classes)
	objectives = reader.int_map("objectives", Objective.KINDS)
	if objectives.values().any(func(weight: int) -> bool: return weight < 0):
		reader.error("objective weights cannot be negative")
	if objectives.values().reduce(func(total: int, weight: int) -> int: return total + weight, 0) <= 0:
		reader.error("some objective needs a weight above zero")
	if objectives.get("defeat_leader", 0) > 0 and leaders.is_empty():
		reader.error("'defeat_leader' needs at least one leader")
	weather = reader.int_map("weather", [CLEAR] + weather_table.keys(), {CLEAR: 1})
	if weather.values().any(func(weight: int) -> bool: return weight < 0):
		reader.error("weather weights cannot be negative")
	_read_terrain(reader.child("terrain") as Reader, terrain_table)
	reader.finish()


func difficulty(id: String) -> Difficulty:
	for entry in difficulties:
		if entry.id == id:
			return entry
	return null


func _squad_costs(reader: Reader, key: String, classes: Dictionary) -> Dictionary:
	var costs := reader.int_map(key, classes.keys())
	for id: String in costs:
		if costs[id] < 1:
			reader.error("'%s.%s' must cost at least 1" % [key, id])
		if classes[id].advances_from != "":
			reader.error("'%s.%s' is an advanced class" % [key, id])
	return costs


func _read_terrain(reader: Reader, terrain_table: Dictionary) -> void:
	for role in ROLES:
		var symbol := reader.choice(role, terrain_table.keys())
		terrain[role] = symbol
		var costs: Dictionary = terrain_table[symbol].costs if terrain_table.has(symbol) else {}
		if WALKABLE.has(role) and not costs.has("foot"):
			reader.error("'%s' must be ground a hero can walk on" % role)
		if BLOCKING.has(role) and not costs.is_empty():
			reader.error("'%s' must be ground nobody can enter" % role)
	reader.finish()
