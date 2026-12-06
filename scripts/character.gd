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
	return copy


## A stat from class, level and equipment.
func stat(stat_name: String) -> int:
	var value := class_def.stat_at(stat_name, level, promoted_at)
	for slot: String in equipment:
		value += equipment[slot].modifiers.get(stat_name, 0)
	return maxi(value, 1 if stat_name == "hp" else 0)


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


## Skills learned by the current level.
func skills() -> Array[Defs.ActionDef]:
	var result: Array[Defs.ActionDef] = []
	for entry in class_def.full_learnset():
		if entry["level"] <= level:
			result.append(entry["skill"])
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
