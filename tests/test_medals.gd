extends "res://tests/case.gd"
## Medals for mission victories: the par of a mission, judging a battle, and
## keeping the best medal through saves and fights from the war table.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const HallTests := preload("res://tests/test_hall.gd")
const Medals := preload("res://scripts/campaign/medals.gd")
const Rehearsal := preload("res://scripts/campaign/rehearsal.gd")
const RouteTests := preload("res://tests/test_route.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")

var data := Fixtures.data(HallTests.hall_tables())


## A won battle on `turn` with `falls` heroes fallen.
func _won(turn: int, falls: int) -> Variant:
	var battle: Variant = Campaign.new(data).create_battle()
	for foe: Unit in battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	battle.turn = turn
	for i in falls:
		battle.unit_tally(battle.units[i]).falls = 1
	return battle


func test_a_victory_is_judged_against_par() -> void:
	equal(Medals.rank(_won(3, 0), 4), Medals.GOLD, "within par, nobody fallen")
	equal(Medals.rank(_won(5, 0), 4), Medals.SILVER, "a little slow")
	equal(Medals.rank(_won(4, 1), 4), Medals.SILVER, "one fallen")
	equal(Medals.rank(_won(7, 0), 4), Medals.BRONZE, "slow")
	equal(Medals.rank(_won(3, 2), 4), Medals.BRONZE, "two fallen")
	var lost: Variant = Campaign.new(data).create_battle()
	for hero: Unit in lost.living(Unit.Team.PLAYER):
		hero.hp = 0
	equal(Medals.rank(lost, 4), Medals.NONE, "nothing for a defeat")
	equal(Medals.count({"a": 3, "b": 2, "c": 3}), 2, "gold medals counted")
	equal(Medals.count({"a": 3, "b": 2, "c": 1}, Medals.SILVER), 2, "silver or better")


func test_par_comes_from_the_mission_or_its_map() -> void:
	equal(data.missions["field"].par, 5, "eight columns: three turns and two more")
	var source := HallTests.hall_tables()
	source["missions"]["field"]["par"] = 2
	source["missions"]["field2"]["objective"] = {"type": "survive", "turns": 6}
	var definitions := Fixtures.data(source)
	equal(definitions.missions["field"].par, 2, "given")
	equal(definitions.missions["field2"].par, 6, "a survival lasts its turns")
	source["missions"]["field"]["par"] = 0
	var broken := GameData.new()
	check(not broken.load_tables(source), "refused")
	check("\n".join(broken.errors).contains("'par' must be at least 1"), "a par of nothing")


func test_the_campaign_keeps_the_best_medal() -> void:
	var campaign := Campaign.new(data)
	var battle: Variant = HallTests.new().ann_wins(campaign)
	var report := campaign.finish(battle)
	equal(report.medal, Medals.GOLD, "won on turn 2 against a par of 5")
	check(report.better_medal and report.medal_note.begins_with("Gold medal"), "new, and told")
	equal(campaign.medals, {"field": Medals.GOLD}, "kept")
	var plan := Rehearsal.new(data.missions["field"], campaign)
	var again := plan.create_battle()
	for foe: Unit in again.living(Unit.Team.ENEMY):
		foe.hp = 0
	again.turn = 9
	var second := plan.finish(again)
	equal(second.medal, Medals.BRONZE, "a slow rehearsal")
	check(not second.better_medal, "is no better")
	equal(campaign.medals["field"], Medals.GOLD, "and the gold is kept")


func test_medals_survive_a_save() -> void:
	var campaign := Campaign.new(data)
	campaign.finish(HallTests.new().ann_wins(campaign))
	var store := SaveGame.new(data, "user://unused")
	var encoded := SaveGame.encode(campaign)
	var loaded := store.decode(JSON.parse_string(JSON.stringify(encoded)))
	equal(loaded.errors, [] as Array[String], "reads back")
	equal(loaded.campaign.medals, {"field": Medals.GOLD}, "the medal")
	encoded["campaign"]["medals"] = {"field2": 3}
	check(not store.decode(JSON.parse_string(JSON.stringify(encoded))).errors.is_empty(), "a medal for a mission not won")
	encoded["campaign"]["medals"] = {"field": 7}
	check(not store.decode(JSON.parse_string(JSON.stringify(encoded))).errors.is_empty(), "a medal that does not exist")
	encoded["campaign"].erase("medals")
	check(store.decode(JSON.parse_string(JSON.stringify(encoded))).campaign.medals.is_empty(), "an older save has none")
