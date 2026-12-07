extends RefCounted
## Utility-based opponent. Every ready unit weighs each cell it can reach against
## each action it could take from there, and the best plan of the whole side is
## carried out first, so that later units build on what earlier ones achieved.
## When nobody can do anything worthwhile, units reposition one at a time.

const ActionScorer := preload("res://scripts/ai/action_scorer.gd")
const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Field := preload("res://scripts/field.gd")
const ThreatMap := preload("res://scripts/ai/threat_map.gd")
const Unit := preload("res://scripts/unit.gd")

## A guard wakes when an opponent comes this close.
const ALERT_RADIUS := 5
const EXPOSURE_WEIGHT := 0.35
## Extra caution about a cell where the unit expects to die.
const DEATH_PENALTY := 12.0
const COVER_WEIGHT := 0.8
## Value of standing beside a bonded partner, per rank.
const SUPPORT_WEIGHT := 1.5
## Share of what an aura is worth to each ally a bearer would stand near.
const AURA_WEIGHT := 0.5
## Most enemy steps a foresight plays out, against a turn that never ends.
const FORESIGHT_STEPS := 100
## How strongly a unit shuns ground that is on fire, per point of fire damage.
const FIRE_AVERSION := 2.0
## How strongly a unit shuns a trap it knows of, per point of its damage.
const TRAP_AVERSION := 1.5
## Worth of opening a chest, plus a point per item and per this much gold.
const CHEST_VALUE := 4.0
const CHEST_GOLD_PER_POINT := 25
## Worth of pushing a siege ladder off the wall while the climbers are below.
const LADDER_VALUE := 8.0


class Plan:
	var unit: Unit
	var destination: Vector2i
	## Null when the plan is only to move or wait.
	var action: Defs.ActionDef
	var target: Vector2i
	var score: float
	## The plan is to get down from the mount, or back up.
	var switch_mount := false
	## The object the unit works where it ends up, or null.
	var work: RefCounted

	func _init(who: Unit, to: Vector2i, value := 0.0, what: Defs.ActionDef = null, at := Vector2i.ZERO) -> void:
		unit = who
		destination = to
		score = value
		action = what
		target = at


static func take_turn(battle: Battle) -> void:
	while step(battle) != null:
		pass


## Plans and carries out one unit's turn. Returns null when the side is done.
static func step(battle: Battle) -> Plan:
	var plan := next_plan(battle)
	if plan != null:
		execute(battle, plan)
	return plan


static func next_plan(battle: Battle) -> Plan:
	if battle.is_over():
		return null
	var ready := battle.living(battle.active_team).filter(
		func(unit: Unit) -> bool: return not unit.has_acted
	)
	if ready.is_empty():
		return null
	var threat := ThreatMap.new(battle, battle.active_team)
	var best: Plan = null
	for unit: Unit in ready:
		_update_alert(battle, unit)
		var plan := _best_action(battle, unit, threat)
		# The badly hurt of a cautious commander only stay to finish someone.
		if plan != null and _is_falling_back(battle, unit) and not _kills(battle, plan):
			plan = null
		if plan != null and (best == null or plan.score > best.score):
			best = plan
	if best != null:
		return best
	if _is_falling_back(battle, ready[0]):
		return _fall_back(battle, ready[0], threat)
	return _reposition(battle, ready[0], threat)


static func execute(battle: Battle, plan: Plan) -> void:
	if plan.destination != plan.unit.cell:
		battle.move(plan.unit, plan.destination)
	if plan.action != null:
		battle.use(plan.unit, plan.action, plan.target)
	if plan.work != null:
		battle.work(plan.unit, plan.work)
	if plan.switch_mount:
		battle.switch_mount(plan.unit)
	if not plan.unit.has_acted:
		battle.wait(plan.unit)


static func _update_alert(battle: Battle, unit: Unit) -> void:
	if unit.behavior != "guard" or unit.alerted:
		return
	unit.alerted = unit.hp < unit.max_hp or battle.units.any(
		func(other: Unit) -> bool:
			return (
				other.is_alive()
				and other.team != unit.team
				and battle.can_see(unit.team, other)
				and Grid.distance(unit.cell, other.cell) <= ALERT_RADIUS
			)
	)


static func _is_stationary(battle: Battle, unit: Unit) -> bool:
	if unit.behavior == "hold" or (unit.behavior == "guard" and not unit.alerted):
		return true
	return _is_holding(battle, unit)


## A defensive commander keeps unhurt units in place until a foe they can see
## comes within its holding distance.
static func _is_holding(battle: Battle, unit: Unit) -> bool:
	var mood := ActionScorer.commander_of(battle, unit)
	if mood == null or mood.holds == 0 or unit.hp < unit.max_hp:
		return false
	return not battle.units.any(func(other: Unit) -> bool:
		return (
			other.is_alive() and other.team != unit.team and battle.can_see(unit.team, other)
			and Grid.distance(unit.cell, other.cell) <= mood.holds
		)
	)


