extends RefCounted
## The road through the campaign: missions in order, some of them a choice
## between two or more, grouped into acts. Read from the "missions" and "acts"
## fields of data/campaign.json.
##
## A step is written as a mission id, or as {"choice": prompt, "options": [ids]}.

const MissionDef := preload("res://scripts/data/mission_def.gd")
const Reader := preload("res://scripts/data/data_reader.gd")


class Step:
	## Missions to pick from; a single one means there is nothing to choose.
	var options: Array[MissionDef] = []
	## The question put to the player at a choice.
	var prompt := ""

	func is_choice() -> bool:
		return options.size() > 1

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


var steps: Array[Step] = []
var acts: Array[Act] = []


## Mission ids named by a "missions" list, so their files can be loaded first.
static func mission_ids(source: Variant) -> Array[String]:
	var ids: Array[String] = []
	if not source is Array:
		return ids
	for entry: Variant in source:
		if entry is String:
			ids.append(entry)
		elif entry is Dictionary and entry.get("options") is Array:
			for option: Variant in entry["options"]:
				ids.append(str(option))
	return ids


func read(reader: Reader, missions: Dictionary) -> void:
	var entries := reader.list("missions")
	for i in entries.size():
		var step := Step.new()
		if entries[i] is String:
			_add_option(reader, step, entries[i], missions)
		else:
			var entry := reader.nested(entries[i], "missions[%d]" % i) as Reader
			step.prompt = entry.text("choice")
			for id in entry.strings("options"):
				_add_option(entry, step, id, missions)
			if step.options.size() < 2:
				entry.error("a choice needs at least two missions")
			entry.finish()
		steps.append(step)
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


func _add_option(reader: Reader, step: Step, id: String, missions: Dictionary) -> void:
	if missions.has(id):
		step.options.append(missions[id])
	else:
		reader.error("unknown mission '%s'" % id)
