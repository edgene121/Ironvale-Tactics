extends RefCounted
## Rules of one battle: unit placement, movement, combat and turn order.
## Holds no scene nodes, so it can be tested headlessly.

const Actions := preload("res://scripts/actions.gd")
const BattleLog := preload("res://scripts/battle_log.gd")
const Bonds := preload("res://scripts/bonds.gd")
const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Experience := preload("res://scripts/experience.gd")
const Field := preload("res://scripts/field.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Inventory := preload("res://scripts/inventory.gd")
const MapObject := preload("res://scripts/map_object.gd")
const ObjectRules := preload("res://scripts/data/object_rules.gd")
const MissionEvents := preload("res://scripts/mission_events.gd")
const Objective := preload("res://scripts/objective.gd")
const Unit := preload("res://scripts/unit.gd")

signal message(text: String)
## Something visible happened on a cell. `kind` is "damage", "heal", "sp",
## "status", "level" or "bond".
signal unit_affected(cell: Vector2i, kind: String, text: String)
## A scripted event has somebody speak: EventDef.Line entries.
signal spoken(lines: Array)

## Skill points every unit recovers at the start of its team's turn.
const SP_PER_TURN := 1


## Units that join at the start of a later player turn.
class Wave:
	var turn: int
	var units: Array[Unit] = []

	func _init(arrival: int) -> void:
		turn = arrival


var grid: Grid
## Weather and fire.
var field: Field
## The enemy commander's temperament, or null for an even-handed one.
var commander: Defs.CommanderDef
var objective := Objective.new()
## Empty for battles that do not belong to a mission.
var mission_id := ""
var units: Array[Unit] = []
## The cells the company may start on, for arranging it before the first order.
var deployment: Array[Vector2i] = []
## Set when the heroes give the battle up, which loses it.
var withdrawn := false
## The company's supplies, which heroes use consumables from.
var inventory := Inventory.new()
## Support bonds between the heroes, which grow during the battle.
var bonds := Bonds.new(null)
## Waves still to come, in any order.
var waves: Array[Wave] = []
## The mission's scripted events and which have happened.
var events := MissionEvents.new()
## Levers, chests, traps, ballistae and ladders on the map.
var objects: Array[MapObject] = []
## How objects behave; null when the game has no rules for them.
var object_rules: ObjectRules
## Gold the company has found in chests, paid out with a victory.
var found_gold := 0
var active_team: Unit.Team = Unit.Team.PLAYER
var turn := 1
## Orders, words and tallies, for the replay and the report.
var record := BattleLog.new()


func _init(battle_grid: Grid) -> void:
	grid = battle_grid
	field = Field.new(grid)
	message.connect(_log_message)


func add_unit(unit: Unit) -> void:
	assert(grid.is_passable(unit.cell, unit.move_type), "Unit placed on impassable terrain")
	assert(unit_at(unit.cell) == null, "Two units placed on one cell")
	units.append(unit)


## Whether the company may still be arranged on its starting cells: on the
## heroes' first turn, before any order is given.
func can_rearrange() -> bool:
	return turn == 1 and active_team == Unit.Team.PLAYER and record.commands.is_empty() \
		and deployment.size() > 1 and not is_over()


## Puts the hero `unit` on the starting cell `cell`, swapping places with any
## hero already there. Not an order: the battle starts from wherever they stand.
func rearrange(unit: Unit, cell: Vector2i) -> bool:
	if not can_rearrange() or unit.team != Unit.Team.PLAYER or not deployment.has(cell) or unit.cell == cell:
		return false
	var other := unit_at(cell)
	if other != null and other.team != Unit.Team.PLAYER:
		return false
	if other != null and grid.move_cost(unit.cell, other.move_type) == 0:
		return false
	if grid.move_cost(cell, unit.move_type) == 0:
		return false
	if other != null:
		other.cell = unit.cell
	unit.cell = cell
	return true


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


## How far `unit` can walk this turn, the weather included.
func movement_of(unit: Unit) -> int:
	return maxi(unit.movement + field.movement_change(), 1)


## Whether `team` can see `unit`: its own side always, others only within
## sight of one of the team's units when the weather limits it.
func can_see(team: Unit.Team, unit: Unit) -> bool:
	var reach := field.sight()
	if reach == 0 or unit.team == team:
		return true
	return units.any(func(other: Unit) -> bool:
		return other.is_alive() and other.team == team and Grid.distance(other.cell, unit.cell) <= reach
	)


## Whether any unit of `team` can see `cell`.
func sees_cell(team: Unit.Team, cell: Vector2i) -> bool:
	var reach := field.sight()
	return reach == 0 or units.any(func(other: Unit) -> bool:
		return other.is_alive() and other.team == team and Grid.distance(other.cell, cell) <= reach
	)


## Cells where `unit` may end its move. Allies can be passed but not stood on.
func destinations(unit: Unit) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if unit.has_moved or unit.has_acted:
		return result
	if unit.is_prevented("move"):
		result.append(unit.cell)
		return result
	for cell: Vector2i in grid.search(unit.cell, movement_of(unit), unit.move_type, blocked_for(unit)):
		var occupant := unit_at(cell)
		if occupant == null or occupant == unit:
			result.append(cell)
	return result


func move(unit: Unit, target: Vector2i) -> bool:
	if not _can_command(unit) or not destinations(unit).has(target):
		return false
	_order(BattleLog.Command.new("move", units.find(unit), target))
	unit_tally(unit).distance += Grid.distance(unit.cell, target)
	unit.move_origin = unit.cell
	unit.cell = target
	unit.has_moved = true
	_spot_traps()
	_spring_trap(unit)
	return true


## A unit may take its move back until it acts, unless the old cell was taken.
func can_undo_move(unit: Unit) -> bool:
	return (
		_can_command(unit) and unit.has_moved and unit.move_origin != unit.cell
		and unit_at(unit.move_origin) in [null, unit]
	)


func undo_move(unit: Unit) -> bool:
	if not can_undo_move(unit):
		return false
	_order(BattleLog.Command.new("undo", units.find(unit)))
	unit_tally(unit).distance -= Grid.distance(unit.cell, unit.move_origin)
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
	if action.kind == "ballista" and not object_actions(actor, actor.cell).has(action):
		return "No loaded ballista here"
	if action.kind == "item" and (actor.team != Unit.Team.PLAYER or inventory.item_for(action) == null):
		return "None left"
	var summon := action.summon_effect()
	if summon != null and summons_of(actor).size() >= summon.limit:
		return "Too many summoned"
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
	_order(BattleLog.Command.new("use", units.find(actor), target, action.id))
	var outcomes := Actions.forecast(self, actor, action, actor.cell, target)
	actor.sp -= action.cost
	actor.has_acted = true
	if action.kind == "ballista":
		object_at(actor.cell).shots -= 1
	if action.kind == "item":
		inventory.remove(inventory.item_for(action))
	if action.kind != "attack":
		message.emit("%s uses %s" % [actor.name, action.name])
	_tally_outcomes(actor, outcomes)
	Actions.apply(self, outcomes)
	for outcome in outcomes:
		_report(actor, outcome)
	_strike_structure(actor, action, target)
	_set_alight(actor, action, target)
	_drain(actor, outcomes)
	var summon := action.summon_effect()
	if summon != null:
		_summon(actor, summon, target)
	_settle_falls()
	check_events()
	if actor.team != Unit.Team.PLAYER:
		return true
	var lesson := Experience.award_for(actor, outcomes)
	if actor.is_alive() and action.kind != "item":
		_reward(actor, lesson)
	if lesson > 0:
		_strengthen_bonds(actor, outcomes)
	return true


## Living units `summoner` has called up.
func summons_of(summoner: Unit) -> Array[Unit]:
	var result: Array[Unit] = []
	for unit in units:
		if unit.is_alive() and unit.summoner == summoner:
			result.append(unit)
	return result


## The hero beside `cell` with whom `unit` shares the strongest bond, or null.
## Only heroes have bonds.
func supporter(unit: Unit, cell: Vector2i) -> Unit:
	if unit.team != Unit.Team.PLAYER or bonds.rules == null:
		return null
	var best: Unit = null
	var best_rank := 0
	for other in units:
		if other == unit or not other.is_alive() or other.team != unit.team:
			continue
		if Grid.distance(other.cell, cell) != 1:
			continue
		var rank := bonds.rank(unit.name, other.name)
		if rank > best_rank:
			best = other
			best_rank = rank
	return best


## The bond rank `unit` would fight with if it stood on `cell`, or 0.
func support_rank(unit: Unit, cell: Vector2i) -> int:
	var partner := supporter(unit, cell)
	return bonds.rank(unit.name, partner.name) if partner != null else 0


func can_attack(attacker: Unit, target: Unit) -> bool:
	return target.is_alive() and can_use(attacker, attacker.attack_action(), target.cell)


func attack(attacker: Unit, target: Unit) -> bool:
	return target.is_alive() and use(attacker, attacker.attack_action(), target.cell)


func wait(unit: Unit) -> void:
	if _can_command(unit):
		_order(BattleLog.Command.new("wait", units.find(unit)))
		unit.has_acted = true
		check_events()


## Whether `unit` may get down from its mount, or back up, where it stands.
## A rider cannot mount where its beast could not stand.
func can_switch_mount(unit: Unit) -> bool:
	if not _can_command(unit) or not unit.can_ride() or unit.is_prevented("act"):
		return false
	var class_def := unit.character.class_def
	var after := class_def.move_type if unit.mounted else class_def.mount.move_type
	return grid.is_passable(unit.cell, after)


## Gets down from the mount or back onto it. Costs the unit's action.
func switch_mount(unit: Unit) -> bool:
	if not can_switch_mount(unit):
		return false
	_order(BattleLog.Command.new("mount", units.find(unit)))
	var ride := unit.character.class_def.mount
	unit.mounted = not unit.mounted
	unit.has_acted = true
	if unit.mounted:
		message.emit("%s mounts the %s" % [unit.name, ride.name.to_lower()])
	else:
		message.emit("%s gets down from the %s" % [unit.name, ride.name.to_lower()])
	unit_affected.emit(unit.cell, "status", "Mounted" if unit.mounted else "On foot")
	check_events()
	return true


## Defense the ground gives `unit` on `cell`. Flyers take none.
func cover(unit: Unit, cell: Vector2i) -> int:
	return 0 if unit.is_flying() else grid.defense_at(cell)


func end_turn() -> void:
	if is_over():
		return
	_order(BattleLog.Command.new("end_turn"))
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
		record.close_round()
		turn += 1
		for cell in field.pass_round():
			message.emit("The fire at %s burns out" % cell)
		if is_over():
			return
		_admit_reinforcements()
	for unit in living(active_team):
		_begin_turn(unit)
	_raise_banners()
	_spot_traps()
	check_events()


## The heroes give the battle up on their turn: it is lost, as if they had
## all fallen, but those standing are not hurt. An order, so replays end there.
func withdraw() -> bool:
	if is_over() or active_team != Unit.Team.PLAYER:
		return false
	_order(BattleLog.Command.new("withdraw"))
	withdrawn = true
	message.emit("The company withdraws from the field")
	return true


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
			_arrive(unit)


## Sets off every scripted event whose moment has come, including those that
## wait for a flag another one sets. Safe to call at any time: each event
## happens once.
func check_events() -> void:
	var due := events.due(self)
	while not due.is_empty() and not is_over():
		for event in due:
			_happen(event)
		due = events.due(self)


func _happen(event: MissionEvents.EventDef) -> void:
	var arriving := events.take(event)
	for effect in event.effects:
		match effect.kind:
			"say":
				for line in effect.lines:
					message.emit("%s: %s" % [line.speaker, line.text])
				spoken.emit(effect.lines)
			"reinforce":
				for unit in arriving:
					_arrive(unit)
					# Newcomers wait for their side's next turn.
					unit.has_acted = unit.team == active_team
				arriving.clear()
			"objective":
				objective = effect.objective
				message.emit(effect.announcement if effect.announcement != "" else "New objective: " + objective.describe())
			"terrain":
				_reshape(effect.cells, effect.symbol)
				if effect.announcement != "":
					message.emit(effect.announcement)
			"orders":
				for unit in living(Unit.Team.ENEMY):
					if effect.units.is_empty() or effect.units.has(unit.name):
						unit.behavior = effect.behavior
						unit.alerted = true


## Turns `cells` into the terrain `symbol`, leaving alone any cell where the
## unit standing there could not stand afterwards.
func _reshape(cells: Array[Vector2i], symbol: String) -> void:
	for cell in cells:
		var standing := unit_at(cell)
		var ground: Defs.TerrainDef = grid.terrain_table()[symbol]
		if standing != null and ground.cost_for(standing.move_type) == 0:
			continue
		grid.set_terrain(cell, symbol)
		if not ground.flammable:
			field.fires.erase(cell)
		unit_affected.emit(cell, "status", ground.name)


func _arrive(unit: Unit) -> void:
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


## Every bearer of an aura on the side whose turn begins renews its condition
## on the allies around it, unless it is kept from acting.
func _raise_banners() -> void:
	for bearer in living(active_team):
		var class_def := bearer.character.class_def
		if class_def.aura == null or bearer.is_prevented("act"):
			continue
		for ally in living(active_team):
			var apart := absi(ally.cell.x - bearer.cell.x) + absi(ally.cell.y - bearer.cell.y)
			if ally == bearer or apart > class_def.aura_radius:
				continue
			ally.add_condition(class_def.aura, class_def.aura.duration, true)
			unit_affected.emit(ally.cell, "status", class_def.aura.name)


## Damage from the ground or the sky as a turn begins, told with `report`.
## Returns whether the unit still stands.
func _harm_at_start(unit: Unit, amount: int, report: String) -> bool:
	_tally_harm(unit, amount)
	unit.take_damage(amount)
	unit_affected.emit(unit.cell, "damage", "-%d" % amount)
	message.emit(report % unit.name)
	if unit.is_alive():
		return true
	message.emit("%s falls" % unit.name)
	_settle_falls()
	return false


## Recovery, then healing ground, then the ongoing effects of conditions.
func _begin_turn(unit: Unit) -> void:
	unit.reset_turn()
	unit.restore_sp(field.sp_recovery(SP_PER_TURN))
	if field.is_burning(unit.cell) and not unit.is_flying():
		if not _harm_at_start(unit, Field.FIRE_DAMAGE, "%s is caught in the flames"):
			return
	if field.is_exposed(unit.cell, unit.is_flying()):
		if not _harm_at_start(unit, field.lightning_damage(), "%s is struck by lightning"):
			return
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
			_tally_harm(unit, -change)
			unit.take_damage(-change)
			unit_affected.emit(unit.cell, "damage", "-%d" % -change)
			message.emit("%s suffers %d from being %s" % [unit.name, -change, condition.status.name.to_lower()])
			if not unit.is_alive():
				message.emit("%s falls" % unit.name)
				_settle_falls()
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
	if outcome.swapper != null:
		message.emit("%s and %s trade places" % [actor.name, target.name])
	elif outcome.pushed:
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


## Heroes beside a useful action grow closer to the one who took it, and so
## does anyone it healed or strengthened.
func _strengthen_bonds(actor: Unit, outcomes: Array[Actions.Outcome]) -> void:
	var rules := bonds.rules
	if rules == null:
		return
	var felled := outcomes.any(func(outcome: Actions.Outcome) -> bool: return outcome.kills)
	var earned := {}
	for ally in living(actor.team):
		if ally != actor and Grid.distance(ally.cell, actor.cell) == 1:
			earned[ally] = rules.side_by_side + (rules.shared_kill if felled else 0)
	for outcome in outcomes:
		var ally := outcome.unit
		if ally != actor and ally.team == actor.team and ally.is_alive() and Experience.helped(outcome):
			earned[ally] = earned.get(ally, 0) + rules.aid
	for ally: Unit in earned:
		var rank := bonds.add(actor.name, ally.name, earned[ally])
		if rank > 0:
			var title := bonds.rank_name(rank)
			unit_affected.emit(ally.cell, "bond", "Bond " + title)
			message.emit("%s and %s reach bond rank %s" % [actor.name, ally.name, title])


func _can_command(unit: Unit) -> bool:
	return unit.is_alive() and unit.team == active_team and not unit.has_acted and not is_over()


## Health drained from the targets goes to the actor.
func _drain(actor: Unit, outcomes: Array[Actions.Outcome]) -> void:
	var total := 0
	for outcome in outcomes:
		total += outcome.drained
	total = mini(total, actor.max_hp - actor.hp)
	if total > 0 and actor.is_alive():
		actor.heal(total)
		unit_affected.emit(actor.cell, "heal", "+%d" % total)
		message.emit("%s drains %d HP" % [actor.name, total])


## A new unit on `cell`, on the summoner's side, at the summoner's level. It
## acts from its side's next turn.
func _summon(actor: Unit, effect: Defs.EffectDef, cell: Vector2i) -> void:
	var who := Character.new(effect.summoned.name, effect.summoned, actor.character.level)
	var unit := Unit.new(who, actor.team, cell)
	unit.summoner = actor
	unit.has_acted = true
	units.append(unit)
	unit_affected.emit(cell, "status", "Summoned")
	message.emit("%s calls up a %s" % [actor.name, effect.summoned.name.to_lower()])


## Struck-down units with forms left rise in the next one. Summoned units
## crumble once their summoner is gone for good.
func _settle_falls() -> void:
	for unit in units:
		if unit.is_alive() or unit.phases.is_empty():
			continue
		var phase: Unit.Phase = unit.phases.pop_front()
		unit.become(phase.character)
		unit_affected.emit(unit.cell, "status", "Rises")
		message.emit(phase.announcement if phase.announcement != "" else "%s rises again" % unit.name)
	for unit in units:
		if unit.is_alive() and unit.summoner != null and not unit.summoner.is_alive():
			unit.take_damage(unit.hp)
			message.emit("%s crumbles to dust" % unit.name)
	for unit in units:
		if not unit.is_alive() and (not unit.loot.is_empty() or unit.loot_gold > 0):
			_recover_loot(unit)


## An attack aimed at an empty structure wears it down, and may break it.
func _strike_structure(actor: Unit, action: Defs.ActionDef, target: Vector2i) -> void:
	if unit_at(target) != null or not grid.is_structure(target):
		return
	var amount := Actions.structure_damage(actor, action)
	var name := grid.terrain_at(target).name
	if grid.wear(target, amount):
		unit_affected.emit(target, "damage", "Broken")
		message.emit("%s breaks the %s" % [actor.name, name.to_lower()])
	else:
		unit_affected.emit(target, "damage", "-%d" % amount)
		message.emit("%s strikes the %s (%d left)" % [actor.name, name.to_lower(), grid.structure_left(target)])


## Fire-bearing actions set flammable ground in their area alight.
func _set_alight(actor: Unit, action: Defs.ActionDef, target: Vector2i) -> void:
	if not Actions.ignites(action):
		return
	var centre := actor.cell if action.target == "self" else target
	for cell in field.ignite(grid.cells_within(centre, 0, action.radius)):
		unit_affected.emit(cell, "status", "Fire")
		message.emit("The %s at %s catches fire" % [grid.terrain_at(cell).name.to_lower(), cell])


## A copy of the battle as it stands, sharing nothing that changes, which a
## replay starts from.
func snapshot() -> RefCounted:
	var copy: RefCounted = get_script().new(grid.copy())
	copy.field.weather = field.weather
	copy.field.fires = field.fires.duplicate()
	copy.objective = objective
	copy.commander = commander
	copy.mission_id = mission_id
	copy.deployment = deployment.duplicate()
	copy.inventory = inventory.clone()
	copy.bonds = bonds.clone()
	copy.active_team = active_team
	copy.turn = turn
	copy.events = events.copy()
	copy.object_rules = object_rules
	copy.found_gold = found_gold
	for object in objects:
		copy.objects.append(object.copy())
	for unit in units:
		copy.units.append(unit.copy())
	for i in units.size():
		if units[i].summoner != null:
			copy.units[i].summoner = copy.units[units.find(units[i].summoner)]
	for wave in waves:
		var again := Wave.new(wave.turn)
		for unit in wave.units:
			again.units.append(unit.copy())
		copy.waves.append(again)
	return copy


## The tally of `unit` in the battle record.
func unit_tally(unit: Unit) -> BattleLog.Tally:
	return record.tally(units.find(unit), unit.name, unit.team)


## Notes an order before it changes anything, so the record knows the state
## the first one was given in.
func _order(command: BattleLog.Command) -> void:
	if record.start == null:
		record.start = snapshot()
	record.add_command(command)


func _log_message(text: String) -> void:
	record.add_line(turn, active_team, text)


## Called before the outcomes are applied, so that overkill is not counted.
func _tally_outcomes(actor: Unit, outcomes: Array[Actions.Outcome]) -> void:
	var mine := unit_tally(actor)
	mine.actions += 1
	for outcome in outcomes:
		var theirs := unit_tally(outcome.unit)
		var friendly := outcome.unit.team == actor.team
		if outcome.damage > 0:
			var dealt := mini(outcome.damage, outcome.unit.hp)
			theirs.damage_taken += dealt
			if not friendly:
				mine.damage_dealt += dealt
		mine.healing += outcome.heal + outcome.drained
		if outcome.kills:
			theirs.falls += 1
			if not friendly:
				mine.kills += 1
		for effect in outcome.inflicted:
			if effect.status.harmful != friendly:
				mine.statuses += 1


## Damage about to be taken outside anyone's action, from fire or a
## lingering ailment.
func _tally_harm(unit: Unit, amount: int) -> void:
	var harmed := unit_tally(unit)
	harmed.damage_taken += mini(amount, unit.hp)
	if amount >= unit.hp:
		harmed.falls += 1


## --- Map objects ---------------------------------------------------------------


## Sets out copies of a mission's objects. Levers remember the ground they
## change, and ladders turn the wall they lean on into ground that can be climbed.
func place_objects(templates: Array[MapObject], rules: ObjectRules) -> void:
	object_rules = rules
	for template in templates:
		var placed: MapObject = template.copy()
		if placed.kind == "lever":
			placed.original.clear()
			for cell in placed.cells:
				placed.original.append(grid.terrain_at(cell).symbol)
		if placed.kind == "ladder" and rules != null:
			placed.wall = grid.terrain_at(placed.cell).symbol
			grid.set_terrain(placed.cell, rules.ladder_terrain)
		objects.append(placed)


## The object on `cell`, spent or not, or null.
func object_at(cell: Vector2i) -> MapObject:
	for object in objects:
		if object.cell == cell:
			return object
	return null


## Objects `unit` could work if it stood on `origin`: levers and chests beside
## or under it, and the other side's ladders beside it with nobody on them.
func workable(unit: Unit, origin: Vector2i) -> Array[MapObject]:
	var result: Array[MapObject] = []
	for object in objects:
		if object.verb_for(unit.team) == "" or not object.is_seen_by(unit.team):
			continue
		var gap := Grid.distance(object.cell, origin)
		if object.kind == "ladder":
			var standing := unit_at(object.cell)
			if gap != 1 or (standing != null and standing != unit):
				continue
		elif gap > 1:
			continue
		result.append(object)
	return result


func can_work(unit: Unit, object: MapObject) -> bool:
	return _can_command(unit) and not unit.is_prevented("act") and workable(unit, unit.cell).has(object)


## Works `object`, which costs the unit its action.
func work(unit: Unit, object: MapObject) -> bool:
	if not can_work(unit, object):
		return false
	_order(BattleLog.Command.new("work", units.find(unit), object.cell))
	unit.has_acted = true
	unit_tally(unit).actions += 1
	match object.kind:
		"lever":
			_pull(unit, object)
		"chest":
			_open_chest(unit, object)
		"ladder":
			object.toppled = true
			grid.set_terrain(object.cell, object.wall)
			unit_affected.emit(object.cell, "status", "Toppled")
			message.emit("%s pushes the ladder off the wall" % unit.name)
	check_events()
	return true


## Actions the ground offers a unit on `origin`: the shot of a loaded
## ballista, for anyone on foot.
func object_actions(unit: Unit, origin: Vector2i) -> Array[Defs.ActionDef]:
	var result: Array[Defs.ActionDef] = []
	var object := object_at(origin)
	if object_rules != null and object != null and object.kind == "ballista" and object.shots > 0 and not unit.mounted:
		result.append(object_rules.ballista)
	return result


## Whether `unit` knows of a trap on `cell` that would spring on it.
func known_trap(unit: Unit, cell: Vector2i) -> bool:
	var object := object_at(cell)
	return (
		object != null and object.kind == "trap" and not object.sprung and object.team != unit.team
		and object.is_seen_by(unit.team) and not unit.is_flying()
	)


## A lever changes its cells, or changes them back. Cells that have since
## become something else, such as a gate broken down, are left alone.
func _pull(unit: Unit, lever: MapObject) -> void:
	for i in lever.cells.size():
		var cell: Array[Vector2i] = [lever.cells[i]]
		var now := grid.terrain_at(cell[0]).symbol
		if lever.pulled and now == lever.symbol:
			_reshape(cell, lever.original[i])
		elif not lever.pulled and now == lever.original[i]:
			_reshape(cell, lever.symbol)
	lever.pulled = not lever.pulled
	message.emit("%s pulls the lever" % unit.name)


## Heroes take what a chest holds; the enemy carries it off, and drops it
## when it falls.
func _open_chest(unit: Unit, chest: MapObject) -> void:
	chest.opened = true
	var found := chest.items.duplicate()
	if unit.team == Unit.Team.PLAYER:
		for item: Defs.ItemDef in found:
			inventory.add(item, found[item])
		found_gold += chest.gold
		message.emit("%s opens the chest: %s" % [unit.name, MapObject.contents(found, chest.gold)])
	else:
		for item: Defs.ItemDef in found:
			unit.loot[item] = unit.loot.get(item, 0) + found[item]
		unit.loot_gold += chest.gold
		message.emit("%s plunders the chest" % unit.name)
	unit_affected.emit(chest.cell, "status", "Opened")


func _recover_loot(unit: Unit) -> void:
	if unit.team != Unit.Team.PLAYER:
		for item: Defs.ItemDef in unit.loot:
			inventory.add(item, unit.loot[item])
		found_gold += unit.loot_gold
		message.emit("%s drops the stolen goods: %s" % [unit.name, MapObject.contents(unit.loot, unit.loot_gold)])
	unit.loot = {}
	unit.loot_gold = 0



## Hidden traps are found by any opposing unit that stands beside them.
func _spot_traps() -> void:
	for object in objects:
		if object.kind != "trap" or object.sprung or object.revealed:
			continue
		for unit in units:
			if unit.is_alive() and unit.team != object.team and Grid.distance(unit.cell, object.cell) <= 1:
				object.revealed = true
				if unit.team == Unit.Team.PLAYER:
					message.emit("%s spots a trap" % unit.name)
				break


## A unit of the other side that ends a move on a trap sets it off. The move
## cannot be taken back afterwards.
func _spring_trap(unit: Unit) -> void:
	var trap := object_at(unit.cell)
	if trap == null or trap.kind != "trap" or trap.sprung or trap.team == unit.team or unit.is_flying():
		return
	trap.sprung = true
	trap.revealed = true
	unit.move_origin = unit.cell
	var harm := object_rules.trap_damage if object_rules != null else 1
	_tally_harm(unit, harm)
	unit.take_damage(harm)
	unit_affected.emit(unit.cell, "damage", "-%d" % harm)
	message.emit("%s springs a trap" % unit.name)
	var status := object_rules.trap_status if object_rules != null else null
	if unit.is_alive() and status != null:
		unit.add_condition(status, status.duration, unit.team == active_team)
		unit_affected.emit(unit.cell, "status", status.name)
	if not unit.is_alive():
		message.emit("%s falls" % unit.name)
		_settle_falls()
	check_events()
