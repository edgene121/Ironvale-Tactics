extends RefCounted
## Puts a number on what an action would achieve, measured roughly in hit points.

const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const Field := preload("res://scripts/field.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const ThreatMap := preload("res://scripts/ai/threat_map.gd")
const Unit := preload("res://scripts/unit.gd")

## Removing a unit from the fight is worth this much on top of the damage.
const KILL_VALUE := 20.0
const FRIENDLY_FIRE_WEIGHT := 1.6
const SP_WEIGHT := 0.8
const PUSH_WEIGHT := 2.0
## Worth of each bond rank a push takes away from the victim.
const BOND_BREAK_WEIGHT := 2.5
## Worth of each point of expected harm a swap moves from one unit to another.
const SWAP_WEIGHT := 0.8
## How much a summoned unit is worth per point of its health and attack.
const SUMMON_HEALTH_WEIGHT := 0.5
const SUMMON_ATTACK_WEIGHT := 1.0
## Lost per cell between the summoned unit and the nearest opponent.
const SUMMON_DISTANCE_WEIGHT := 0.5
## A boss rising in a new form is far from finished.
const PHASE_DISCOUNT := 0.5
## Worth of setting fire under a unit, per point of fire damage.
const FIRE_WEIGHT := 1.5


static func score(
	battle: Battle, actor: Unit, action: Defs.ActionDef, origin: Vector2i, target: Vector2i,
	threat: ThreatMap
) -> float:
	var total := -action.cost * SP_WEIGHT
	var summon := action.summon_effect()
	if summon != null:
		total += _summon_value(battle, actor, summon, target)
	if Actions.ignites(action):
		total += _fire_value(battle, actor, action, origin, target)
	for outcome in Actions.forecast(battle, actor, action, origin, target):
		var friendly := outcome.unit.team == actor.team
		var effect := _harm(outcome, commander_of(battle, actor)) * (-FRIENDLY_FIRE_WEIGHT if friendly else 1.0)
		var help := _help(outcome)
		if not outcome.kills:
			effect += _status_swing(battle, outcome, friendly, threat)
			if outcome.swapper != null:
				effect += _swap_value(battle, actor, outcome, threat)
			else:
				effect += _push_value(battle, outcome) * (-1.0 if friendly else 1.0)
		total += effect + (help if friendly else -help)
		if not friendly:
			total += mini(outcome.drained, actor.max_hp - actor.hp)
	return total


## The temperament `unit` fights with: its side's commander for the enemy,
## none for heroes under the computer's control.
static func commander_of(battle: Battle, unit: Unit) -> Defs.CommanderDef:
	return battle.commander if unit.team == Unit.Team.ENEMY else null


## Damage dealt, scaled by how much the opposing side relies on the victim and
## by what the commander cares about.
static func _harm(outcome: Actions.Outcome, mood: Defs.CommanderDef = null) -> float:
	if outcome.damage <= 0:
		return 0.0
	var unit := outcome.unit
	var dealt := float(mini(outcome.damage, unit.hp))
	var amount := dealt * (mood.damage / 100.0 if mood != null else 1.0)
	if mood != null and mood.wounded > 0:
		amount += dealt * (1.0 - float(unit.hp) / unit.max_hp) * mood.wounded / 100.0
	if outcome.kills:
		var finish := KILL_VALUE * (PHASE_DISCOUNT if not unit.phases.is_empty() else 1.0)
		amount += finish * (mood.kills / 100.0 if mood != null else 1.0)
	return amount * outcome.unit.character.class_def.priority / 100.0


## Healing matters more the closer the patient is to falling.
static func _help(outcome: Actions.Outcome) -> float:
	var unit := outcome.unit
	var urgency := 2.0 - float(unit.hp) / unit.max_hp
	return outcome.heal * urgency + outcome.sp * 0.5


## Net gain from statuses applied and removed, positive when good for the actor's side.
static func _status_swing(
	battle: Battle, outcome: Actions.Outcome, friendly: bool, threat: ThreatMap
) -> float:
	var unit := outcome.unit
	var swing := 0.0
	for status in outcome.cleansed:
		if friendly:
			swing += status_weight(unit, status, unit.condition_of(status.id).turns)
	for effect in outcome.inflicted:
		var status := effect.status
		if unit.condition_of(status.id) != null:
			continue
		var weight := status_weight(unit, status, effect.duration)
		if not status.harmful and not _is_engaged(battle, unit, outcome.cell, threat):
			weight = 0.0
		# Harmful statuses are good against foes, helpful ones good on friends.
		swing += weight if status.harmful != friendly else -weight
	return swing


## How much a status changes a unit's usefulness over `turns` turns.
static func status_weight(unit: Unit, status: Defs.StatusDef, turns: int) -> float:
	var strength := maxi(unit.attack, unit.magic)
	var weight := absf(status.hp_per_turn) * turns
	if status.blocks.has("act"):
		weight += strength * turns
	elif status.blocks.has("move"):
		weight += (6.0 if unit.max_range == 1 else 2.0) * turns
	elif status.blocks.has("skill") and not unit.skills().is_empty():
		weight += 4.0 * turns
	for stat: String in status.modifiers:
		var change := absi(status.modifiers[stat])
		# A bonus to a stat the unit does not fight with is worth nothing.
		if (stat == "attack" or stat == "magic") and unit.stat(stat) < strength:
			change = 0
		weight += change * turns * 0.7
	return weight


## A buff is only worth casting on someone who is about to fight.
static func _is_engaged(battle: Battle, unit: Unit, cell: Vector2i, threat: ThreatMap) -> bool:
	if unit.team == battle.active_team and threat.expected_damage(unit, cell) > 0:
		return true
	var reach := unit.movement + unit.max_range
	return battle.units.any(
		func(other: Unit) -> bool:
			return other.is_alive() and other.team != unit.team and Grid.distance(cell, other.cell) <= reach
	)



## Fire lit under opponents is good, under friends bad; it burns them both
## at the start of their next turn.
static func _fire_value(
	battle: Battle, actor: Unit, action: Defs.ActionDef, origin: Vector2i, target: Vector2i
) -> float:
	if battle.field.fire_spread() == 0:
		return 0.0
	var centre := origin if action.target == "self" else target
	var value := 0.0
	for cell in battle.grid.cells_within(centre, 0, action.radius):
		var standing := battle.unit_at(cell)
		if standing != null and standing != actor and battle.field.can_burn(cell):
			value += Field.FIRE_DAMAGE * FIRE_WEIGHT * (-1.0 if standing.team == actor.team else 1.0)
	return value

## Trading places with a friend is worth the harm it is spared and the harm
## the actor takes on in its stead; with a foe, the reverse, plus a little for
## breaking up where it stood.
static func _swap_value(battle: Battle, actor: Unit, outcome: Actions.Outcome, threat: ThreatMap) -> float:
	var unit := outcome.unit
	if unit.team != actor.team:
		return _push_value(battle, outcome)
	var spared := threat.expected_damage(unit, unit.cell) - threat.expected_damage(unit, outcome.cell)
	var taken := threat.expected_damage(actor, outcome.swapped_to) - threat.expected_damage(actor, outcome.cell)
	return (spared - taken) * SWAP_WEIGHT


static func _push_value(battle: Battle, outcome: Actions.Outcome) -> float:
	if not outcome.pushed:
		return 0.0
	var unit := outcome.unit
	var lost_cover := battle.cover(unit, unit.cell) - battle.cover(unit, outcome.cell)
	var lost_support := battle.support_rank(unit, unit.cell) - battle.support_rank(unit, outcome.cell)
	return 1.0 + lost_cover * PUSH_WEIGHT + lost_support * BOND_BREAK_WEIGHT


## A summoned fighter is worth its staying power and bite, more so the nearer
## it appears to the opponents.
static func _summon_value(battle: Battle, actor: Unit, summon: Defs.EffectDef, cell: Vector2i) -> float:
	var level := actor.character.level
	var worth := (
		summon.summoned.stat_at("hp", level) * SUMMON_HEALTH_WEIGHT
		+ summon.summoned.stat_at("attack", level) * SUMMON_ATTACK_WEIGHT
	)
	var nearest := INF
	for other in battle.units:
		if other.is_alive() and other.team != actor.team:
			nearest = minf(nearest, Grid.distance(cell, other.cell))
	if nearest < INF:
		worth -= nearest * SUMMON_DISTANCE_WEIGHT
	return worth
