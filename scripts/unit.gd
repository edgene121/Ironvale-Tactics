extends RefCounted
## State of one combatant.

enum Team { PLAYER, ENEMY }

var name: String
var team: Team
var cell: Vector2i
var max_hp: int
var hp: int
var attack: int
var defense: int
var movement: int
var attack_range: int
var has_moved := false
var has_acted := false


func _init(unit_name: String, unit_team: Team, start: Vector2i, stats: Dictionary) -> void:
	name = unit_name
	team = unit_team
	cell = start
	max_hp = stats["hp"]
	hp = max_hp
	attack = stats["attack"]
	defense = stats["defense"]
	movement = stats["movement"]
	attack_range = stats["range"]


func is_alive() -> bool:
	return hp > 0


func take_damage(amount: int) -> void:
	hp = maxi(hp - amount, 0)


func reset_turn() -> void:
	has_moved = false
	has_acted = false
