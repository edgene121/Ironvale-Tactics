extends RefCounted
## One scripted moment of a mission: when something happens on the field, a
## list of consequences follows. Read from the "events" list of a mission file.
##
## {"id": "sally", "when": {"type": "turn", "turn": 3},
##  "then": [{"type": "say", "lines": [["Gorrak", "Now!"]]}, {"type": "orders", "behavior": "aggressive"}]}
##
## Every event happens at most once per battle.

const Objective := preload("res://scripts/objective.gd")
const Reader := preload("res://scripts/data/data_reader.gd")

const TRIGGERS: Array[String] = ["turn", "enters", "falls", "fallen", "flag"]
const EFFECTS: Array[String] = ["say", "reinforce", "objective", "terrain", "orders", "set"]
const TEAMS: Array[String] = ["player", "enemy"]
const BEHAVIORS: Array[String] = ["aggressive", "guard", "hold"]


## What sets an event off. Conditions are about how the battle stands, so the
## same moment is found again after a load or in a replay.
class Trigger:
	var kind: String
	## "turn": from the start of this turn of `team`'s.
	var turn := 0
	## "enters", "fallen" and "turn": the side concerned, 0 for the player's.
	var team := 0
	## "enters": the rectangle a unit must have finished an action in.
	var area := Rect2i()
	## "enters": only this unit counts, when not empty. "falls": the unit.
	var unit_name := ""
	## "fallen": how many of `team` must be down.
	var count := 0
	## "flag": set by an earlier event of the same battle.
	var flag := ""

	func _init(reader: Reader) -> void:
		kind = reader.choice("type", TRIGGERS)
		match kind:
			"turn":
				turn = reader.integer("turn")
				team = TEAMS.find(reader.choice("team", TEAMS, "player"))
				if turn < 1:
					reader.error("'turn' must be at least 1")
			"enters":
				var corners := reader.cells("area")
				if corners.size() == 2:
					area = Rect2i(corners[0], Vector2i.ZERO).expand(corners[1]).grow_individual(0, 0, 1, 1)
				else:
					reader.error("'area' is two opposite corners, [[x, y], [x, y]]")
				team = TEAMS.find(reader.choice("team", TEAMS, "player"))
				unit_name = reader.text("unit", "")
			"falls":
				unit_name = reader.text("unit")
			"fallen":
				count = reader.integer("count")
				team = TEAMS.find(reader.choice("team", TEAMS, "enemy"))
				if count < 1:
					reader.error("'count' must be at least 1")
			"flag":
				flag = reader.text("flag")
		reader.finish()


## A line of mid-battle talk.
class Line:
	var speaker: String
	var text: String

	func _init(who: String, said: String) -> void:
		speaker = who
		text = said


## One consequence.
class Effect:
	var kind: String
	## "say"
	var lines: Array[Line] = []
	## "reinforce": MissionDef.Spawn entries, read by the mission.
	var spawns: Array = []
	## "objective": the goal from now on.
	var objective: Objective
	## "terrain": cells that turn into `symbol`, as when a gate is opened.
	var cells: Array[Vector2i] = []
	var symbol := ""
	## "orders": the enemies named, or all when empty, take up `behavior`.
	var units: Array[String] = []
	var behavior := ""
	## "set": a flag later events can wait for.
	var flag := ""
	## Shown in the turn log for "terrain" and "objective".
	var announcement := ""

	func _init(reader: Reader, read_spawn: Callable) -> void:
		kind = reader.choice("type", EFFECTS)
		match kind:
			"say":
				for entry: Variant in reader.list("lines"):
					if entry is Array and entry.size() == 2 and entry[0] is String and entry[1] is String:
						lines.append(Line.new(entry[0], entry[1]))
					else:
						reader.error("each line is [speaker, text]")
				if lines.is_empty():
					reader.error("'say' needs at least one line")
			"reinforce":
				for entry: Reader in reader.children("enemies"):
					spawns.append(read_spawn.call(entry))
			"objective":
				objective = Objective.new()
				objective.read(reader.child("objective") as Reader)
				announcement = reader.text("announce", "")
			"terrain":
				cells = reader.cells("cells")
				symbol = reader.text("to")
				announcement = reader.text("announce", "")
			"orders":
				units = reader.strings("units", [])
				behavior = reader.choice("behavior", BEHAVIORS)
			"set":
				flag = reader.text("flag")
		reader.finish()


var id: String
var trigger: Trigger
var effects: Array[Effect] = []


## `read_spawn` turns a reader into a MissionDef.Spawn, so that reinforcements
## follow the same rules as the mission's other enemies.
func _init(reader: Reader, read_spawn: Callable) -> void:
	id = reader.text("id")
	trigger = Trigger.new(reader.child("when") as Reader)
	for entry: Reader in reader.children("then"):
		effects.append(Effect.new(entry, read_spawn))
	if effects.is_empty():
		reader.error("an event needs at least one consequence in 'then'")
	reader.finish()


## Every effect of `kind` in the event.
func effects_of(kind: String) -> Array[Effect]:
	var result: Array[Effect] = []
	for effect in effects:
		if effect.kind == kind:
			result.append(effect)
	return result
