extends "res://tests/case.gd"
## Scripted mission events: triggers, consequences, saving and replays.

const Battle := preload("res://scripts/battle.gd")
const BattleLog := preload("res://scripts/battle_log.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Replay := preload("res://scripts/replay.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY


## A walled courtyard: Ann and Bo on the left, a guard and a captain inside.
## The gate at (4, 1) opens when a hero reaches the yard before it, the
## captain's fall changes the goal, and turn 3 brings help for the enemy.
static func event_tables() -> Dictionary:
	var source := Fixtures.tables()
	source["terrain"]["g"] = {"name": "Gate", "color": "000000"}
	source["missions"] = {
		"yard": {
			"name": "Yard", "briefing": "", "deployment": [[0, 0], [0, 1]],
			"map": [
				"....#....",
				"....g....",
				"....#....",
			],
			"enemies": [
				{"class": "fighter", "at": [8, 0], "behavior": "hold"},
				{"name": "Captain", "class": "fighter", "at": [8, 2], "behavior": "hold"},
			],
			"objective": {"type": "rout"},
			"events": [
				{"id": "hello", "when": {"type": "turn", "turn": 1}, "then": [
					{"type": "say", "lines": [["Captain", "Who goes there?"]]},
				]},
				{"id": "gate", "when": {"type": "enters", "area": [[2, 0], [3, 2]]}, "then": [
					{"type": "terrain", "cells": [[4, 1]], "to": ".", "announce": "The gate swings open"},
					{"type": "orders", "units": ["Captain"], "behavior": "aggressive"},
					{"type": "set", "flag": "inside"},
				]},
				{"id": "alarm", "when": {"type": "flag", "flag": "inside"}, "then": [
					{"type": "say", "lines": [["Fighter", "To arms!"], ["Captain", "Hold them!"]]},
				]},
				{"id": "captain", "when": {"type": "falls", "unit": "Captain"}, "then": [
					{"type": "objective", "objective": {"type": "reach", "cell": [8, 1]}},
				]},
				{"id": "help", "when": {"type": "turn", "turn": 3}, "then": [
					{"type": "reinforce", "enemies": [{"name": "Sergeant", "class": "fighter", "level": 2, "at": [8, 0]}]},
				]},
			],
		},
	}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter"}, {"name": "Bo", "class": "caster"}], "missions": ["yard"],
	}
	return source


var data := Fixtures.data(event_tables())


func fresh() -> Battle:
	return Campaign.new(data).create_battle()


func by_name(battle: Battle, unit_name: String) -> Unit:
	for unit in battle.units:
		if unit.name == unit_name:
			return unit
	return null


func test_events_are_read_with_the_mission() -> void:
	var mission: Variant = data.missions["yard"]
	equal(mission.events.size(), 5, "five events")
	equal(mission.events[1].trigger.area, Rect2i(2, 0, 2, 3), "the area includes both corners")
	equal(mission.events[4].effects[0].spawns[0].character.name, "Sergeant", "reinforcements are read as spawns")


func test_the_opening_lines_are_spoken_at_the_start() -> void:
	var battle := fresh()
	var heard: Array = []
	battle.spoken.connect(func(lines: Array) -> void: heard.append_array(lines))
	battle.check_events()
	equal(heard.size(), 1, "one line")
	equal(heard[0].speaker, "Captain", "who speaks")
	check(battle.record.lines.any(func(line: BattleLog.Line) -> bool: return line.text == "Captain: Who goes there?"), "logged")
	battle.check_events()
	equal(heard.size(), 1, "an event happens only once")


func test_a_move_alone_does_not_set_off_an_area() -> void:
	var battle := fresh()
	var ann := battle.units[0]
	battle.move(ann, Vector2i(3, 0))
	battle.check_events()
	check(not battle.events.has_fired("gate"), "a move can still be taken back")
	battle.undo_move(ann)
	battle.move(ann, Vector2i(3, 0))
	battle.wait(ann)
	check(battle.events.has_fired("gate"), "the hero has settled in the area")
	equal(battle.grid.terrain_at(Vector2i(4, 1)).name, "Plain", "the gate is open")
	check(battle.events.has_fired("alarm"), "a flag set by one event sets off the next at once")
	equal(by_name(battle, "Captain").behavior, "aggressive", "the captain charges")
	# Unnamed foes take their class's name, which is "Test" in the fixtures.
	equal(by_name(battle, "Test").behavior, "hold", "the other keeps his post")


func test_a_fall_changes_the_objective() -> void:
	var battle := fresh()
	var captain := by_name(battle, "Captain")
	captain.hp = 1
	battle.move(battle.units[1], Vector2i(0, 2))
	captain.cell = Vector2i(1, 2)
	check(battle.use(battle.units[1], data.skills["bolt"], captain.cell), "struck")
	check(battle.events.has_fired("captain"), "the captain fell")
	equal(battle.objective.kind, "reach", "now the goal is the yard")
	check(not battle.is_over(), "the fighter still stands, but routing no longer matters")
	equal(data.missions["yard"].objective.kind, "rout", "the mission's own goal is untouched")


