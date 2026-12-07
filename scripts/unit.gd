extends RefCounted
## State of one combatant during a battle.

const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")

enum Team { PLAYER, ENEMY }


## A status currently affecting a unit.
class Condition:
	var status: Defs.StatusDef
	## Bearer turns left to live through.
	var turns: int
	## Set when applied during the bearer's own turn, whose end must not count.
	var fresh: bool

	func _init(definition: Defs.StatusDef, duration: int, applied_on_own_turn: bool) -> void:
		status = definition
		turns = duration
		fresh = applied_on_own_turn


## A later form a unit takes when it is struck down, as a boss does.
class Phase:
	var character: Character
	## Announced when the unit rises in this form.
	var announcement: String

	func _init(form: Character, words: String) -> void:
		character = form
		announcement = words


var character: Character
var team: Team
var cell: Vector2i
var hp: int
var sp: int
var conditions: Array[Condition] = []
var has_moved := false
## Where the unit stood before moving, so the move can be taken back.
var move_origin: Vector2i
var has_acted := false
## How the AI uses the unit: "aggressive", "guard" or "hold".
var behavior := "aggressive"
## Set once a guard has noticed the enemy.
var alerted := false
var is_leader := false
## Forms still to come, in order. The unit is only gone when none are left.
var phases: Array[Phase] = []
## The unit that called this one up, if it was summoned.
var summoner: RefCounted
## Riding the class's mount. Only a class with a mount can be mounted.
var mounted := false
## Item -> count carried off from a chest, dropped when the unit falls.
var loot := {}
var loot_gold := 0

var name: String:
	get:
		return character.name
var max_hp: int:
	get:
		return stat("hp")
var max_sp: int:
	get:
		return stat("sp")
var attack: int:
	get:
		return stat("attack")
var magic: int:
	get:
		return stat("magic")
var defense: int:
	get:
		return stat("defense")
var resistance: int:
	get:
		return stat("resistance")
var movement: int:
	get:
		return stat("movement")
var move_type: String:
	get:
		var ride := mount()
		return ride.move_type if ride != null else character.class_def.move_type
var min_range: int:
	get:
		return attack_action().min_range
var max_range: int:
	get:
		return attack_action().max_range


func _init(who: Character, unit_team: Team, start: Vector2i) -> void:
	character = who
	team = unit_team
	cell = start
	mounted = who.class_def.mount != null
	hp = max_hp
	sp = max_sp


## A stat after every active condition.
func stat(stat_name: String) -> int:
	var value := character.stat(stat_name)
	var ride := mount()
	if ride != null:
		value += ride.modifiers.get(stat_name, 0)
	for condition in conditions:
		value += condition.status.modifiers.get(stat_name, 0)
	return maxi(value, 0)



## The mount the unit is riding, or null when on foot.
func mount() -> Defs.MountDef:
	return character.class_def.mount if mounted else null


func can_ride() -> bool:
	return character.class_def.mount != null


func is_flying() -> bool:
	return move_type == Defs.FLYING


## An independent copy for a copied battle. The summoner is left for the
## battle to link, since it is another unit.
func copy() -> RefCounted:
	var result: RefCounted = get_script().new(character.clone(), team, cell)
	result.hp = hp
	result.sp = sp
	for condition in conditions:
		var again := Condition.new(condition.status, condition.turns, condition.fresh)
		result.conditions.append(again)
	result.has_moved = has_moved
	result.move_origin = move_origin
	result.has_acted = has_acted
	result.behavior = behavior
	result.alerted = alerted
	result.is_leader = is_leader
	result.mounted = mounted
	result.loot = loot.duplicate()
	result.loot_gold = loot_gold
	for phase in phases:
		result.phases.append(Phase.new(phase.character.clone(), phase.announcement))
	return result

func is_alive() -> bool:
	return hp > 0


## Takes on the next form: new stats and skills, full health, no conditions.
func become(form: Character) -> void:
	character = form
	conditions.clear()
	mounted = form.class_def.mount != null
	hp = max_hp
	sp = max_sp


func skills() -> Array[Defs.ActionDef]:
	return character.skills()


func attack_action() -> Defs.ActionDef:
	return character.weapon().attack


func take_damage(amount: int) -> void:
	hp = maxi(hp - amount, 0)


func heal(amount: int) -> void:
	hp = mini(hp + amount, max_hp)


func restore_sp(amount: int) -> void:
	sp = mini(sp + amount, max_sp)


## Grants experience. Levelling up mid-battle raises current HP and SP by as much
## as their maximums grew.
func gain_experience(amount: int) -> Character.Advance:
	var old_hp := max_hp
	var old_sp := max_sp
	var advance := character.gain_experience(amount)
	if advance != null and is_alive():
		hp += max_hp - old_hp
		sp += max_sp - old_sp
	return advance


func condition_of(status_id: String) -> Condition:
	for condition in conditions:
		if condition.status.id == status_id:
			return condition
	return null


## Statuses do not stack; applying one again only extends it.
func add_condition(status: Defs.StatusDef, turns: int, on_own_turn: bool) -> void:
	var existing := condition_of(status.id)
	if existing == null:
		conditions.append(Condition.new(status, turns, on_own_turn))
	elif turns >= existing.turns:
		existing.turns = turns
		existing.fresh = on_own_turn


func remove_condition(status_id: String) -> void:
	var existing := condition_of(status_id)
	if existing != null:
		conditions.erase(existing)


## Whether some condition forbids "move", "skill" or "act".
func is_prevented(activity: String) -> bool:
	for condition in conditions:
		var blocks := condition.status.blocks
		if blocks.has(activity) or blocks.has("act"):
			return true
	return false


func reset_turn() -> void:
	has_moved = false
	has_acted = false


## Called when this unit's team finishes a turn. Returns the statuses that wore off.
func expire_conditions() -> Array[Defs.StatusDef]:
	var expired: Array[Defs.StatusDef] = []
	for condition in conditions.duplicate():
		if condition.fresh:
			condition.fresh = false
			continue
		condition.turns -= 1
		if condition.turns <= 0:
			conditions.erase(condition)
			expired.append(condition.status)
	return expired
