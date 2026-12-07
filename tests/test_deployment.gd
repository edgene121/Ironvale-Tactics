extends "res://tests/case.gd"
## Arranging the company on its starting cells before the first order.

const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const FieldTests := preload("res://tests/test_field.gd")
const Unit := preload("res://scripts/unit.gd")

var data := Fixtures.data(FieldTests.field_tables())


## Two heroes on three starting cells, one of them marsh-free forest.
func _battle() -> Battle:
	var battle := Fixtures.battle(PackedStringArray(["..f....", "......."]), [
		["fighter", Unit.Team.PLAYER, Vector2i(0, 0)], ["caster", Unit.Team.PLAYER, Vector2i(1, 0)],
		["fighter", Unit.Team.ENEMY, Vector2i(6, 1)],
	], data)
	battle.deployment.assign([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)])
	return battle


func test_heroes_swap_and_take_free_starting_cells() -> void:
	var battle := _battle()
	var first := battle.units[0]
	var second := battle.units[1]
	check(battle.can_rearrange(), "before the first order")
	check(battle.rearrange(first, Vector2i(1, 0)), "onto a friend")
	equal(first.cell, Vector2i(1, 0), "the first moved")
	equal(second.cell, Vector2i(0, 0), "and they swapped")
	check(battle.rearrange(second, Vector2i(2, 0)), "onto a free starting cell")
	equal(second.cell, Vector2i(2, 0), "taken")
	check(not battle.rearrange(second, Vector2i(3, 0)), "not off the starting cells")
	check(not battle.rearrange(battle.units[2], Vector2i(0, 0)), "foes are not arranged")
	check(not first.has_moved and not first.has_acted, "arranging is not a move")
	check(battle.record.commands.is_empty(), "nor an order")


func test_arranging_ends_with_the_first_order() -> void:
	var battle := _battle()
	battle.move(battle.units[0], Vector2i(0, 1))
	check(not battle.can_rearrange(), "an order was given")
	check(not battle.rearrange(battle.units[1], Vector2i(2, 0)), "refused")
	var later := _battle()
	later.end_turn()
	later.end_turn()
	check(not later.can_rearrange(), "nor on a later turn")
	var lone := Fixtures.battle(PackedStringArray(["...."]), [["fighter", Unit.Team.PLAYER, Vector2i.ZERO]], data)
	check(not lone.can_rearrange(), "a battle without starting cells")


func test_a_replay_starts_from_the_arranged_company() -> void:
	var battle := _battle()
	battle.rearrange(battle.units[0], Vector2i(2, 0))
	battle.wait(battle.units[0])
	equal(battle.record.start.units[0].cell, Vector2i(2, 0), "the record begins where they were put")


func test_mission_battles_know_their_starting_cells() -> void:
	var Hall := preload("res://tests/test_hall.gd")
	var definitions := Fixtures.data(Hall.hall_tables())
	var battle := Campaign.new(definitions).create_battle()
	equal(battle.deployment, definitions.missions["field"].deployment, "from the mission")
	check(battle.can_rearrange(), "so the company can be arranged")
