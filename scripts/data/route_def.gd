extends RefCounted
## The road through the campaign: missions in order, some of them a choice
## between two or more, grouped into acts. Read from the "missions" and "acts"
## fields of data/campaign.json.
##
## A step is written as a mission id, as {"choice": prompt, "options": [..]}
## or as {"branch": [..]}. An option is a mission id or {"mission": id, "if":
## condition}: a choice offers the options whose conditions hold, and a branch
## takes the first of them without asking. Endings are listed under "endings",
## each reached when its condition holds, the first that does winning.

const BondRules := preload("res://scripts/data/bond_rules.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const Reader := preload("res://scripts/data/data_reader.gd")
const RouteCondition := preload("res://scripts/data/route_condition.gd")


class Step:
	## Missions to pick from; a single one means there is nothing to choose.
	var options: Array[MissionDef] = []
	## When each option is open, in the same order.
	var conditions: Array[RouteCondition] = []
	## The question put to the player at a choice.
	var prompt := ""
	## Set when the road so far picks the mission instead of the player.
	var branch := false

	func is_choice() -> bool:
		return options.size() > 1 and not branch

	## Options whose conditions hold for `campaign`, in order.
	func open_options(campaign: RefCounted) -> Array[MissionDef]:
		var result: Array[MissionDef] = []
		for i in options.size():
			if conditions[i].holds(campaign):
				result.append(options[i])
		return result

	func condition_of(mission_id: String) -> RouteCondition:
		for i in options.size():
			if options[i].id == mission_id:
				return conditions[i]
		return null

	func has(mission_id: String) -> bool:
		return options.any(func(mission: MissionDef) -> bool: return mission.id == mission_id)

	func option(mission_id: String) -> MissionDef:
		for mission in options:
			if mission.id == mission_id:
				return mission
		return null


class Act:
	var name: String
	## Shown when the company reaches the act's first step.
	var intro: String
	## Index of the act's first step.
	var start: int


## How the campaign closes.
class Ending:
	var id: String
	var name: String
	var text: String
	var condition: RouteCondition


var steps: Array[Step] = []
var acts: Array[Act] = []
## In order of preference; the last always holds.
var endings: Array[Ending] = []


## Mission ids named by a "missions" list, so their files can be loaded first.
static func mission_ids(source: Variant) -> Array[String]:
	var ids: Array[String] = []
	if not source is Array:
		return ids
	for entry: Variant in source:
		if entry is String:
			ids.append(entry)
		elif entry is Dictionary:
			var options: Variant = entry.get("options", entry.get("branch"))
			if not options is Array:
				continue
			for option: Variant in options:
				if option is Dictionary:
					ids.append(str(option.get("mission", "")))
				else:
					ids.append(str(option))
	return ids


func read(reader: Reader, missions: Dictionary, bond_rules: BondRules = null) -> void:
	var entries := reader.list("missions")
	for i in entries.size():
		var step := Step.new()
		if entries[i] is String:
			_add_option(reader, step, entries[i], missions, bond_rules)
		else:
			var entry := reader.nested(entries[i], "missions[%d]" % i) as Reader
			step.branch = entry.has("branch")
			var key := "branch" if step.branch else "options"
			if not step.branch:
				step.prompt = entry.text("choice")
			var values := entry.list(key)
			for j in values.size():
				var option: Reader = entry.nested(values[j], "%s[%d]" % [key, j]) if values[j] is Dictionary else entry
				_add_option(option, step, values[j], missions, bond_rules)
			if step.options.size() < 2:
				entry.error("a %s needs at least two missions" % ("branch" if step.branch else "choice"))
			elif step.conditions.all(func(condition: RouteCondition) -> bool: return not condition.is_empty()):
				entry.error("one mission must be open whatever happened before")
			elif step.branch and not step.conditions[-1].is_empty():
				entry.error("the last mission of a branch is taken when no other is, so it needs no condition")
			entry.finish()
		steps.append(step)
	for entry: Reader in reader.children("endings", []):
		var ending := Ending.new()
		ending.id = entry.text("id")
		ending.name = entry.text("name")
		ending.text = entry.text("text")
		ending.condition = RouteCondition.new(entry.child("if", {}) as Reader, bond_rules)
		entry.finish()
		if endings.any(func(other: Ending) -> bool: return other.id == ending.id):
			entry.error("two endings are called '%s'" % ending.id)
		endings.append(ending)
	if not endings.is_empty() and not endings[-1].condition.is_empty():
		reader.error("the last ending is reached when no other is, so it needs no condition")
	for entry: Reader in reader.children("acts", []):
		var act := Act.new()
		act.name = entry.text("name")
		act.intro = entry.text("intro", "")
		act.start = entry.integer("start")
		var after_last := acts.is_empty() or act.start > acts[-1].start
		if act.start < 0 or act.start >= maxi(steps.size(), 1) or not after_last:
			entry.error("acts must start at increasing steps of the campaign")
		entry.finish()
		acts.append(act)
	if not acts.is_empty() and acts[0].start != 0:
		reader.error("the first act must start at step 0")
	var seen := {}
	for step in steps:
		for mission in step.options:
			if seen.has(mission.id):
				reader.error("mission '%s' appears twice" % mission.id)
			seen[mission.id] = true
	_check_conditions(reader)


## Conditions may only name missions of earlier steps.
func _check_conditions(reader: Reader) -> void:
	var earlier := {}
	for step in steps:
		for condition in step.conditions:
			for id in condition.missions_named():
				if not earlier.has(id):
					reader.error("a condition names '%s', which is not a mission of an earlier step" % id)
		for mission in step.options:
			earlier[mission.id] = true
	for ending in endings:
		for id in ending.condition.missions_named():
			if not earlier.has(id):
				reader.error("ending '%s' names '%s', which is not a mission of the campaign" % [ending.id, id])


## The first ending whose condition holds for `campaign`, or null without endings.
func ending_for(campaign: RefCounted) -> Ending:
	for ending in endings:
		if ending.condition.holds(campaign):
			return ending
	return null


func ending(ending_id: String) -> Ending:
	for found in endings:
		if found.id == ending_id:
			return found
	return null


## The act a step belongs to, or null when the campaign has no acts.
func act_of(step_index: int) -> Act:
	var found: Act = null
	for act in acts:
		if act.start <= step_index:
			found = act
	return found


## Every mission on the road, in order, choices included.
func all_missions() -> Array[MissionDef]:
	var result: Array[MissionDef] = []
	for step in steps:
		result.append_array(step.options)
	return result


## `value` is a mission id or {"mission": id, "if": condition}; `reader` reads it.
func _add_option(reader: Reader, step: Step, value: Variant, missions: Dictionary, bond_rules: BondRules) -> void:
	var id := str(value)
	var condition := RouteCondition.new()
	if value is Dictionary:
		id = reader.text("mission")
		condition = RouteCondition.new(reader.child("if", {}) as Reader, bond_rules)
		reader.finish()
	if missions.has(id):
		step.options.append(missions[id])
		step.conditions.append(condition)
	else:
		reader.error("unknown mission '%s'" % id)
