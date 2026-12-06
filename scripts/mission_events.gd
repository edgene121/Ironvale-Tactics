extends RefCounted
## The scripted events of one battle and which of them have happened. The
## battle asks for a check after every order and at the start of every turn;
## any event whose trigger holds then happens, once.

const EventDef := preload("res://scripts/data/event_def.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Unit := preload("res://scripts/unit.gd")

var definitions: Array[EventDef] = []
## Ids of the events that have happened, in the order they did.
var fired: Array[String] = []
## Flags set by events so far, as {flag: true}.
var flags := {}
## Event id -> units its "reinforce" effects bring, built with the battle so
## that they are made at the mission's level and difficulty.
var reserves := {}


func _init(events: Array[EventDef] = []) -> void:
	definitions = events


func has_fired(event_id: String) -> bool:
	return fired.has(event_id)


## Events whose trigger holds in `battle` and that have not happened yet, in
## the order the mission lists them.
func due(battle: RefCounted) -> Array[EventDef]:
	var result: Array[EventDef] = []
	for event in definitions:
		if not has_fired(event.id) and holds(event.trigger, battle):
			result.append(event)
	return result


## Marks `event` as having happened, and returns the units it brings.
func take(event: EventDef) -> Array[Unit]:
	fired.append(event.id)
	for effect in event.effects_of("set"):
		flags[effect.flag] = true
	var arriving: Array[Unit] = []
	arriving.assign(reserves.get(event.id, []))
	reserves.erase(event.id)
	return arriving


## The goal the battle has after the events so far, or null if none changed it.
func current_objective() -> RefCounted:
	var found: RefCounted = null
	for event_id in fired:
		for effect in definition(event_id).effects_of("objective"):
			found = effect.objective
	return found


func definition(event_id: String) -> EventDef:
	for event in definitions:
		if event.id == event_id:
			return event
	return null


func holds(trigger: EventDef.Trigger, battle: RefCounted) -> bool:
	match trigger.kind:
		"turn":
			return battle.turn > trigger.turn or (battle.turn == trigger.turn and battle.active_team == trigger.team)
		"enters":
			return battle.units.any(func(unit: Unit) -> bool: return _has_entered(unit, trigger, battle))
		"falls":
			var named: Array = battle.units.filter(func(unit: Unit) -> bool: return unit.name == trigger.unit_name)
			return not named.is_empty() and named.all(func(unit: Unit) -> bool: return not unit.is_alive())
		"fallen":
			var down: Array = battle.units.filter(func(unit: Unit) -> bool:
				return unit.team == trigger.team and not unit.is_alive()
			)
			return down.size() >= trigger.count
		"flag":
			return flags.has(trigger.flag)
	return false


## A unit counts once it has settled in the area: its action is spent, or its
## side's turn is over, so a move that is taken back sets nothing off.
func _has_entered(unit: Unit, trigger: EventDef.Trigger, battle: RefCounted) -> bool:
	if not unit.is_alive() or unit.team != trigger.team or not trigger.area.has_point(unit.cell):
		return false
	if trigger.unit_name != "" and unit.name != trigger.unit_name:
		return false
	return unit.has_acted or unit.team != battle.active_team


## An independent copy with copies of the units still held back.
func copy() -> RefCounted:
	var result: RefCounted = get_script().new(definitions)
	result.fired = fired.duplicate()
	result.flags = flags.duplicate()
	for event_id: String in reserves:
		var units: Array[Unit] = []
		for unit: Unit in reserves[event_id]:
			units.append(unit.copy())
		result.reserves[event_id] = units
	return result


## Restores what a save says has happened. Units that arrived are in the save
## already, so their reserves are dropped. Returns ids that are not events.
func restore(happened: Array[String]) -> Array[String]:
	var unknown: Array[String] = []
	for event_id in happened:
		var event := definition(event_id)
		if event == null or has_fired(event_id):
			unknown.append(event_id)
		else:
			take(event)
	return unknown
