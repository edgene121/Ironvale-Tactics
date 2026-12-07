extends RefCounted
## What happened in one battle. The orders given are kept in order with the
## state the battle began in, so it can be replayed; everything said is kept
## turn by turn; and a tally per unit feeds the report afterwards.
##
## Units are known by their place in the battle's list, which never changes:
## summoned units and reinforcements are only ever added at the end.

## Weights of the tally behind the most valuable unit, in hit points.
const KILL_VALUE := 15
const STATUS_VALUE := 3
const FALL_PENALTY := 10


## One order: a move, a move taken back, an action, a wait, getting on or off
## a mount, or the end of a turn.
class Command:
	var kind: String
	## The unit's place in the battle, or -1 for the end of a turn.
	var unit := -1
	var cell := Vector2i.ZERO
	## "attack", or the id of a skill or of the consumable used.
	var action_id := ""

	func _init(what: String, who := -1, where := Vector2i.ZERO, action := "") -> void:
		kind = what
		unit = who
		cell = where
		action_id = action


## A line of the turn log.
class Line:
	var turn: int
	var team: int
	var text: String

	func _init(when: int, side: int, said: String) -> void:
		turn = when
		team = side
		text = said


## One unit's part in the battle.
class Tally:
	var name: String
	var team: int
	var damage_dealt := 0
	var damage_taken := 0
	var healing := 0
	var kills := 0
	var falls := 0
	var actions := 0
	## Cells walked, counted as the crow flies.
	var distance := 0
	## Ailments put on foes and blessings on friends.
	var statuses := 0

	func _init(who: String, side: int) -> void:
		name = who
		team = side

	func score() -> int:
		return damage_dealt + healing + kills * KILL_VALUE + statuses * STATUS_VALUE - falls * FALL_PENALTY


## The battle as it stood before the first order: a Battle, kept untyped since
## the battle script itself loads this one.
var start: RefCounted
var commands: Array[Command] = []
var lines: Array[Line] = []
## Unit place -> Tally.
var tallies := {}
## Damage dealt by the heroes (x) and the foes (y) so far, as each round
## ended.
var rounds: Array[Vector2i] = []


func add_command(command: Command) -> void:
	commands.append(command)


func add_line(turn: int, team: int, text: String) -> void:
	lines.append(Line.new(turn, team, text))


## The tally of the unit at `place`, made on first use.
func tally(place: int, unit_name: String, team: int) -> Tally:
	if not tallies.has(place):
		tallies[place] = Tally.new(unit_name, team)
	return tallies[place]


## Tallies of one side, best first. Ties keep the order units joined.
func standings(team: int) -> Array[Tally]:
	var result: Array[Tally] = []
	var places := tallies.keys()
	places.sort()
	for place: int in places:
		if tallies[place].team == team:
			result.append(tallies[place])
	result.sort_custom(func(a: Tally, b: Tally) -> bool: return a.score() > b.score())
	return result


## The side's most valuable unit, or null when none of it did anything.
func most_valuable(team: int) -> Tally:
	var ranked := standings(team)
	return ranked[0] if not ranked.is_empty() and ranked[0].score() > 0 else null


## Turns that saw anything said, in order.
func turns() -> Array[int]:
	var result: Array[int] = []
	for line in lines:
		if result.is_empty() or result[-1] != line.turn:
			result.append(line.turn)
	return result


## Damage dealt so far by the heroes (x) and by the foes (y).
func damage_totals() -> Vector2i:
	var totals := Vector2i.ZERO
	for tally: Tally in tallies.values():
		if tally.team == 0:
			totals.x += tally.damage_dealt
		else:
			totals.y += tally.damage_dealt
	return totals


## Called as a round ends, after both sides have had their turn.
func close_round() -> void:
	rounds.append(damage_totals())


## Damage dealt by each side round by round, the round under way last.
func flow() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var before := Vector2i.ZERO
	for total in rounds + [damage_totals()]:
		result.append(total - before)
		before = total
	return result
