extends RefCounted
## Simple opponent: attack the weakest target in reach, otherwise advance.

const Battle := preload("res://scripts/battle.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Unit := preload("res://scripts/unit.gd")

## Larger than any route on the maps in use.
const UNLIMITED := 9999


static func take_turn(battle: Battle) -> void:
	for unit in battle.living(battle.active_team):
		if battle.is_over():
			return
		act(battle, unit)


static func act(battle: Battle, unit: Unit) -> void:
	var opponents: Array[Unit] = []
	for other in battle.units:
		if other.is_alive() and other.team != unit.team:
			opponents.append(other)
	if opponents.is_empty():
		return

	var best_cell := unit.cell
	var best_target: Unit = null
	for cell in battle.destinations(unit):
		for target in opponents:
			if Grid.distance(cell, target.cell) > unit.attack_range:
				continue
			if best_target == null or target.hp < best_target.hp:
				best_cell = cell
				best_target = target

	if best_target != null:
		battle.move(unit, best_cell)
		battle.attack(unit, best_target)
		return

	battle.move(unit, _advance_cell(battle, unit, opponents))
	battle.wait(unit)


## The reachable cell with the shortest walk to a position next to any opponent.
static func _advance_cell(battle: Battle, unit: Unit, opponents: Array[Unit]) -> Vector2i:
	var best_cell := unit.cell
	var best_cost := UNLIMITED
	for cell in battle.destinations(unit):
		var found := battle.grid.search(cell, UNLIMITED)
		for target in opponents:
			for direction in Grid.DIRECTIONS:
				var beside: Vector2i = target.cell + direction
				if found.has(beside) and found[beside]["cost"] < best_cost:
					best_cost = found[beside]["cost"]
					best_cell = cell
	return best_cell
