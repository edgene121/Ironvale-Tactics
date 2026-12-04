extends SceneTree
## Run with: godot --headless --path . --script tests/run_tests.gd

const Battle := preload("res://scripts/battle.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Unit := preload("res://scripts/unit.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")

const STATS := {"hp": 10, "attack": 6, "defense": 2, "movement": 3, "range": 1}

var failures := 0


func _init() -> void:
	test_walls_block_movement()
	test_forest_costs_more()
	test_attack_and_defeat()
	test_turn_order()
	test_ai_closes_in()
	print("All tests passed" if failures == 0 else "%d check(s) failed" % failures)
	quit(1 if failures > 0 else 0)


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func duel(rows: PackedStringArray, enemy_cell: Vector2i) -> Battle:
	var battle := Battle.new(Grid.new(rows))
	battle.add_unit(Unit.new("Hero", Unit.Team.PLAYER, Vector2i.ZERO, STATS))
	battle.add_unit(Unit.new("Foe", Unit.Team.ENEMY, enemy_cell, STATS))
	return battle


func test_walls_block_movement() -> void:
	var grid := Grid.new(PackedStringArray([".#."]))
	check(not grid.search(Vector2i.ZERO, 10).has(Vector2i(2, 0)), "wall blocks the route")


func test_forest_costs_more() -> void:
	var grid := Grid.new(PackedStringArray([".f."]))
	check(not grid.search(Vector2i.ZERO, 2).has(Vector2i(2, 0)), "budget 2 stops in forest")
	var found := grid.search(Vector2i.ZERO, 3)
	check(grid.path_to(found, Vector2i(2, 0)).size() == 3, "path includes both ends")


func test_attack_and_defeat() -> void:
	var battle := duel(PackedStringArray([".."]), Vector2i(1, 0))
	var hero := battle.units[0]
	var foe := battle.units[1]
	check(battle.attack(hero, foe), "adjacent attack succeeds")
	check(foe.hp == 6, "damage is attack minus defense")
	check(not battle.attack(hero, foe), "a unit acts once per turn")
	foe.take_damage(100)
	check(battle.winner() == Unit.Team.PLAYER, "player wins when enemies fall")


func test_turn_order() -> void:
	var battle := duel(PackedStringArray([".."]), Vector2i(1, 0))
	check(not battle.attack(battle.units[1], battle.units[0]), "enemy waits for its turn")
	battle.end_turn()
	check(battle.attack(battle.units[1], battle.units[0]), "enemy attacks on its turn")
	battle.end_turn()
	check(battle.turn == 2, "turn counter advances")


func test_ai_closes_in() -> void:
	var battle := duel(PackedStringArray(["........"]), Vector2i(7, 0))
	battle.end_turn()
	EnemyAI.take_turn(battle)
	check(battle.units[1].cell == Vector2i(4, 0), "enemy advances by its full movement")
