extends RefCounted
## What the base camp offers between missions, parsed from data/camp.json: the
## forge's recipes, the training ground's price, the mercenaries for hire and
## the materials each kind of foe leaves behind.

const Defs := preload("res://scripts/data/defs.gd")
const Reader := preload("res://scripts/data/data_reader.gd")


## One thing the forge can make. With `from` it is an upgrade: the old item
## goes into the fire and comes out as the new one.
class Recipe:
	var id: String
	var result: Defs.ItemDef
	## The item reworked, or null when the recipe makes something new.
	var from: Defs.ItemDef
	## Material item -> how many are used up.
	var materials := {}
	var gold := 0
	## Missions that must be won before the smith knows how.
	var unlocks_at := 0

	func is_upgrade() -> bool:
		return from != null


## A sword for hire.
class Mercenary:
	var name: String
	var class_def: Defs.ClassDef
	var cost: int
	## Missions that must be won before they turn up in camp.
	var arrives_at := 0


## Recipes in the order the data lists them.
var recipes: Array[Recipe] = []
var mercenaries: Array[Mercenary] = []
## Class id -> {material item: count} left by each fallen foe of that class.
var spoils := {}
## Gold one session on the training ground costs, and the experience it gives.
var training_cost := 0
var training_experience := 0
## A hero is not trained past this many levels below the company's best.
var training_gap := 1
## Most heroes the company can have, hired swords included.
var roster_limit := 10


func _init(reader: Reader, items: Dictionary, classes: Dictionary) -> void:
	roster_limit = reader.integer("roster_limit", 10)
	var entries := reader.keyed_children("recipes", {})
	for id: String in entries:
		recipes.append(_read_recipe(id, entries[id], items))
	var training := reader.child("training") as Reader
	training_cost = training.integer("cost")
	training_experience = training.integer("experience")
	training_gap = training.integer("gap", 1)
	if training_cost < 0 or training_experience < 1 or training_gap < 0:
		training.error("training needs a cost, some experience and a gap of at least zero")
	training.finish()
	var names := {}
	for entry: Reader in reader.children("mercenaries", []):
		var hire := Mercenary.new()
		hire.name = entry.text("name")
		hire.class_def = classes.get(entry.choice("class", classes.keys()))
		hire.cost = entry.integer("cost")
		hire.arrives_at = entry.integer("arrives_at", 0)
		if hire.class_def != null and hire.class_def.advances_from != "":
			entry.error("a mercenary joins in a starting class")
		if names.has(hire.name):
			entry.error("two mercenaries are called '%s'" % hire.name)
		names[hire.name] = true
		entry.finish()
		mercenaries.append(hire)
	# Unknown class ids are left unread, so finish() reports them.
	var dropped := reader.child("spoils", {}) as Reader
	for class_id: String in classes:
		if dropped.has(class_id):
			spoils[class_id] = _materials(dropped, class_id, items)
	dropped.finish()
	reader.finish()


func recipe(id: String) -> Recipe:
	for entry in recipes:
		if entry.id == id:
			return entry
	return null


func mercenary(hire_name: String) -> Mercenary:
	for entry in mercenaries:
		if entry.name == hire_name:
			return entry
	return null


func _read_recipe(id: String, reader: Reader, items: Dictionary) -> Recipe:
	var entry := Recipe.new()
	entry.id = id
	entry.result = items.get(reader.choice("makes", items.keys()))
	var source := reader.choice("from", [""] + items.keys(), "")
	entry.from = items.get(source)
	entry.materials = _materials(reader, "materials", items)
	entry.gold = reader.integer("gold", 0)
	entry.unlocks_at = reader.integer("unlocks_at", 0)
	if entry.materials.is_empty():
		reader.error("a recipe needs some material")
	if entry.gold < 0:
		reader.error("'gold' cannot be negative")
	if entry.from != null and entry.result != null and entry.from.slot != entry.result.slot:
		reader.error("an upgrade keeps the slot: '%s' is not a %s" % [entry.result.id, entry.from.slot])
	reader.finish()
	return entry


## Reads {material id: count} under `key`, checking each is a material.
static func _materials(reader: Reader, key: String, items: Dictionary) -> Dictionary:
	var result := {}
	var counts := reader.int_map(key, items.keys())
	for id: String in counts:
		if items[id].slot != "material":
			reader.error("'%s' is not a material" % id)
		elif counts[id] < 1:
			reader.error("'%s.%s' must be at least 1" % [key, id])
		else:
			result[items[id]] = counts[id]
	return result