## Whether `unit` is hurt badly enough that its commander pulls it back.
static func _is_falling_back(battle: Battle, unit: Unit) -> bool:
	var mood := ActionScorer.commander_of(battle, unit)
	return mood != null and unit.hp * 100 < unit.max_hp * mood.retreat_below


static func _kills(battle: Battle, plan: Plan) -> bool:
	if plan.action == null:
		return false
	var outcomes := Actions.forecast(battle, plan.unit, plan.action, plan.destination, plan.target)
	return outcomes.any(func(outcome: Actions.Outcome) -> bool:
		return outcome.kills and outcome.unit.team != plan.unit.team
	)


## The safest cell within reach, for a unit pulled back.
static func _fall_back(battle: Battle, unit: Unit, threat: ThreatMap) -> Plan:
	var best := Plan.new(unit, unit.cell, -INF)
	for cell in _candidate_cells(battle, unit):
		var score := _position_score(battle, unit, cell, threat)
		if score > best.score:
			best = Plan.new(unit, cell, score)
	return best


static func _candidate_cells(battle: Battle, unit: Unit) -> Array[Vector2i]:
	if _is_stationary(battle, unit) or unit.has_moved:
		return [unit.cell]
	return battle.destinations(unit)


## The most valuable combination of cell, action and target, if any is worth taking.
static func _best_action(battle: Battle, unit: Unit, threat: ThreatMap) -> Plan:
	var actions: Array[Defs.ActionDef] = [unit.attack_action()]
	actions.append_array(unit.skills())
	actions = actions.filter(
		func(action: Defs.ActionDef) -> bool: return battle.why_unusable(unit, action) == ""
	)
	var best: Plan = null
	for cell in _candidate_cells(battle, unit):
		var footing := _position_score(battle, unit, cell, threat)
		var here := actions.duplicate()
		if not unit.is_prevented("act"):
			here.append_array(battle.object_actions(unit, cell).filter(
				func(shot: Defs.ActionDef) -> bool: return unit.sp >= shot.cost
			))
		for action: Defs.ActionDef in here:
			for target in Actions.target_cells(battle, unit, action, cell):
				var value := ActionScorer.score(battle, unit, action, cell, target, threat)
				if value > 0.0 and (best == null or value + footing > best.score):
					best = Plan.new(unit, cell, value + footing, action, target)
		if unit.is_prevented("act"):
			continue
		for object in battle.workable(unit, cell):
			var worth := work_value(battle, unit, object)
			if worth > 0.0 and (best == null or worth + footing > best.score):
				best = Plan.new(unit, cell, worth + footing)
				best.work = object
	return best


## What working `object` is worth to `unit`, in rough hit points. Chests are
## worth their contents and ladders the climbers they leave stranded. Levers
## are only pulled to open a way (see _lever_plan).
static func work_value(battle: Battle, unit: Unit, object: Battle.MapObject) -> float:
	match object.kind:
		"chest":
			var count := 0
			for item: Defs.ItemDef in object.items:
				count += object.items[item]
			@warning_ignore("integer_division")
			return CHEST_VALUE + count + object.gold / CHEST_GOLD_PER_POINT
		"ladder":
			var climbers := battle.living(object.team as Unit.Team).filter(func(other: Unit) -> bool:
				return Grid.distance(other.cell, object.cell) <= battle.movement_of(other) + 1
			)
			return LADDER_VALUE + climbers.size() * 2.0
	return 0.0


## How comfortable a cell is to end the turn on.
static func _position_score(battle: Battle, unit: Unit, cell: Vector2i, threat: ThreatMap) -> float:
	var healing := mini(battle.grid.healing_at(cell), unit.max_hp - unit.hp)
	var mood := ActionScorer.commander_of(battle, unit)
	var cover_weight := COVER_WEIGHT * (mood.cover / 100.0 if mood != null else 1.0)
	var score := battle.cover(unit, cell) * cover_weight + healing
	score += battle.support_rank(unit, cell) * SUPPORT_WEIGHT
	score += _aura_value(battle, unit, cell)
	if battle.field.is_burning(cell):
		score -= Field.FIRE_DAMAGE * FIRE_AVERSION
	if battle.field.is_exposed(cell, unit.is_flying()):
		score -= battle.field.lightning_damage() * FIRE_AVERSION
	if cell != unit.cell and battle.known_trap(unit, cell) and battle.object_rules != null:
		score -= battle.object_rules.trap_damage * TRAP_AVERSION
	var danger := threat.expected_damage(unit, cell)
	# The wounded think harder about where they stand.
	var caution := unit.character.class_def.caution / 100.0 * (2.0 - float(unit.hp) / unit.max_hp)
	if mood != null:
		caution *= mood.caution / 100.0
	score -= danger * caution * EXPOSURE_WEIGHT
	if danger >= unit.hp:
		score -= DEATH_PENALTY * caution
	return score


