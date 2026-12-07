extends RefCounted
## Something on the map that units can work: a lever that changes the ground
## somewhere else, a chest, a hidden trap, a ballista to crew or a ladder set
## against a wall. A mission holds the templates; each battle works on copies.

const ObjectRules := preload("res://scripts/data/object_rules.gd")
const Reader := preload("res://scripts/data/data_reader.gd")

const TEAMS: Array[String] = ["player", "enemy"]
## What working each kind of object is called.
const VERBS := {"lever": "Pull the lever", "chest": "Open the chest", "ladder": "Topple the ladder"}

var kind: String
var cell: Vector2i
## A trap springs on the other side; a ladder is the climbing side's, and only
## the other side topples it. 0 for the player's, 1 for the enemy's.
var team := 1
## Lever: the cells it changes, what they become and what they were.
var cells: Array[Vector2i] = []
var symbol := ""
var original: Array[String] = []
var pulled := false
## Chest: item -> count, and gold, until opened.
var items := {}
var gold := 0
var opened := false
## Trap: set off once; seen by the other side once found.
var sprung := false
var revealed := false
## Ballista: shots left.
var shots := 0
## Ladder: the ground it stands against, and whether it has been pushed down.
var wall := ""
var toppled := false


## Reads a mission's "objects" entry. `items` and `terrain` are the tables.
func read(reader: Reader, items_table: Dictionary, terrain: Dictionary, rules: ObjectRules) -> void:
	kind = reader.choice("type", ObjectRules.KINDS)
	cell = reader.cell("at")
	match kind:
		"lever":
			cells = reader.cells("cells")
			symbol = reader.choice("to", terrain.keys())
			if cells.is_empty():
				reader.error("a lever must change at least one cell")
		"chest":
			var counts := reader.int_map("items", items_table.keys(), {})
			for id: String in counts:
				items[items_table[id]] = counts[id]
			gold = reader.integer("gold", 0)
			if items.is_empty() and gold <= 0:
				reader.error("a chest needs items or gold")
		"trap":
			team = TEAMS.find(reader.choice("team", TEAMS, "enemy"))
		"ballista":
			shots = reader.integer("shots", rules.ballista_shots if rules != null else 1)
			if shots < 1:
				reader.error("'shots' must be at least 1")
		"ladder":
			team = TEAMS.find(reader.choice("team", TEAMS, "player"))
	reader.finish()


## Whether `team` knows the object is there. Only traps hide.
func is_seen_by(side: int) -> bool:
	return kind != "trap" or side == team or revealed


## Whether the object can still do anything.
func is_spent() -> bool:
	match kind:
		"chest":
			return opened
		"trap":
			return sprung
		"ballista":
			return shots <= 0
		"ladder":
			return toppled
	return false


## What a unit of `side` would do by working the object, or "" when it cannot.
## Ballistae are crewed by standing on them, and traps only spring.
func verb_for(side: int) -> String:
	if is_spent() or not VERBS.has(kind):
		return ""
	if kind == "ladder" and side == team:
		return ""
	if kind == "lever":
		return "Pull the lever back" if pulled else VERBS[kind]
	return VERBS[kind]


## A chest's contents as a line of text: items (item -> count) and gold.
static func contents(found: Dictionary, coins: int) -> String:
	var parts: Array[String] = []
	for item: RefCounted in found:
		parts.append("%s x%d" % [item.name, found[item]] if found[item] > 1 else item.name)
	if coins > 0:
		parts.append("%d gold" % coins)
	return ", ".join(parts)


func copy() -> RefCounted:
	var result: RefCounted = get_script().new()
	for property in ["kind", "cell", "team", "symbol", "pulled", "gold", "opened", "sprung", "revealed", "shots", "wall", "toppled"]:
		result.set(property, get(property))
	result.cells = cells.duplicate()
	result.original = original.duplicate()
	result.items = items.duplicate()
	return result


## The parts of the state that change in battle, for saving.
func state() -> Dictionary:
	match kind:
		"lever":
			return {"pulled": pulled}
		"chest":
			return {"opened": opened}
		"trap":
			return {"sprung": sprung, "revealed": revealed}
		"ballista":
			return {"shots": shots}
		"ladder":
			return {"toppled": toppled}
	return {}


## Restores what `state` saved. The ground itself is saved with the map.
func restore(reader: Reader, template: RefCounted) -> void:
	match kind:
		"lever":
			pulled = reader.boolean("pulled")
		"chest":
			opened = reader.boolean("opened")
		"trap":
			sprung = reader.boolean("sprung")
			revealed = reader.boolean("revealed")
		"ballista":
			shots = reader.integer("shots")
			if shots < 0 or shots > template.shots:
				reader.error("a ballista cannot hold %d shots" % shots)
				shots = clampi(shots, 0, template.shots)
		"ladder":
			toppled = reader.boolean("toppled")
	reader.finish()
