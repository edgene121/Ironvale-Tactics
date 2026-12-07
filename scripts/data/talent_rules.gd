extends RefCounted
## Talent trees of the advanced classes, parsed from data/talents.json: what
## each node gives and needs, how heroes earn the points to buy them and what
## starting over costs at camp.

const Defs := preload("res://scripts/data/defs.gd")
const Reader := preload("res://scripts/data/data_reader.gd")

## Fewest and most nodes a tree may have.
const TREE_SIZE := Vector2i(6, 8)


## One thing a hero can learn.
class Talent:
	var id: String
	var name: String
	var description: String
	var cost := 1
	## Ids of talents that must be learned first.
	var requires: Array[String] = []
	## Stat -> amount added.
	var modifiers := {}
	## A skill the talent teaches, or null.
	var skill: Defs.ActionDef
	## How many steps of prerequisites lie below it, from 0; set by the tree.
	var tier := 0


## The talents of one class, in the order the data lists them.
class TalentTree:
	var talents: Array[Talent] = []

	func talent(talent_id: String) -> Talent:
		for found in talents:
			if found.id == talent_id:
				return found
		return null

	## Points the whole tree costs.
	func total_cost() -> int:
		var total := 0
		for found in talents:
			total += found.cost
		return total

	## Talents grouped by tier, lowest first.
	func tiers() -> Array[Array]:
		var result: Array[Array] = []
		for found in talents:
			while result.size() <= found.tier:
				result.append([])
			result[found.tier].append(found)
		return result


## Class id -> TalentTree.
var trees := {}
## Points a hero of an advanced class earns for each battle won while in the
## field, and for each level gained.
var points_per_victory := 1
var points_per_level := 1
## Gold the camp charges to unlearn every talent of one hero.
var reset_gold := 0


func _init(reader: Reader, classes: Dictionary, skills: Dictionary) -> void:
	var points := reader.child("points") as Reader
	points_per_victory = points.integer("victory")
	points_per_level = points.integer("level")
	if points_per_victory < 0 or points_per_level < 0:
		points.error("points cannot be negative")
	points.finish()
	reset_gold = reader.integer("reset_gold", 0)
	if reset_gold < 0:
		reader.error("'reset_gold' cannot be negative")
	var listed := reader.child("trees") as Reader
	for class_id in listed.keys():
		var definition: Defs.ClassDef = classes.get(class_id)
		if definition == null:
			listed.error("unknown class '%s'" % class_id)
		elif definition.advances_from == "":
			listed.error("'%s' is not an advanced class, so it has no talents" % class_id)
		trees[class_id] = _read_tree(listed, class_id, skills)
	listed.finish()
	for id: String in classes:
		if classes[id].advances_from != "" and not trees.has(id):
			reader.error("the advanced class '%s' has no talent tree" % id)
	reader.finish()


func tree_for(class_def: Defs.ClassDef) -> TalentTree:
	return trees.get(class_def.id) if class_def != null else null


## `reader` holds the trees; the one read is the list under `class_id`.
func _read_tree(reader: Reader, class_id: String, skills: Dictionary) -> TalentTree:
	var tree := TalentTree.new()
	for entry: Reader in reader.children(class_id):
		var talent := Talent.new()
		talent.id = entry.text("id")
		talent.name = entry.text("name")
		talent.description = entry.text("description", "")
		talent.cost = entry.integer("cost", 1)
		talent.requires = entry.strings("requires", [])
		talent.modifiers = entry.int_map("modifiers", Defs.MODIFIABLE + ["hp", "sp"], {})
		talent.skill = skills.get(entry.choice("skill", [""] + skills.keys(), ""))
		if talent.cost < 1:
			entry.error("'cost' must be at least 1")
		if talent.modifiers.is_empty() and talent.skill == null:
			entry.error("a talent must give modifiers or a skill")
		entry.finish()
		if tree.talent(talent.id) != null:
			entry.error("two talents of '%s' are called '%s'" % [class_id, talent.id])
		tree.talents.append(talent)
	if tree.talents.size() < TREE_SIZE.x or tree.talents.size() > TREE_SIZE.y:
		reader.error("the tree of '%s' needs %d to %d talents" % [class_id, TREE_SIZE.x, TREE_SIZE.y])
	_order(reader, tree)
	return tree


## Checks prerequisites name earlier talents of the same tree, which also rules
## out loops, and works out each talent's tier.
func _order(reader: Reader, tree: TalentTree) -> void:
	var seen := {}
	for talent in tree.talents:
		for needed in talent.requires:
			if not seen.has(needed):
				reader.error("'%s' needs '%s', which is not an earlier talent of the tree" % [talent.id, needed])
				continue
			talent.tier = maxi(talent.tier, tree.talent(needed).tier + 1)
		seen[talent.id] = true
