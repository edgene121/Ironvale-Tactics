extends RefCounted
## Rules of one battle: unit placement, movement, combat and turn order.
## Holds no scene nodes, so it can be tested headlessly.

const Grid := preload("res://scripts/battle_grid.gd")
const Unit := preload("res://scripts/unit.gd")

signal message(text: String)

var grid: Grid
var units: Array[Unit] = []
var active_team: Unit.Team = Unit.Team.PLAYER
var turn := 1


func _init(battle_grid: Grid) -> void:
	grid = battle_grid


func add_unit(unit: Unit) -> void:
	assert(grid.is_passable(unit.cell), "Unit placed on impassable terrain")
	assert(unit_at(unit.cell) == null, "Two units placed on one cell")
	units.append(unit)


func unit_at(cell: Vector2i) -> Unit:
	for unit in units:
		if unit.is_alive() and unit.cell == cell:
			return unit
	return null


func living(team: Unit.Team) -> Array[Unit]:
	var result: Array[Unit] = []
	for unit in units:
		if unit.team == team and unit.is_alive():
			result.append(unit)
	return result


## Cells held by the opponents of `unit`, which it cannot pass through.
func blocked_for(unit: Unit) -> Dictionary:
	var blocked := {}
	for other in units:
		if other.is_alive() and other.team != unit.team:
			blocked[other.cell] = true
	return blocked


## Cells where `unit` may end its move. Allies can be passed but not stood on.
func destinations(unit: Unit) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if unit.has_moved or unit.has_acted:
		return result
	for cell: Vector2i in grid.search(unit.cell, unit.movement, blocked_for(unit)):
		var occupant := unit_at(cell)
		if occupant == null or occupant == unit:
			result.append(cell)
	return result


func move(unit: Unit, target: Vector2i) -> bool:
	if not _can_command(unit) or not destinations(unit).has(target):
		return false
	unit.cell = target
	unit.has_moved = true
	return true


func can_attack(attacker: Unit, target: Unit) -> bool:
	return (
		_can_command(attacker)
		and target.is_alive()
		and target.team != attacker.team
		and Grid.distance(attacker.cell, target.cell) <= attacker.attack_range
	)


func damage_for(attacker: Unit, target: Unit) -> int:
	return maxi(attacker.attack - target.defense - grid.defense_at(target.cell), 1)


func attack(attacker: Unit, target: Unit) -> bool:
	if not can_attack(attacker, target):
		return false
	var dealt := damage_for(attacker, target)
	target.take_damage(dealt)
	attacker.has_acted = true
	message.emit("%s hits %s for %d" % [attacker.name, target.name, dealt])
	if not target.is_alive():
		message.emit("%s falls" % target.name)
	return true


func wait(unit: Unit) -> void:
	if _can_command(unit):
		unit.has_acted = true


func end_turn() -> void:
	if is_over():
		return
	if active_team == Unit.Team.PLAYER:
		active_team = Unit.Team.ENEMY
	else:
		active_team = Unit.Team.PLAYER
		turn += 1
	for unit in living(active_team):
		unit.reset_turn()


func is_over() -> bool:
	return living(Unit.Team.PLAYER).is_empty() or living(Unit.Team.ENEMY).is_empty()


func winner() -> int:
	if not is_over():
		return -1
	return Unit.Team.ENEMY if living(Unit.Team.PLAYER).is_empty() else Unit.Team.PLAYER


func _can_command(unit: Unit) -> bool:
	return unit.is_alive() and unit.team == active_team and not unit.has_acted and not is_over()
