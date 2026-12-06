extends RefCounted
## Where the opponents of one team could strike on their next turn, counting
## only opponents the team can see.

const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const Unit := preload("res://scripts/unit.gd")

var _battle: Battle
## Opponent -> {cell: true} for every cell its basic attack could reach.
var _reach := {}


func _init(battle: Battle, team: Unit.Team) -> void:
	_battle = battle
	for opponent in battle.units:
		var seen := opponent.is_alive() and battle.can_see(team, opponent)
		if seen and opponent.team != team and not opponent.is_prevented("act"):
			_reach[opponent] = threatened_by(battle, opponent)


## Cells `unit` could hit with its basic attack after moving.
static func threatened_by(battle: Battle, unit: Unit) -> Dictionary:
	var origins: Array = [unit.cell]
	if not unit.is_prevented("move") and unit.behavior != "hold":
		origins = battle.grid.search(unit.cell, battle.movement_of(unit), unit.move_type, battle.blocked_for(unit)).keys()
	var cells := {}
	for origin: Vector2i in origins:
		for cell in battle.grid.cells_within(origin, unit.min_range, unit.max_range):
			cells[cell] = true
	return cells


## Damage `unit` should expect if it ended its turn on `cell`. Bond support is
## judged from where each opponent stands now.
func expected_damage(unit: Unit, cell: Vector2i) -> int:
	var total := 0
	for opponent: Unit in _reach:
		if not _reach[opponent].has(cell):
			continue
		var attack := opponent.attack_action()
		var outcome := Actions.Outcome.new(unit, cell)
		for effect in attack.effects:
			if effect.kind == "damage":
				total += Actions.damage_of(_battle, opponent, opponent.cell, outcome, effect)
	return total