func test_reinforcements_arrive_on_their_turn() -> void:
	var battle := fresh()
	var held: Array = battle.events.reserves.get("help", [])
	equal(held.size(), 1, "made with the battle")
	for turn in 2:
		battle.end_turn()
		battle.end_turn()
	check(battle.events.has_fired("help"), "turn 3 has come")
	var sergeant := by_name(battle, "Sergeant")
	check(sergeant != null and sergeant.is_alive(), "on the field")
	check(sergeant.cell != Vector2i(8, 0), "found room beside the occupied cell")
	check(sergeant.has_acted == false, "arrived at the player's turn, so it acts with its side")


func test_newcomers_in_their_own_turn_wait_for_the_next() -> void:
	var source := event_tables()
	source["missions"]["yard"]["events"][4]["when"] = {"type": "turn", "turn": 1, "team": "enemy"}
	var battle := Campaign.new(Fixtures.data(source)).create_battle()
	battle.end_turn()
	var sergeant := by_name(battle, "Sergeant")
	check(sergeant != null and sergeant.has_acted, "too late to act this turn")


func test_fallen_counts_a_side() -> void:
	var source := event_tables()
	source["missions"]["yard"]["events"].append(
		{"id": "rout", "when": {"type": "fallen", "count": 2}, "then": [{"type": "set", "flag": "beaten"}]}
	)
	var battle := Campaign.new(Fixtures.data(source)).create_battle()
	battle.units[2].hp = 0
	battle.check_events()
	check(not battle.events.flags.has("beaten"), "one down")
	battle.units[3].hp = 0
	# The battle is won, so nothing more is set off.
	battle.check_events()
	check(not battle.events.flags.has("beaten"), "events stop once the battle is decided")


func test_terrain_never_changes_under_a_unit_that_could_not_stand_there() -> void:
	var battle := fresh()
	var event: Variant = battle.events.definition("gate")
	var ann := battle.units[0]
	ann.cell = Vector2i(4, 1)
	battle.grid.set_terrain(Vector2i(4, 1), ".")
	event.effects[0].symbol = "#"
	battle._reshape(event.effects[0].cells, "#")
	equal(battle.grid.terrain_at(Vector2i(4, 1)).name, "Plain", "Ann is not walled in")
	event.effects[0].symbol = "."


func test_events_survive_a_save() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	battle.check_events()
	by_name(battle, "Captain").hp = 0
	battle.check_events()
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign, battle)))
	equal(encoded["battle"]["events"], ["hello", "captain"], "saved in order")
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.errors, [] as Array[String], "loads")
	check(loaded.battle.events.has_fired("captain"), "remembered")
	equal(loaded.battle.objective.kind, "reach", "the changed goal is restored")
	check(loaded.battle.events.reserves.has("help"), "help not yet come is still held back")
	encoded["battle"]["events"] = ["hello", "nonsense"]
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "unknown events are refused")


func test_a_save_after_reinforcements_does_not_bring_them_twice() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	for turn in 2:
		battle.end_turn()
		battle.end_turn()
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign, battle)))
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.battle.units.size(), battle.units.size(), "the same units")
	check(not loaded.battle.events.reserves.has("help"), "nothing left to bring")


func test_a_replay_sees_the_same_events() -> void:
	var battle := fresh()
	battle.check_events()
	var ann := battle.units[0]
	battle.move(ann, Vector2i(3, 0))
	battle.wait(ann)
	var replay := Replay.new(battle.record)
	check(not replay.battle.events.has_fired("gate"), "the replay starts before the gate opened")
	while replay.step():
		pass
	check(replay.battle.events.has_fired("gate"), "and opens it again")
	equal(replay.battle.grid.terrain_at(Vector2i(4, 1)).name, "Plain", "the same way")


func test_broken_events_are_reported() -> void:
	var cases := {
		"no enemy is called 'Nobody'": {"id": "x", "when": {"type": "falls", "unit": "Nobody"}, "then": [{"type": "set", "flag": "f"}]},
		"no event sets the flag 'never'": {"id": "x", "when": {"type": "flag", "flag": "never"}, "then": [{"type": "set", "flag": "f"}]},
		"the area goes off the map": {"id": "x", "when": {"type": "enters", "area": [[0, 0], [20, 1]]}, "then": [{"type": "set", "flag": "f"}]},
		"unknown terrain 'Q'": {"id": "x", "when": {"type": "turn", "turn": 2}, "then": [{"type": "terrain", "cells": [[0, 0]], "to": "Q"}]},
		"two events are called 'hello'": {"id": "hello", "when": {"type": "turn", "turn": 2}, "then": [{"type": "set", "flag": "f"}]},
		"needs at least one consequence": {"id": "x", "when": {"type": "turn", "turn": 2}, "then": []},
		"each line is [speaker, text]": {"id": "x", "when": {"type": "turn", "turn": 2}, "then": [{"type": "say", "lines": ["oops"]}]},
		"nobody can stand at": {"id": "x", "when": {"type": "turn", "turn": 2}, "then": [{"type": "reinforce", "enemies": [{"class": "fighter", "at": [4, 0]}]}]},
	}
	for expected: String in cases:
		var source := event_tables()
		source["missions"]["yard"]["events"].append(cases[expected])
		var broken := GameData.new()
		check(not broken.load_tables(source), "refused: " + expected)
		check("\n".join(broken.errors).contains(expected), "explains: " + expected)
