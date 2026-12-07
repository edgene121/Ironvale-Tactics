extends "res://tests/case.gd"
## Map objects: levers, chests, traps, ballistae and siege ladders, how the
## enemy uses them, and how they are saved, replayed and generated.

const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Replay := preload("res://scripts/replay.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY


## A wall with a gate down the third column. Ann and Bo start on the left; a
## lever beside the gate opens it, a ladder leans on the wall's top, a chest
## and a ballista wait beyond, and the enemy has laid a trap.
static func object_tables() -> Dictionary:
	var source := Fixtures.tables()
	source["terrain"]["g"] = {"name": "Gate", "color": "000000"}
	source["terrain"]["L"] = {"name": "Ladder", "color": "000000", "cost": {"foot": 2}, "height": 1}
	source["objects"] = {
		"ballista": {"shots": 2, "shot": {
			"name": "Bolt", "target": "enemy", "range": [2, 5], "effects": [Fixtures.damage(100)],
		}},
		"trap": {"damage": 3, "status": "root"},
		"ladder": "L",
	}
	source["missions"] = {
		"fort": {
			"name": "Fort", "briefing": "", "deployment": [[0, 0], [0, 1]],
			"map": [
				"..#.....",
				"..#.....",
				"..g.....",
				"..#.....",
			],
			"enemies": [{"name": "Grunt", "class": "fighter", "at": [7, 3], "behavior": "hold"}],
			"objective": {"type": "rout"},
			"objects": [
				{"type": "ladder", "at": [2, 0]},
				{"type": "lever", "at": [1, 3], "cells": [[2, 2]], "to": "."},
				{"type": "chest", "at": [4, 0], "items": {"bow": 1}, "gold": 50},
				{"type": "trap", "at": [3, 3]},
				{"type": "ballista", "at": [5, 1]},
			],
		},
	}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter"}, {"name": "Bo", "class": "caster"}], "missions": ["fort"],
	}
	return source


var data := Fixtures.data(object_tables())


func fresh() -> Battle:
	return Campaign.new(data).create_battle()


func ann(battle: Battle) -> Unit:
	return battle.units[0]


func grunt(battle: Battle) -> Unit:
	return battle.units[2]


## Hands the turn to the enemy, keeping everything else as it is.
func enemy_turn(battle: Battle) -> void:
	battle.end_turn()
	equal(battle.active_team, ENEMY, "the enemy's turn")


func test_objects_are_read_with_the_mission() -> void:
	var mission: Variant = data.missions["fort"]
	equal(mission.objects.size(), 5, "five objects")
	equal(mission.objects[1].cells, [Vector2i(2, 2)] as Array[Vector2i], "the lever's cells")
	equal(mission.objects[2].gold, 50, "the chest's gold")
	equal(mission.objects[3].team, 1, "traps are the enemy's unless said otherwise")
	equal(mission.objects[4].shots, 2, "a ballista holds the rules' shots")
	equal(mission.objects[0].team, 0, "ladders are the company's unless said otherwise")
	equal(data.object_rules.trap_status.id, "root", "the trap's status")


func test_a_ladder_makes_the_wall_climbable_until_pushed_down() -> void:
	var battle := fresh()
	equal(battle.grid.terrain_at(Vector2i(2, 0)).name, "Ladder", "the ladder stands against the wall")
	check(battle.destinations(ann(battle)).has(Vector2i(2, 0)), "Ann can climb it")
	var foe := grunt(battle)
	foe.cell = Vector2i(3, 0)
	var ladder := battle.object_at(Vector2i(2, 0))
	check(battle.workable(ann(battle), Vector2i(1, 0)).is_empty(), "the company does not push down its own ladder")
	enemy_turn(battle)
	check(battle.workable(foe, foe.cell).has(ladder), "a foe beside it can")
	ann(battle).cell = Vector2i(2, 0)
	check(not battle.can_work(foe, ladder), "but not while someone is on it")
	ann(battle).cell = Vector2i(0, 0)
	check(battle.work(foe, ladder), "pushed down")
	check(foe.has_acted, "it costs the action")
	equal(battle.grid.terrain_at(Vector2i(2, 0)).name, "Wall", "the wall is a wall again")
	check(not battle.workable(foe, foe.cell).has(ladder), "a fallen ladder cannot be worked")


