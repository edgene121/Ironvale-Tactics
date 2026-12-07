extends RefCounted
## A combatant's lasting identity: class, level and equipment. Everything that
## only matters during a fight lives in Unit.

const Defs := preload("res://scripts/data/defs.gd")

const MAX_LEVEL := 12
const XP_PER_LEVEL := 100
## The level from which a character may take up an advanced class.
const PROMOTION_LEVEL := 6


## What gaining experience changed.
class Advance:
	var name: String
	var from_level: int
	var to_level: int
	var learned: Array[Defs.ActionDef] = []


var name: String
var class_def: Defs.ClassDef
var level := 1
## Ids of talents learned in the advanced class, in the order learned, and
## points not yet spent on talents.
var talents: Array[String] = []
var talent_points := 0
## Experience towards the next level.
var xp := 0
## Slot -> ItemDef.
var equipment := {}
## The level at which the character took up an advanced class, or 0.
var promoted_at := 0


func _init(character_name: String, definition: Defs.ClassDef, start_level := 1) -> void:
	name = character_name
	class_def = definition
	level = start_level
	if definition != null:
		equipment = definition.starting_kit()
		if definition.advances_from != "":
			promoted_at = mini(PROMOTION_LEVEL, level)


func clone() -> RefCounted:
	var copy: RefCounted = get_script().new(name, class_def, level)
	copy.equipment = equipment.duplicate()
	copy.xp = xp
	copy.promoted_at = promoted_at
	copy.talents = talents.duplicate()
	copy.talent_points = talent_points
	return copy


## A stat from class, level, equipment and talents.
func stat(stat_name: String) -> int:
	var value := class_def.stat_at(stat_name, level, promoted_at)
	for slot: String in equipment:
		value += equipment[slot].modifiers.get(stat_name, 0)
	for talent in learned_talents():
		value += talent.modifiers.get(stat_name, 0)
	return maxi(value, 1 if stat_name == "hp" else 0)


## The talent tree of the character's class, or null for a class without one.
func talent_tree() -> RefCounted:
	return class_def.talents


## The talents learned, as TalentRules.Talent entries.
func learned_talents() -> Array:
	var tree := talent_tree()
	if tree == null:
		return []
	return talents.map(func(talent_id: String) -> RefCounted: return tree.talent(talent_id)).filter(
		func(talent: RefCounted) -> bool: return talent != null
	)


## Why `talent_id` cannot be learned now, or "" when it can.
func why_not_learn(talent_id: String) -> String:
	var tree := talent_tree()
	var talent: RefCounted = tree.talent(talent_id) if tree != null else null
	if talent == null:
		return "Not a talent of the %s" % class_def.name
	if talents.has(talent_id):
		return "Already learned"
	for needed: String in talent.requires:
		if not talents.has(needed):
			return "Needs %s first" % tree.talent(needed).name
	if talent_points < talent.cost:
		return "Needs %d points" % talent.cost
	return ""


func learn_talent(talent_id: String) -> bool:
	if why_not_learn(talent_id) != "":
		return false
	talent_points -= talent_tree().talent(talent_id).cost
	talents.append(talent_id)
	return true


## Points spent on the talents learned.
func spent_points() -> int:
	var total := 0
	for talent in learned_talents():
		total += talent.cost
	return total


## Unlearns every talent and gives the points back. Returns the points refunded.
func unlearn_talents() -> int:
	var refund := spent_points()
	talent_points += refund
	talents.clear()
	return refund


func weapon() -> Defs.ItemDef:
	return equipment["weapon"]


## Adds experience. Returns what changed, or null when no level was gained.
func gain_experience(amount: int) -> Advance:
	if level >= MAX_LEVEL:
		return null
	var before := level
	xp += amount
	while xp >= XP_PER_LEVEL and level < MAX_LEVEL:
		xp -= XP_PER_LEVEL
		level += 1
	if level >= MAX_LEVEL:
		xp = 0
	return advance_since(before)


## The levels and skills gained since `earlier`, or null when there are none.
func advance_since(earlier: int) -> Advance:
	if level <= earlier:
		return null
	var advance := Advance.new()
	advance.name = name
	advance.from_level = earlier
	advance.to_level = level
	for entry in class_def.full_learnset():
		if entry["level"] > earlier and entry["level"] <= level:
			advance.learned.append(entry["skill"])
	return advance


## Skills learned by the current level, then those taught by talents.
func skills() -> Array[Defs.ActionDef]:
	var result: Array[Defs.ActionDef] = []
	for entry in class_def.full_learnset():
		if entry["level"] <= level:
			result.append(entry["skill"])
	for talent in learned_talents():
		if talent.skill != null and not result.has(talent.skill):
			result.append(talent.skill)
	return result


func is_promoted() -> bool:
	return class_def.base_class != null


## Whether a promotion is waiting to be chosen.
func can_promote() -> bool:
	return not is_promoted() and not class_def.promotions.is_empty() and level >= PROMOTION_LEVEL


## Takes up `into`, one of the class's promotions. Stats and skills gained so
## far are kept; equipment is left to the caller, who holds the stores.
func promote(into: Defs.ClassDef) -> bool:
	if not can_promote() or not class_def.promotions.has(into):
		return false
	class_def = into
	promoted_at = level
	return true
