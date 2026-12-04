extends RefCounted
## Rules of one battle: unit placement, movement, combat and turn order.
## Holds no scene nodes, so it can be tested headlessly.

const Actions := preload("res://scripts/actions.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Experience := preload("res://scripts/experience.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Inventory := preload("res://scripts/inventory.gd")
const Objective := preload("res://scripts/objective.gd")
const Unit := preload("res://scripts/unit.gd")

signal message(text: String)
## Something visible happened on a cell. `kind` is "damage", "heal", "sp",
## "status" or "level".
signal unit_affected(cell: Vector2i, kind: String, text: String)

## Skill points every unit recovers at the start of its team's turn.
const SP_PER_TURN := 1


## Units that join at the start of a later player turn.
class Wave:
	var turn: int
	var units: Array[Unit] = []

	func _init(arrival: int) -> void:
		turn = arrival


var grid: Grid
var objective := Objective.new()
## Empty for battles that do not belong to a mission.
var mission_id := ""
var units: Array[Unit] = []
## The company's supplies, which heroes use consumables from.
var inventory := Inventory.new()
## Waves still to come, in any order.
var waves: Array[Wave] = []
var active_team: Unit.Team = Unit.Team.PLAYER
var turn := 1


func _init(battle_grid: Grid) -> void:
	grid = battle_grid


func add_unit(unit: Unit) -> void:
	assert(grid.is_passable(unit.cell, unit.move_type), "Unit placed on impassable terrain")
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


## Units on the field plus those still on their way.
func living_and_expected(team: Unit.Team) -> Array[Unit]:
	var result := living(team)
	for wave in waves:
		for unit in wave.units:
			if unit.team == team:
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
	if unit.is_prevented("move"):
		result.append(unit.cell)
		return result
	for cell: Vector2i in grid.search(unit.cell, unit.movement, unit.move_type, blocked_for(unit)):
		var occupant := unit_at(cell)
		if occupant == null or occupant == unit:
			result.append(cell)
	return result


func move(unit: Unit, target: Vector2i) -> bool:
	if not _can_command(unit) or not destinations(unit).has(target):
		return false
	unit.move_origin = unit.cell
	unit.cell = target
	unit.has_moved = true
	return true


## A unit may take its move back until it acts, unless the old cell was taken.
func can_undo_move(unit: Unit) -> bool:
	return _can_command(unit) and unit.has_moved and unit_at(unit.move_origin) in [null, unit]


func undo_move(unit: Unit) -> bool:
	if not can_undo_move(unit):
		return false
	unit.cell = unit.move_origin
	unit.has_moved = false
	return true


## The reason `actor` cannot use `action` at all, or "" when it can.
func why_unusable(actor: Unit, action: Defs.ActionDef) -> String:
	if actor.is_prevented("act"):
		return "Cannot act"
	if action.kind == "skill" and actor.is_prevented("skill"):
		return "Silenced"
	if actor.sp < action.cost:
		return "Not enough SP"
	if action.kind == "item" and (actor.team != Unit.Team.PLAYER or inventory.item_for(action) == null):
		return "None left"
	return ""


func can_use(actor: Unit, action: Defs.ActionDef, target: Vector2i) -> bool:
	return (
		_can_command(actor)
		and why_unusable(actor, action) == ""
		and Actions.can_target(self, actor, action, actor.cell, target)
	)


## Spends the actor's action on `action`, aimed at the cell `target`.
func use(actor: Unit, action: Defs.ActionDef, target: Vector2i) -> bool:
	if not can_use(actor, action, target):
		return false
	var outcomes := Actions.forecast(self, actor, action, actor.cell, target)
	actor.sp -= action.cost
	actor.has_acted = true
	if action.kind == "item":
		inventory.remove(inventory.item_for(action))
	if action.kind != "attack":
		message.emit("%s uses %s" % [actor.name, action.name])
	Actions.apply(self, outcomes)
	for outcome in outcomes:
		_report(actor, outcome)
	if actor.team == Unit.Team.PLAYER and actor.is_alive() and action.kind != "item":
		_reward(actor, Experience.award_for(actor, outcomes))
	return true


func can_attack(attacker: Unit, target: Unit) -> bool:
	return target.is_alive() and can_use(attacker, attacker.attack_action(), target.cell)


func attack(attacker: Unit, target: Unit) -> bool:
	return target.is_alive() and use(attacker, attacker.attack_action(), target.cell)


func wait(unit: Unit) -> void:
	if _can_command(unit):
		unit.has_acted = true


func end_turn() -> void:
	if is_over():
		return
	# Ending the turn is the same as telling every remaining unit to wait.
	for unit in living(active_team):
		unit.has_acted = true
	if is_over():
		return
	for unit in living(active_team):
		for status in unit.expire_conditions():
			message.emit("%s is no longer %s" % [unit.name, status.name.to_lower()])
	if active_team == Unit.Team.PLAYER:
		active_team = Unit.Team.ENEMY
	else:
		active_team = Unit.Team.PLAYER
		turn += 1
		if is_over():
			return
		_admit_reinforcements()
	for unit in living(active_team):
		_begin_turn(unit)


func is_over() -> bool:
	return winner() != Objective.UNDECIDED


## The winning team, or Objective.UNDECIDED while the battle goes on.
func winner() -> int:
	return objective.winner(self)


func _admit_reinforcements() -> void:
	for wave in waves.duplicate():
		if wave.turn > turn:
			continue
		waves.erase(wave)
		for unit in wave.units:
			unit.cell = _free_cell_near(unit.cell, unit.move_type)
			units.append(unit)
			message.emit("%s arrives" % unit.name)


## `cell` itself, or the closest cell where a unit of this move type can appear.
func _free_cell_near(cell: Vector2i, move_type: String) -> Vector2i:
	for radius in grid.width + grid.height:
		for candidate in grid.cells_within(cell, radius, radius):
			if grid.is_passable(candidate, move_type) and unit_at(candidate) == null:
				return candidate
	return cell


## Recovery, then healing ground, then the ongoing effects of conditions.
func _begin_turn(unit: Unit) -> void:
	unit.reset_turn()
	unit.restore_sp(SP_PER_TURN)
	var ground := mini(grid.healing_at(unit.cell), unit.max_hp - unit.hp)
	if ground > 0:
		unit.heal(ground)
		unit_affected.emit(unit.cell, "heal", "+%d" % ground)
		message.emit("%s recovers %d HP on holy ground" % [unit.name, ground])
	for condition in unit.conditions:
		var change := condition.status.hp_per_turn
		if change == 0 or not unit.is_alive():
			continue
		if change > 0:
			unit.heal(change)
			unit_affected.emit(unit.cell, "heal", "+%d" % change)
		else:
			unit.take_damage(-change)
			unit_affected.emit(unit.cell, "damage", "-%d" % -change)
			message.emit("%s suffers %d from being %s" % [unit.name, -change, condition.status.name.to_lower()])
			if not unit.is_alive():
				message.emit("%s falls" % unit.name)
	if unit.is_prevented("act"):
		unit.has_acted = true


func _report(actor: Unit, outcome: Actions.Outcome) -> void:
	var target := outcome.unit
	if outcome.damage > 0:
		unit_affected.emit(target.cell, "damage", "-%d" % outcome.damage)
		message.emit("%s hits %s for %d" % [actor.name, target.name, outcome.damage])
	if outcome.heal > 0:
		unit_affected.emit(target.cell, "heal", "+%d" % outcome.heal)
		message.emit("%s recovers %d HP" % [target.name, outcome.heal])
	if outcome.sp > 0:
		unit_affected.emit(target.cell, "sp", "+%d SP" % outcome.sp)
		message.emit("%s recovers %d SP" % [target.name, outcome.sp])
	if outcome.pushed:
		message.emit("%s is driven back" % target.name)
	for status in outcome.cleansed:
		message.emit("%s is no longer %s" % [target.name, status.name.to_lower()])
	for effect in outcome.inflicted:
		unit_affected.emit(target.cell, "status", effect.status.name)
		message.emit("%s is %s" % [target.name, effect.status.name.to_lower()])
	if outcome.kills:
		message.emit("%s falls" % target.name)


func _reward(hero: Unit, experience: int) -> void:
	var advance := hero.gain_experience(experience)
	if advance == null:
		return
	unit_affected.emit(hero.cell, "level", "Level %d" % advance.to_level)
	message.emit("%s reaches level %d" % [hero.name, advance.to_level])
	for skill in advance.learned:
		message.emit("%s learns %s" % [hero.name, skill.name])


func _can_command(unit: Unit) -> bool:
	return unit.is_alive() and unit.team == active_team and not unit.has_acted and not is_over()