func test_a_lever_opens_the_gate_and_closes_it_again() -> void:
	var battle := fresh()
	var lever := battle.object_at(Vector2i(1, 3))
	var hero := ann(battle)
	check(not battle.can_work(hero, lever), "too far away")
	battle.move(hero, Vector2i(1, 2))
	check(battle.can_work(hero, lever), "beside it")
	check(battle.work(hero, lever), "pulled")
	equal(battle.grid.terrain_at(Vector2i(2, 2)).name, "Plain", "the gate is open")
	equal(lever.verb_for(PLAYER), "Pull the lever back", "it can be pulled back")
	check(not battle.can_undo_move(hero), "the move is final once the hero has acted")
	battle.end_turn()
	battle.end_turn()
	battle.work(hero, lever)
	equal(battle.grid.terrain_at(Vector2i(2, 2)).name, "Gate", "shut again")


func test_a_lever_leaves_alone_ground_that_has_changed() -> void:
	var battle := fresh()
	var lever := battle.object_at(Vector2i(1, 3))
	battle.grid.set_terrain(Vector2i(2, 2), "f")
	ann(battle).cell = Vector2i(1, 2)
	battle.work(ann(battle), lever)
	equal(battle.grid.terrain_at(Vector2i(2, 2)).name, "Forest", "only a gate that is still a gate opens")


func test_a_hero_opens_a_chest_for_the_company() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	var hero := ann(battle)
	hero.cell = Vector2i(3, 0)
	var chest := battle.object_at(Vector2i(4, 0))
	check(battle.work(hero, chest), "opened")
	equal(battle.inventory.count(data.items["bow"]), 1, "the bow goes to the stores")
	equal(battle.found_gold, 50, "the gold is kept for the victory")
	check(chest.is_spent(), "empty now")
	check(not battle.workable(battle.units[1], Vector2i(4, 1)).has(chest), "it cannot be opened twice")
	grunt(battle).hp = 0
	var report := campaign.finish(battle)
	equal(report.gold, 50, "paid with the victory")
	equal(campaign.gold, 50, "into the company's purse")
	equal(campaign.inventory.count(data.items["bow"]), 1, "and the bow comes home")


func test_a_foe_carries_off_a_chest_and_drops_it_when_it_falls() -> void:
	var battle := fresh()
	var foe := grunt(battle)
	foe.cell = Vector2i(5, 0)
	enemy_turn(battle)
	check(battle.work(foe, battle.object_at(Vector2i(4, 0))), "plundered")
	equal(battle.found_gold, 0, "the company has nothing yet")
	equal(foe.loot_gold, 50, "the foe has the gold")
	battle.end_turn()
	var hero := ann(battle)
	hero.cell = Vector2i(4, 0)
	foe.hp = 1
	check(battle.attack(hero, foe), "struck down")
	equal(battle.found_gold, 50, "the gold is recovered")
	equal(battle.inventory.count(data.items["bow"]), 1, "and the bow")
	check(foe.loot.is_empty(), "nothing is dropped twice")


func test_a_hidden_trap_springs_on_the_company() -> void:
	var battle := fresh()
	var trap := battle.object_at(Vector2i(3, 3))
	check(not trap.is_seen_by(PLAYER), "the company does not know of it")
	check(trap.is_seen_by(ENEMY), "its makers do")
	var hero := ann(battle)
	hero.cell = Vector2i(3, 1)
	battle.move(hero, Vector2i(3, 3))
	equal(hero.hp, hero.max_hp - 3, "it bites")
	check(hero.is_prevented("move"), "and holds the hero fast")
	check(not battle.can_undo_move(hero), "the move cannot be taken back")
	check(trap.is_spent() and trap.is_seen_by(PLAYER), "sprung, and seen")
	equal(battle.unit_tally(hero).damage_taken, 3, "the harm is in the battle's tally")


