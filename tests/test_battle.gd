extends "res://tests/case.gd"

const Unit := preload("res://scripts/unit.gd")


func test_attack_and_defeat() -> void:
	var battle := Fixtures.duel([".."], Vector2i(1, 0))
	var hero := battle.units[0]
	var foe := battle.units[1]
	check(battle.attack(hero, foe), "adjacent attack succeeds")
	equal(foe.hp, 6, "damage is attack minus defense")
	check(not battle.attack(hero, foe), "a unit acts once per turn")
	foe.take_damage(100)
	equal(battle.winner(), Unit.Team.PLAYER, "player wins when enemies fall")


func test_turn_order() -> void:
	var battle := Fixtures.duel([".."], Vector2i(1, 0))
	check(not battle.attack(battle.units[1], battle.units[0]), "enemy waits for its turn")
	battle.end_turn()
	check(battle.attack(battle.units[1], battle.units[0]), "enemy attacks on its turn")
	battle.end_turn()
	equal(battle.turn, 2, "turn counter advances")


func test_minimum_range() -> void:
	var battle := Fixtures.battle(
		["....."], [["shooter", Unit.Team.PLAYER, Vector2i.ZERO], ["fighter", Unit.Team.ENEMY, Vector2i(1, 0)]]
	)
	check(not battle.can_attack(battle.units[0], battle.units[1]), "a bow cannot hit an adjacent foe")
	battle.units[1].cell = Vector2i(3, 0)
	check(battle.can_attack(battle.units[0], battle.units[1]), "it reaches three cells")


func test_allies_can_be_passed_but_not_stood_on() -> void:
	var battle := Fixtures.battle(
		["....."],
		[
			["fighter", Unit.Team.PLAYER, Vector2i.ZERO],
			["fighter", Unit.Team.PLAYER, Vector2i(1, 0)],
			["fighter", Unit.Team.ENEMY, Vector2i(4, 0)],
		]
	)
	var cells := battle.destinations(battle.units[0])
	check(cells.has(Vector2i(2, 0)), "moves past an ally")
	check(not cells.has(Vector2i(1, 0)), "cannot stop on an ally")
