extends RefCounted
## What a unit can do with its action. Basic attacks and skills resolve here, so
## previews, the AI and the real thing can never disagree.
##
## Every query takes the `origin` the actor would act from, which lets the AI
## weigh a move before making it.

const Battle := preload("res://scripts/battle.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Unit := preload("res://scripts/unit.gd")

## Damage added per level of height the attacker has over its target.
const HEIGHT_DAMAGE := 2


## Everything one action will do to one unit.
class Outcome:
	var unit: Unit
	var damage := 0
	var heal := 0
	var sp := 0
	## Status effects to apply, as the "status" EffectDefs of the action.
	var inflicted: Array[Defs.EffectDef] = []
	## Statuses to remove.
	var cleansed: Array[Defs.StatusDef] = []
	## Where the unit stands afterwards.
	var cell: Vector2i
	var pushed := false
	var kills := false
	## Health the actor takes from this unit by draining it.
	var drained := 0
	## The actor, when the two trade places, and the cell it takes.
	var swapper: Unit
	var swapped_to: Vector2i

	func _init(target: Unit, position: Vector2i) -> void:
		unit = target
		cell = position


static func range_of(actor: Unit, action: Defs.ActionDef) -> Vector2i:
	if action.target == "self":
		return Vector2i.ZERO
	if action.uses_weapon_range:
		return Vector2i(actor.min_range, actor.max_range)
	return Vector2i(action.min_range, action.max_range)


static func can_target(
	battle: Battle, actor: Unit, action: Defs.ActionDef, origin: Vector2i, target: Vector2i
) -> bool:
	if not battle.grid.contains(target):
		return false
	var reach := range_of(actor, action)
	var gap := Grid.distance(origin, target)
	if gap < reach.x or gap > reach.y:
		return false
	var summon := action.summon_effect()
	if summon != null:
		var free := _occupant(battle, actor, origin, target) == null
		return free and summon.summoned != null and battle.grid.is_passable(target, summon.summoned.move_type)
	match action.target:
		"enemy":
			var foe := _occupant(battle, actor, origin, target)
			if foe == null:
				return battle.grid.is_structure(target) and structure_damage(actor, action) > 0
			return foe.team != actor.team and battle.can_see(actor.team, foe)
		"ally":
			var friend := _occupant(battle, actor, origin, target)
			return friend != null and friend.team == actor.team
		"self":
			return not affected(battle, actor, action, origin, target).is_empty()
	# An area aimed at a cell must catch someone besides the actor, or set
	# something alight.
	var caught := affected(battle, actor, action, origin, target)
	if caught.any(func(unit: Unit) -> bool: return unit != actor):
		return true
	return ignites(action) and battle.grid.cells_within(target, 0, action.radius).any(battle.field.can_burn)


## Cells that may be chosen when `actor` acts from `origin`.
static func target_cells(
	battle: Battle, actor: Unit, action: Defs.ActionDef, origin: Vector2i
) -> Array[Vector2i]:
	var reach := range_of(actor, action)
	var result: Array[Vector2i] = []
	for cell in battle.grid.cells_within(origin, reach.x, reach.y):
		if can_target(battle, actor, action, origin, cell):
			result.append(cell)
	return result


## Units caught when the action is aimed at `target`.
static func affected(
	battle: Battle, actor: Unit, action: Defs.ActionDef, origin: Vector2i, target: Vector2i
) -> Array[Unit]:
	var result: Array[Unit] = []
	for unit in battle.units:
		if not unit.is_alive():
			continue
		var position := origin if unit == actor else unit.cell
		if Grid.distance(position, target) > action.radius:
			continue
		var friendly := unit.team == actor.team
		if action.affects == "all" or friendly == (action.affects == "allies"):
			result.append(unit)
	return result


static func forecast(
	battle: Battle, actor: Unit, action: Defs.ActionDef, origin: Vector2i, target: Vector2i
) -> Array[Outcome]:
	var result: Array[Outcome] = []
	for unit in affected(battle, actor, action, origin, target):
		var outcome := Outcome.new(unit, origin if unit == actor else unit.cell)
		for effect in action.effects:
			if outcome.kills:
				break
			_resolve(battle, actor, origin, outcome, effect)
		result.append(outcome)
	return result


static func apply(battle: Battle, outcomes: Array[Outcome]) -> void:
	for outcome in outcomes:
		var unit := outcome.unit
		for status in outcome.cleansed:
			unit.remove_condition(status.id)
		for effect in outcome.inflicted:
			unit.add_condition(effect.status, effect.duration, unit.team == battle.active_team)
		unit.take_damage(outcome.damage)
		unit.heal(outcome.heal)
		unit.restore_sp(outcome.sp)
		if outcome.pushed:
			unit.cell = outcome.cell
		if outcome.swapper != null:
			outcome.swapper.cell = outcome.swapped_to


static func _resolve(
	battle: Battle, actor: Unit, origin: Vector2i, outcome: Outcome, effect: Defs.EffectDef
) -> void:
	var unit := outcome.unit
	match effect.kind:
		"damage":
			var dealt := damage_of(battle, actor, origin, outcome, effect)
			@warning_ignore("integer_division")
			outcome.drained += mini(dealt, maxi(unit.hp - outcome.damage, 0)) * effect.drain / 100
			outcome.damage += dealt
			outcome.kills = outcome.damage >= unit.hp
			if outcome.kills:
				outcome.inflicted.clear()
		"heal":
			@warning_ignore("integer_division")
			var amount := effect.bonus + actor.magic * effect.power / 100
			outcome.heal += mini(amount, unit.max_hp - unit.hp)
		"restore_sp":
			outcome.sp += mini(effect.bonus, unit.max_sp - unit.sp)
		"push":
			var landing := _push_destination(battle, actor, origin, outcome, effect.distance)
			outcome.pushed = landing != outcome.cell
			outcome.cell = landing
		"swap":
			_swap(battle, actor, origin, outcome)
		"status":
			outcome.inflicted.append(effect)
		"cleanse":
			for condition in unit.conditions:
				if condition.status.harmful:
					outcome.cleansed.append(condition.status)


## Damage one damage effect deals to the target described by `outcome`, when
## `actor` strikes from `origin`. Bonded partners standing by help both sides.
static func damage_of(
	battle: Battle, actor: Unit, origin: Vector2i, outcome: Outcome, effect: Defs.EffectDef
) -> int:
	var target := outcome.unit
	var power := effect.power
	if effect.wounded_power > 0 and target.hp * 2 < target.max_hp:
		power = effect.wounded_power
	@warning_ignore("integer_division")
	power = power * effect.versus.get(target.move_type, 100) / 100
	var physical := effect.school == "physical"
	var strength := actor.attack if physical else actor.magic
	var protection := target.resistance
	var strength_bonus := 0
	if physical:
		protection = target.defense + battle.cover(target, outcome.cell)
	var height := battle.grid.height_at(origin) - battle.grid.height_at(outcome.cell)
	strength_bonus += maxi(height, 0) * HEIGHT_DAMAGE
	if physical and Grid.distance(origin, outcome.cell) > 1:
		strength_bonus += battle.field.ranged_damage()
	var rules := battle.bonds.rules
	if rules != null:
		strength_bonus += rules.damage_bonus(battle.support_rank(actor, origin))
		protection += rules.guard_bonus(battle.support_rank(target, outcome.cell))
	@warning_ignore("integer_division")
	return maxi(effect.bonus + strength * power / 100 + strength_bonus - protection, 1)



## Damage `action` does to an empty wall or gate; zero when it cannot harm one.
static func structure_damage(actor: Unit, action: Defs.ActionDef) -> int:
	var total := 0
	for effect in action.effects:
		if effect.kind == "damage":
			var strength := actor.attack if effect.school == "physical" else actor.magic
			@warning_ignore("integer_division")
			total += maxi(effect.bonus + strength * effect.power / 100, 1)
	return total


static func ignites(action: Defs.ActionDef) -> bool:
	return action.effects.any(func(effect: Defs.EffectDef) -> bool: return effect.kind == "ignite")

## The actor at `origin` and the target trade places, when each can stand
## where the other stood and the target is free to move.
static func _swap(battle: Battle, actor: Unit, origin: Vector2i, outcome: Outcome) -> void:
	var unit := outcome.unit
	if unit == actor or unit.is_prevented("move") or outcome.pushed:
		return
	if not battle.grid.is_passable(origin, unit.move_type) or not battle.grid.is_passable(outcome.cell, actor.move_type):
		return
	outcome.swapper = actor
	outcome.swapped_to = outcome.cell
	outcome.cell = origin
	outcome.pushed = true


## Slides the target directly away from `origin` until something stops it.
static func _push_destination(
	battle: Battle, actor: Unit, origin: Vector2i, outcome: Outcome, distance: int
) -> Vector2i:
	var offset := outcome.cell - origin
	var direction := Vector2i(signi(offset.x), 0)
	if absi(offset.y) > absi(offset.x):
		direction = Vector2i(0, signi(offset.y))
	var position := outcome.cell
	for step in distance:
		var next := position + direction
		if not battle.grid.is_passable(next, outcome.unit.move_type):
			break
		if _occupant(battle, actor, origin, next) != null:
			break
		position = next
	return position


## Who stands on `cell`, supposing the actor has moved to `origin`.
static func _occupant(battle: Battle, actor: Unit, origin: Vector2i, cell: Vector2i) -> Unit:
	if cell == origin:
		return actor
	var unit := battle.unit_at(cell)
	return null if unit == actor else unit