func test_traps_spare_their_makers_and_flyers_and_are_spotted_from_beside() -> void:
	var battle := fresh()
	var trap := battle.object_at(Vector2i(3, 3))
	var foe := grunt(battle)
	enemy_turn(battle)
	foe.cell = Vector2i(4, 3)
	battle.move(foe, Vector2i(3, 3))
	equal(foe.hp, foe.max_hp, "the enemy walks over its own trap")
	check(not trap.sprung, "and it stays set")
	battle.end_turn()
	ann(battle).cell = Vector2i(3, 1)
	battle.move(ann(battle), Vector2i(3, 2))
	check(trap.revealed, "a hero beside it spots it")
	check(battle.known_trap(ann(battle), Vector2i(3, 3)), "and now knows to avoid it")


func test_a_ballista_shoots_from_its_cell_only() -> void:
	var battle := fresh()
	var hero := ann(battle)
	var shot := data.object_rules.ballista
	check(battle.object_actions(hero, hero.cell).is_empty(), "nothing to shoot from the start")
	equal(battle.why_unusable(hero, shot), "No loaded ballista here", "explained")
	hero.cell = Vector2i(5, 1)
	grunt(battle).cell = Vector2i(5, 3)
	equal(battle.object_actions(hero, hero.cell), [shot] as Array, "crewed")
	check(battle.use(hero, shot, Vector2i(5, 3)), "loosed")
	equal(battle.object_at(hero.cell).shots, 1, "one bolt left")
	equal(grunt(battle).hp, grunt(battle).max_hp - 4, "it hits like the crew's own blow")
	battle.end_turn()
	battle.end_turn()
	battle.use(hero, shot, Vector2i(5, 3))
	check(battle.object_at(hero.cell).is_spent(), "out of bolts")
	equal(battle.why_unusable(hero, shot), "No loaded ballista here", "and it cannot shoot again")


func test_the_enemy_plunders_a_chest_within_reach() -> void:
	var battle := fresh()
	var foe := grunt(battle)
	foe.behavior = "aggressive"
	foe.cell = Vector2i(6, 0)
	# Out of the way: a ladder within reach is worth more than the chest.
	battle.object_at(Vector2i(2, 0)).toppled = true
	enemy_turn(battle)
	var plan := EnemyAI.next_plan(battle)
	check(plan.work == battle.object_at(Vector2i(4, 0)), "it goes for the chest")
	EnemyAI.execute(battle, plan)
	equal(foe.loot_gold, 50, "and takes it")


func test_the_enemy_pushes_down_a_ladder() -> void:
	var battle := fresh()
	var foe := grunt(battle)
	foe.behavior = "aggressive"
	foe.cell = Vector2i(4, 1)
	battle.object_at(Vector2i(4, 0)).opened = true
	enemy_turn(battle)
	EnemyAI.take_turn(battle)
	check(battle.object_at(Vector2i(2, 0)).toppled, "the ladder is down")


func test_the_enemy_mans_a_ballista() -> void:
	var battle := fresh()
	var foe := grunt(battle)
	foe.behavior = "aggressive"
	foe.cell = Vector2i(6, 1)
	# Behind the wall, out of reach of a blade this turn but not of a bolt.
	ann(battle).cell = Vector2i(1, 1)
	battle.units[1].cell = Vector2i(0, 3)
	battle.object_at(Vector2i(4, 0)).opened = true
	enemy_turn(battle)
	var plan := EnemyAI.next_plan(battle)
	equal(plan.destination, Vector2i(5, 1), "it takes the ballista")
	check(plan.action == data.object_rules.ballista, "and shoots")


func test_the_enemy_shuns_a_trap_it_knows() -> void:
	var battle := fresh()
	var trap := battle.object_at(Vector2i(3, 3))
	trap.team = PLAYER
	var foe := grunt(battle)
	foe.cell = Vector2i(5, 3)
	enemy_turn(battle)
	var threat := EnemyAI.ThreatMap.new(battle, ENEMY)
	check(not battle.known_trap(foe, Vector2i(3, 3)), "it does not know of the company's trap")
	var unaware := EnemyAI._position_score(battle, foe, Vector2i(3, 3), threat)
	trap.revealed = true
	check(battle.known_trap(foe, Vector2i(3, 3)), "until it is found")
	var aware := EnemyAI._position_score(battle, foe, Vector2i(3, 3), threat)
	equal(unaware - aware, 3 * EnemyAI.TRAP_AVERSION, "then the cell is worth less by the harm it would do")