## Nothing to hit: walk towards where the unit will next be useful.
static func _reposition(battle: Battle, unit: Unit, threat: ThreatMap) -> Plan:
	if _is_stationary(battle, unit):
		return Plan.new(unit, unit.cell)
	var goals := _patients(battle, unit)
	if goals.is_empty():
		goals = _firing_positions(battle, unit, true)
	if goals.is_empty():
		# Nobody in sight: march on the sounds of battle.
		goals = _firing_positions(battle, unit, false)
	goals.merge(_ballista_posts(battle, unit))
	var remount := _mount_plan(battle, unit, goals)
	if remount != null:
		return remount
	var field := battle.grid.distance_field(goals, unit.move_type, battle.blocked_for(unit))
	if not field.has(unit.cell):
		# The way is sealed by opponents, so head for the blockade.
		field = battle.grid.distance_field(goals, unit.move_type)
	if not field.has(unit.cell):
		var lever := _lever_plan(battle, unit, goals)
		if lever != null:
			return lever
		var breach := _breach(battle, unit, goals)
		if breach != null:
			return breach
	var best := Plan.new(unit, unit.cell, -INF)
	for cell in _candidate_cells(battle, unit):
		if not field.has(cell):
			continue
		var score: float = _position_score(battle, unit, cell, threat) * 0.5 - field[cell]
		if score > best.score:
			best = Plan.new(unit, cell, score)
	return best



## Getting down, or back up, when the goals are closer that way counting the
## turn it takes; a rider facing marsh or thick woods dismounts. Null otherwise.
static func _mount_plan(battle: Battle, unit: Unit, goals: Dictionary) -> Plan:
	if unit.has_moved or not battle.can_switch_mount(unit):
		return null
	var ride := unit.character.class_def.mount
	var other := unit.character.class_def.move_type if unit.mounted else ride.move_type
	var change: int = ride.modifiers.get("movement", 0) * (-1 if unit.mounted else 1)
	var now := battle.grid.distance_field(goals, unit.move_type)
	var then := battle.grid.distance_field(goals, other)
	if not then.has(unit.cell):
		return null
	var turns_now: float = now.get(unit.cell, INF) / maxi(battle.movement_of(unit), 1)
	var turns_then: float = then[unit.cell] / maxi(battle.movement_of(unit) + change, 1) + 1.0
	if turns_then >= turns_now:
		return null
	var plan := Plan.new(unit, unit.cell)
	plan.switch_mount = true
	return plan

## Cells from which `unit` could basic-attack an opponent, each with a handicap
## that makes frail and important opponents more attractive to walk towards.
## With `seen_only`, opponents hidden by the weather are left out.
static func _firing_positions(battle: Battle, unit: Unit, seen_only: bool) -> Dictionary:
	var goals := {}
	for other in battle.units:
		if not other.is_alive() or other.team == unit.team:
			continue
		if seen_only and not battle.can_see(unit.team, other):
			continue
		var handicap := (
			float(other.hp) / other.max_hp * 2.0
			+ maxf(150.0 - other.character.class_def.priority, 0.0) / 50.0
		)
		for cell in battle.grid.cells_within(other.cell, unit.min_range, unit.max_range):
			goals[cell] = minf(handicap, goals.get(cell, INF))
	return goals


## For healers: cells within reach of an ally who badly needs them.
static func _patients(battle: Battle, unit: Unit) -> Dictionary:
	var goals := {}
	for action in unit.skills():
		var heals := action.effects.any(func(effect: Defs.EffectDef) -> bool: return effect.kind == "heal")
		if action.target != "ally" or not heals:
			continue
		for ally in battle.living(unit.team):
			if ally == unit or ally.hp * 3 > ally.max_hp * 2:
				continue
			for cell in battle.grid.cells_within(ally.cell, action.min_range, action.max_range):
				goals[cell] = float(ally.hp) / ally.max_hp
	return goals


## Free, loaded ballistae with an opponent in reach of their shot, for a unit
## that could crew one. Such a post is as tempting as the frailest target.
static func _ballista_posts(battle: Battle, unit: Unit) -> Dictionary:
	var posts := {}
	for object in battle.objects:
		if object.kind != "ballista" or battle.object_actions(unit, object.cell).is_empty():
			continue
		var crew := battle.unit_at(object.cell)
		if crew != null and crew != unit:
			continue
		var shot := battle.object_rules.ballista
		var in_reach := battle.units.any(func(other: Unit) -> bool:
			var gap := Grid.distance(other.cell, object.cell)
			return (
				other.is_alive() and other.team != unit.team and battle.can_see(unit.team, other)
				and gap >= shot.min_range and gap <= shot.max_range
			)
		)
		if in_reach:
			posts[object.cell] = 0.0
	return posts


