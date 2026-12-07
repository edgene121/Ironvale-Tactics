extends RefCounted
## How a mission is won or lost. Losing the whole party always loses it.

const Battle := preload("res://scripts/battle.gd")
const Reader := preload("res://scripts/data/data_reader.gd")
const Unit := preload("res://scripts/unit.gd")

const KINDS: Array[String] = ["rout", "defeat_leader", "survive", "reach"]
const UNDECIDED := -1

var kind := "rout"
## Turns to hold out in a "survive" mission.
var turns := 0
## The cell to get a hero to in a "reach" mission.
var cell := Vector2i.ZERO
## The mission is lost after this many turns, when above zero.
var turn_limit := 0


func read(reader: Reader) -> void:
	kind = reader.choice("type", KINDS)
	if kind == "survive":
		turns = reader.integer("turns")
		if turns < 1:
			reader.error("'turns' must be at least 1")
	elif kind == "reach":
		cell = reader.cell("cell")
	turn_limit = reader.integer("turn_limit", 0)
	reader.finish()


func describe() -> String:
	var text := ""
	match kind:
		"rout":
			text = "Defeat every enemy"
		"defeat_leader":
			text = "Defeat the enemy leader"
		"survive":
			text = "Hold out for %d turns" % turns
		"reach":
			text = "Bring a hero to the marked cell"
	if turn_limit > 0:
		text += " within %d turns" % turn_limit
	return text


## The winning team, or UNDECIDED.
func winner(battle: Battle) -> int:
	if battle.living(Unit.Team.PLAYER).is_empty() or battle.withdrawn:
		return Unit.Team.ENEMY
	if _is_achieved(battle):
		return Unit.Team.PLAYER
	if turn_limit > 0 and battle.turn > turn_limit:
		return Unit.Team.ENEMY
	return UNDECIDED


func _is_achieved(battle: Battle) -> bool:
	var enemies := battle.living_and_expected(Unit.Team.ENEMY)
	if enemies.is_empty():
		return true
	match kind:
		"defeat_leader":
			return not enemies.any(func(unit: Unit) -> bool: return unit.is_leader)
		"survive":
			return battle.turn > turns
		"reach":
			# The hero must finish an action there, so a move can still be taken back.
			return battle.active_team == Unit.Team.PLAYER and battle.living(Unit.Team.PLAYER).any(
				func(unit: Unit) -> bool: return unit.cell == cell and unit.has_acted
			)
	return false