func test_a_walled_off_enemy_pulls_the_lever() -> void:
	var source := object_tables()
	var fort: Dictionary = source["missions"]["fort"]
	# No ladder, so the gate is the only way through.
	fort["objects"] = [{"type": "lever", "at": [3, 3], "cells": [[2, 2]], "to": "."}]
	fort["enemies"] = [{"name": "Grunt", "class": "fighter", "at": [6, 3], "behavior": "aggressive"}]
	var battle := Campaign.new(Fixtures.data(source)).create_battle()
	enemy_turn(battle)
	EnemyAI.take_turn(battle)
	equal(battle.grid.terrain_at(Vector2i(2, 2)).name, "Plain", "it opens the gate to get at the company")


func test_objects_survive_a_save() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	var foe := grunt(battle)
	foe.cell = Vector2i(5, 0)
	enemy_turn(battle)
	battle.work(foe, battle.object_at(Vector2i(4, 0)))
	battle.object_at(Vector2i(3, 3)).revealed = true
	battle.object_at(Vector2i(5, 1)).shots = 1
	battle.found_gold = 20
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign, battle)))
	equal(encoded["version"], float(SaveGame.VERSION), "saved at the current version")
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.errors, [] as Array[String], "loads")
	var again := loaded.battle
	check(again.object_at(Vector2i(4, 0)).opened, "the chest stays open")
	check(again.object_at(Vector2i(3, 3)).revealed, "the trap stays found")
	equal(again.object_at(Vector2i(5, 1)).shots, 1, "the bolts left")
	equal(again.found_gold, 20, "the gold found")
	equal(again.units[2].loot_gold, 50, "what the foe carries")
	equal(again.units[2].loot.get(data.items["bow"], 0), 1, "items included")
	equal(again.grid.terrain_at(Vector2i(2, 0)).name, "Ladder", "the ladder still stands")
	encoded["battle"]["objects"][4]["shots"] = 9
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "a ballista cannot gain bolts")
	encoded["battle"]["objects"].pop_back()
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "objects must match the mission")


func test_saves_from_before_objects_still_load() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign, battle)))
	encoded["version"] = 3
	encoded["battle"].erase("objects")
	encoded["battle"].erase("found_gold")
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.errors, [] as Array[String], "loads")
	equal(loaded.battle.objects.size(), 5, "with the mission's objects as they started")


func test_a_replay_repeats_work_and_bolts() -> void:
	var battle := fresh()
	var hero := ann(battle)
	var bo := battle.units[1]
	# Placed before the first order, which is where the record starts.
	bo.cell = Vector2i(5, 1)
	grunt(battle).cell = Vector2i(5, 3)
	battle.move(hero, Vector2i(1, 2))
	battle.work(hero, battle.object_at(Vector2i(1, 3)))
	battle.use(bo, data.object_rules.ballista, grunt(battle).cell)
	var replay := Replay.new(battle.record)
	while replay.step():
		pass
	check(not replay.broken, "every order is accepted")
	equal(replay.battle.grid.terrain_at(Vector2i(2, 2)).name, "Plain", "the gate opens again")
	equal(replay.battle.object_at(Vector2i(5, 1)).shots, 1, "and the bolt is loosed again")


func test_broken_objects_are_reported() -> void:
	var cases := {
		"must stand against a wall": {"type": "ladder", "at": [1, 0]},
		"must be on ground a hero can walk": {"type": "chest", "at": [2, 1], "gold": 5},
		"shares its cell": {"type": "trap", "at": [4, 0]},
		"a chest needs items or gold": {"type": "chest", "at": [6, 0]},
		"outside the map": {"type": "lever", "at": [1, 2], "cells": [[20, 0]], "to": "."},
		"under a hero's starting place": {"type": "trap", "at": [0, 1]},
		"'shots' must be at least 1": {"type": "ballista", "at": [6, 2], "shots": 0},
	}
	for expected: String in cases:
		var source := object_tables()
		source["missions"]["fort"]["objects"].append(cases[expected])
		var broken := GameData.new()
		check(not broken.load_tables(source), "refused: " + expected)
		check("\n".join(broken.errors).contains(expected), "explains: " + expected)