## Walled off: a lever within reach whose pull would open a way to the goals,
## or a walk towards one. Null when no lever helps.
static func _lever_plan(battle: Battle, unit: Unit, goals: Dictionary) -> Plan:
	if unit.is_prevented("act"):
		return null
	var levers := battle.objects.filter(func(object: Battle.MapObject) -> bool:
		return object.kind == "lever" and _opens_way(battle, unit, object, goals)
	)
	if levers.is_empty():
		return null
	for cell in _candidate_cells(battle, unit):
		for object in battle.workable(unit, cell):
			if levers.has(object):
				var plan := Plan.new(unit, cell)
				plan.work = object
				return plan
	var posts := {}
	for lever: Battle.MapObject in levers:
		for cell in battle.grid.cells_within(lever.cell, 0, 1):
			posts[cell] = 0.0
	var field := battle.grid.distance_field(posts, unit.move_type, battle.blocked_for(unit))
	var best: Plan = null
	for cell in _candidate_cells(battle, unit):
		if field.has(cell) and (best == null or -field[cell] > best.score):
			best = Plan.new(unit, cell, -field[cell])
	return best


## Whether pulling `lever` would let `unit` walk to one of `goals`.
static func _opens_way(battle: Battle, unit: Unit, lever: Battle.MapObject, goals: Dictionary) -> bool:
	if lever.verb_for(unit.team) == "":
		return false
	var after := battle.grid.copy()
	for i in lever.cells.size():
		after.set_terrain(lever.cells[i], lever.original[i] if lever.pulled else lever.symbol)
	return after.distance_field(goals, unit.move_type).has(unit.cell)


## Walled off from every goal: strike the structure nearest them that the unit
## can reach, so that the way opens. Null when there is none.
static func _breach(battle: Battle, unit: Unit, goals: Dictionary) -> Plan:
	var attack := unit.attack_action()
	var best: Plan = null
	for cell in _candidate_cells(battle, unit):
		for target in Actions.target_cells(battle, unit, attack, cell):
			if battle.unit_at(target) != null:
				continue
			var nearest := INF
			for goal: Vector2i in goals:
				nearest = minf(nearest, Grid.distance(target, goal))
			if best == null or -nearest > best.score:
				best = Plan.new(unit, cell, -nearest, attack, target)
	return best


## What a bearer of an aura would give the allies within its reach from `cell`.
static func _aura_value(battle: Battle, unit: Unit, cell: Vector2i) -> float:
	var class_def := unit.character.class_def
	if class_def.aura == null:
		return 0.0
	var value := 0.0
	for ally in battle.living(unit.team):
		var apart := absi(ally.cell.x - cell.x) + absi(ally.cell.y - cell.y)
		if ally != unit and apart <= class_def.aura_radius:
			value += ActionScorer.status_weight(ally, class_def.aura, class_def.aura.duration) * AURA_WEIGHT
	return value


## What the enemy would do if the heroes ended their turn now, played out on a
## copy of the battle: a line for each foe the heroes can see that acts.
static func foresee(battle: Battle) -> Array[String]:
	var lines: Array[String] = []
	var copy: Battle = battle.snapshot()
	copy.end_turn()
	var turn := copy.turn
	var steps := 0
	while copy.active_team == Unit.Team.ENEMY and copy.turn == turn and steps < FORESIGHT_STEPS:
		steps += 1
		var plan := next_plan(copy)
		if plan == null:
			break
		var index := copy.units.find(plan.unit)
		var seen := index < battle.units.size() and battle.can_see(Unit.Team.PLAYER, battle.units[index])
		var health := {}
		for hero in copy.living(Unit.Team.PLAYER):
			health[hero] = hero.hp
		var from := plan.unit.cell
		execute(copy, plan)
		if seen:
			lines.append("%s: %s" % [plan.unit.name, _foreseen(plan, from, health)])
	return lines


## "moves to 3,4, hits Aldric for 6" for a plan carried out from `from`, with
## the heroes' health before it in `health`.
static func _foreseen(plan: Plan, from: Vector2i, health: Dictionary) -> String:
	var parts: Array[String] = []
	if plan.unit.cell != from:
		parts.append("moves to %d,%d" % [plan.unit.cell.x, plan.unit.cell.y])
	var struck := false
	for hero: Unit in health:
		if hero.hp < health[hero]:
			struck = true
			parts.append("hits %s for %d%s" % [hero.name, health[hero] - hero.hp, " - falls" if not hero.is_alive() else ""])
	if not struck and plan.action != null:
		parts.append("uses " + plan.action.name)
	return ", ".join(parts) if not parts.is_empty() else "holds its ground"
