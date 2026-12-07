extends RefCounted
## Plays a recorded battle again, order by order, on a copy of the state it
## began in. Battles have no dice, so the same orders lead to the same end;
## an order the copy refuses means the record does not match the rules.

const Battle := preload("res://scripts/battle.gd")
const BattleLog := preload("res://scripts/battle_log.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Unit := preload("res://scripts/unit.gd")

var record: BattleLog
## The battle being replayed, rebuilt by `restart`.
var battle: Battle
## Index of the next order.
var next := 0
## Set once an order was refused; nothing after it is played.
var broken := false


func _init(recorded: BattleLog) -> void:
	record = recorded
	restart()


## Whether there is anything to replay: a battle where no order was given has
## no starting state.
func is_empty() -> bool:
	return record.start == null


func restart() -> void:
	next = 0
	broken = false
	battle = record.start.snapshot() if record.start != null else null


func is_finished() -> bool:
	return battle == null or broken or next >= record.commands.size()


## Plays the next order. False when there is none or it was refused.
func step() -> bool:
	if is_finished():
		return false
	var command := record.commands[next]
	next += 1
	if not apply(battle, command):
		broken = true
		return false
	return true


## Plays orders until the side to move changes or the record ends, which shows
## a whole turn at once.
func step_turn() -> void:
	var turn := battle.turn if battle != null else 0
	var team := battle.active_team if battle != null else Unit.Team.PLAYER
	while not is_finished() and battle.turn == turn and battle.active_team == team:
		step()


## Carries out one recorded order on `target`.
static func apply(target: Battle, command: BattleLog.Command) -> bool:
	if command.kind == "withdraw":
		return target.withdraw()
	if command.kind == "end_turn":
		target.end_turn()
		return true
	if command.unit < 0 or command.unit >= target.units.size():
		return false
	var unit := target.units[command.unit]
	match command.kind:
		"move":
			return target.move(unit, command.cell)
		"undo":
			return target.undo_move(unit)
		"wait":
			var could := not unit.has_acted
			target.wait(unit)
			return could
		"mount":
			return target.switch_mount(unit)
		"work":
			var object := target.object_at(command.cell)
			return object != null and target.work(unit, object)
		"use":
			var action := action_for(target, unit, command.action_id)
			return action != null and target.use(unit, action, command.cell)
	return false


## The attack, skill, consumable or ballista shot called `id` that `unit` could use.
static func action_for(target: Battle, unit: Unit, id: String) -> Defs.ActionDef:
	if id == "attack":
		return unit.attack_action()
	for skill in unit.skills():
		if skill.id == id:
			return skill
	for item in target.inventory.items("consumable"):
		if item.use != null and item.use.id == id:
			return item.use
	for action in target.object_actions(unit, unit.cell):
		if action.id == id:
			return action
	return null


## The battle of `recorded` as it stood after its first `orders` orders, played
## again from the start, with a record of its own up to there; null when no
## order was given or the record does not play back.
static func rewind(recorded: BattleLog, orders: int) -> Battle:
	if recorded.start == null:
		return null
	var again: Battle = recorded.start.snapshot()
	for command in recorded.commands.slice(0, orders):
		if not apply(again, command):
			return null
	return again
