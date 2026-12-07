extends "res://tests/case.gd"

const Battle := preload("res://scripts/battle.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY

var data: GameData = _data()


static func _data() -> GameData:
	var source := Fixtures.tables()
	var classes: Dictionary = source["classes"]
	classes["brawler"] = Fixtures.unit_class({"skills": {"strike": 1}})
	classes["healer"] = Fixtures.unit_class({"skills": {"mend": 1}})
	classes["leader"] = Fixtures.unit_class({"priority": 200})
	source["items"]["rifle"] = Fixtures.weapon([1, 3])
	classes["sniper"] = Fixtures.unit_class({"caution": 100}, "rifle")
	source["items"]["mortar"] = Fixtures.weapon([3, 3])
	classes["bomber"] = Fixtures.unit_class({"skills": {"storm": 1}}, "mortar")
	classes["warden"] = Fixtures.unit_class({"skills": {"brace": 1}})
	classes["plain"] = Fixtures.unit_class({})
	return Fixtures.data(source)


## Builds a battle and hands the turn to the enemy.
func enemy_turn(rows: PackedStringArray, units: Array) -> Battle:
	var battle := Fixtures.battle(rows, units, data)
	battle.end_turn()
	return battle


func test_closes_in() -> void:
	var battle := enemy_turn(["........"], [["plain", PLAYER, Vector2i.ZERO], ["plain", ENEMY, Vector2i(7, 0)]])
	EnemyAI.take_turn(battle)
	equal(battle.units[1].cell, Vector2i(4, 0), "enemy advances by its full movement")
	check(battle.units[1].has_acted, "and ends its turn")


func test_walks_around_walls() -> void:
	var battle := enemy_turn(
		["..#..", "..#..", "..#..", "....."],
		[["plain", PLAYER, Vector2i.ZERO], ["plain", ENEMY, Vector2i(4, 0)]]
	)
	EnemyAI.take_turn(battle)
	equal(battle.units[1].cell, Vector2i(4, 3), "heads for the gap, not into the wall")


func test_finishes_off_a_wounded_target() -> void:
	var battle := enemy_turn(
		["...", "...", "..."],
		[["plain", PLAYER, Vector2i(0, 1)], ["plain", PLAYER, Vector2i(2, 1)], ["plain", ENEMY, Vector2i(1, 1)]]
	)
	battle.units[1].hp = 3
	EnemyAI.take_turn(battle)
	check(not battle.units[1].is_alive(), "takes the kill")
	equal(battle.units[0].hp, 10, "leaves the healthy one")


func test_prefers_important_targets() -> void:
	var battle := enemy_turn(
		["..."], [["plain", PLAYER, Vector2i.ZERO], ["leader", PLAYER, Vector2i(2, 0)], ["plain", ENEMY, Vector2i(1, 0)]]
	)
	EnemyAI.take_turn(battle)
	check(battle.units[1].hp < 10, "strikes the leader")
	equal(battle.units[0].hp, 10, "not the rank and file")


func test_uses_a_stronger_skill() -> void:
	var battle := enemy_turn([".."], [["plain", PLAYER, Vector2i.ZERO], ["brawler", ENEMY, Vector2i(1, 0)]])
	EnemyAI.take_turn(battle)
	equal(battle.units[0].hp, 3, "strike deals seven where an attack deals four")


func test_heals_a_dying_ally() -> void:
	var battle := enemy_turn(
		["......"],
		[["plain", PLAYER, Vector2i.ZERO], ["healer", ENEMY, Vector2i(2, 0)], ["plain", ENEMY, Vector2i(4, 0)]]
	)
	battle.units[2].hp = 2
	var plan := EnemyAI.next_plan(battle)
	check(plan.action != null and plan.action.id == "mend", "chooses to mend")
	equal(plan.target, battle.units[2].cell, "the wounded ally")


func test_does_not_blast_its_own_side() -> void:
	var battle := enemy_turn(
		["......"],
		[["plain", PLAYER, Vector2i.ZERO], ["plain", ENEMY, Vector2i(1, 0)], ["bomber", ENEMY, Vector2i(3, 0)]]
	)
	battle.units[1].behavior = "hold"
	EnemyAI.take_turn(battle)
	equal(battle.units[1].hp, 10, "the ally is unharmed")
	check(battle.units[0].hp < 10, "the opponent is not")


func test_cautious_units_strike_from_out_of_reach() -> void:
	var battle := enemy_turn(["......."], [["plain", PLAYER, Vector2i.ZERO], ["sniper", ENEMY, Vector2i(6, 0)]])
	battle.units[0].character.class_def.base["movement"] = 1
	EnemyAI.take_turn(battle)
	equal(battle.units[1].cell, Vector2i(3, 0), "shoots from maximum range")
	check(battle.units[0].hp < 10, "and does shoot")
	data = _data()


func test_holding_units_never_move() -> void:
	var battle := enemy_turn(["......"], [["plain", PLAYER, Vector2i.ZERO], ["plain", ENEMY, Vector2i(5, 0)]])
	battle.units[1].behavior = "hold"
	EnemyAI.take_turn(battle)
	equal(battle.units[1].cell, Vector2i(5, 0), "stays put")


func test_guards_wake_when_approached_and_stay_awake() -> void:
	var battle := enemy_turn(["............"], [["plain", PLAYER, Vector2i.ZERO], ["plain", ENEMY, Vector2i(11, 0)]])
	var guard := battle.units[1]
	guard.behavior = "guard"
	EnemyAI.take_turn(battle)
	equal(guard.cell, Vector2i(11, 0), "sleeps while the enemy is far")
	battle.end_turn()
	battle.units[0].cell = Vector2i(6, 0)
	battle.end_turn()
	EnemyAI.take_turn(battle)
	check(guard.alerted and guard.cell.x < 11, "wakes and advances")
	battle.end_turn()
	battle.units[0].cell = Vector2i.ZERO
	battle.end_turn()
	var before := guard.cell
	EnemyAI.take_turn(battle)
	check(guard.cell.x < before.x, "keeps hunting")


func test_saves_buffs_for_when_they_matter() -> void:
	var battle := enemy_turn(["............"], [["plain", PLAYER, Vector2i.ZERO], ["warden", ENEMY, Vector2i(11, 0)]])
	EnemyAI.take_turn(battle)
	check(battle.units[1].conditions.is_empty(), "no bracing with nobody near")


func test_allies_combine_to_bring_one_target_down() -> void:
	var battle := enemy_turn(
		["...", "...", "..."],
		[
			["plain", PLAYER, Vector2i(1, 1)],
			["plain", PLAYER, Vector2i(2, 2)],
			["brawler", ENEMY, Vector2i(1, 0)],
			["brawler", ENEMY, Vector2i(0, 1)],
		]
	)
	EnemyAI.take_turn(battle)
	check(not battle.units[0].is_alive() or not battle.units[1].is_alive(), "focused fire fells one")


func test_stunned_and_rooted_units() -> void:
	var battle := Fixtures.battle(
		["......"], [["plain", PLAYER, Vector2i.ZERO], ["plain", ENEMY, Vector2i(5, 0)]], data
	)
	battle.units[1].add_condition(data.statuses["root"], 1, false)
	battle.end_turn()
	EnemyAI.take_turn(battle)
	equal(battle.units[1].cell, Vector2i(5, 0), "rooted units stay")
	battle.end_turn()
	battle.units[1].add_condition(data.statuses["stun"], 1, false)
	battle.end_turn()
	check(EnemyAI.next_plan(battle) == null, "a stunned side has nothing to plan")


func test_foresight_tells_the_enemy_turn_without_playing_it() -> void:
	var battle := Fixtures.battle(PackedStringArray(["........"]), [
		["plain", PLAYER, Vector2i.ZERO], ["plain", ENEMY, Vector2i(4, 0)], ["plain", ENEMY, Vector2i(7, 0)],
	], data)
	battle.units[2].behavior = "hold"
	var lines := EnemyAI.foresee(battle)
	equal(lines.size(), 2, "a line for each foe")
	check(lines[0].begins_with("Unit 1: moves to 1,0, hits Unit 0 for"), "the near one closes in and strikes (%s)" % lines[0])
	equal(lines[1], "Unit 2: holds its ground", "the far one holds")
	equal(battle.units[1].cell, Vector2i(4, 0), "nothing moved in the real battle")
	equal(battle.units[0].hp, battle.units[0].max_hp, "and nobody was hurt")
	equal(battle.active_team, PLAYER, "and it is still the heroes' turn")
	EnemyAI.take_turn(battle.snapshot())
	battle.end_turn()
	EnemyAI.take_turn(battle)
	equal(battle.units[1].cell, Vector2i(1, 0), "the real turn goes as foreseen")


func test_foresight_keeps_hidden_foes_hidden() -> void:
	var source := Fixtures.tables()
	source["weather"] = {"fog": {"name": "Fog", "description": "", "sight": 2}}
	var foggy := Fixtures.data(source)
	var battle := Fixtures.battle(PackedStringArray(["........"]), [
		["fighter", PLAYER, Vector2i.ZERO], ["fighter", ENEMY, Vector2i(7, 0)],
	], foggy)
	battle.field.weather = foggy.weather["fog"]
	equal(EnemyAI.foresee(battle), [] as Array[String], "a foe in the fog is not told")
