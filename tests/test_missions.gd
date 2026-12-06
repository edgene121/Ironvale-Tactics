extends "res://tests/case.gd"

const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const Character := preload("res://scripts/character.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY


## Fixture data with a two-mission campaign.
static func campaign_data(first := {}) -> GameData:
	var source := Fixtures.tables()
	var mission := {
		"name": "One", "briefing": "", "map": ["....."],
		"deployment": [[0, 0], [1, 0]],
		"enemies": [{"class": "fighter", "at": [4, 0]}],
		"objective": {"type": "rout"},
		"reward": {"gold": 50, "recruits": [{"name": "Zed", "class": "caster"}]},
	}
	mission.merge(first, true)
	var second := mission.duplicate(true)
	second["reward"] = {}
	source["missions"] = {"one": mission, "two": second}
	source["campaign"] = {"party": [{"name": "Ann", "class": "fighter"}], "gold": 10, "missions": ["one", "two"]}
	return Fixtures.data(source)


func pass_turn(battle: Battle) -> void:
	battle.end_turn()
	battle.end_turn()


func test_survive_is_won_after_the_last_turn() -> void:
	var battle := Fixtures.duel([".........."], Vector2i(9, 0))
	battle.objective.kind = "survive"
	battle.objective.turns = 2
	pass_turn(battle)
	check(not battle.is_over(), "one turn to go")
	pass_turn(battle)
	equal(battle.winner(), PLAYER, "held out")


func test_turn_limit_loses_the_mission() -> void:
	var battle := Fixtures.duel([".........."], Vector2i(9, 0))
	battle.objective.turn_limit = 1
	pass_turn(battle)
	equal(battle.winner(), ENEMY, "out of time")


func test_reach_needs_a_finished_action_on_the_cell() -> void:
	var battle := Fixtures.duel([".........."], Vector2i(9, 0))
	battle.objective.kind = "reach"
	battle.objective.cell = Vector2i(2, 0)
	var hero := battle.units[0]
	battle.move(hero, Vector2i(2, 0))
	check(not battle.is_over(), "standing there is not yet enough")
	battle.wait(hero)
	equal(battle.winner(), PLAYER, "waiting there wins")


func test_ending_the_turn_on_the_goal_also_counts() -> void:
	var battle := Fixtures.duel([".........."], Vector2i(9, 0))
	battle.objective.kind = "reach"
	battle.objective.cell = Vector2i(2, 0)
	battle.move(battle.units[0], Vector2i(2, 0))
	battle.end_turn()
	equal(battle.winner(), PLAYER, "ending the turn is a wait")


func test_defeating_the_leader_is_enough() -> void:
	var battle := Fixtures.battle(
		["...."],
		[["fighter", PLAYER, Vector2i.ZERO], ["fighter", ENEMY, Vector2i(1, 0)], ["fighter", ENEMY, Vector2i(3, 0)]]
	)
	battle.objective.kind = "defeat_leader"
	battle.units[1].is_leader = true
	battle.units[1].hp = 1
	battle.attack(battle.units[0], battle.units[1])
	equal(battle.winner(), PLAYER, "the rest scatter")


func test_reinforcements_arrive_on_time_beside_occupied_cells() -> void:
	var data := campaign_data(
		{"reinforcements": [{"turn": 3, "enemies": [{"class": "fighter", "at": [0, 0]}]}]}
	)
	var battle := Campaign.new(data).create_battle()
	battle.units[1].take_damage(100)
	check(not battle.is_over(), "enemies are still on the way")
	pass_turn(battle)
	equal(battle.living(ENEMY).size(), 0, "not yet")
	pass_turn(battle)
	equal(battle.living(ENEMY).size(), 1, "arrived on turn three")
	equal(battle.living(ENEMY)[0].cell, Vector2i(1, 0), "next to the occupied entry point")


func test_victory_advances_the_campaign() -> void:
	var campaign := Campaign.new(campaign_data())
	var battle := campaign.create_battle()
	battle.units[1].take_damage(100)
	var report := campaign.finish(battle)
	check(report.victory, "won")
	equal(campaign.progress, 1, "next mission")
	equal(campaign.gold, 60, "gold paid")
	equal(campaign.roster.size(), 2, "recruit joined")
	equal(campaign.current_mission().id, "two", "second mission")


func test_defeat_changes_nothing() -> void:
	var campaign := Campaign.new(campaign_data())
	var battle := campaign.create_battle()
	battle.units[0].character.level = 5
	battle.units[0].take_damage(100)
	check(not campaign.finish(battle).victory, "lost")
	equal(campaign.progress, 0, "same mission")
	equal(campaign.roster[0].level, 1, "battle copies are discarded")


func test_mission_mistakes_are_reported() -> void:
	var source := Fixtures.tables()
	source["missions"] = {
		"bad": {
			"name": "Bad", "briefing": "", "map": ["..#"],
			"deployment": [[2, 0]], "enemies": [{"class": "fighter", "at": [7, 0]}],
			"objective": {"type": "defeat_leader"},
		}
	}
	var data := GameData.new()
	check(not data.load_tables(source), "rejected")
	var report := "\n".join(data.errors)
	check(report.contains("nobody can stand at (2, 0)"), "deployment in a wall")
	check(report.contains("(7, 0) is outside the map"), "enemy off the map")
	check(report.contains("needs an enemy marked as leader"), "leaderless")


func test_shipped_maps_are_connected() -> void:
	var data := GameData.new()
	check(data.load_directory(), "\n".join(data.errors))
	for id in data.mission_order:
		var mission: Variant = data.missions[id]
		var battle := Campaign.build_battle(data, mission, [] as Array[Character])
		# Gates and palisades can be broken, so the way through them counts.
		for y in battle.grid.height:
			for x in battle.grid.width:
				if battle.grid.is_structure(Vector2i(x, y)):
					battle.grid.set_terrain(Vector2i(x, y), battle.grid.terrain_at(Vector2i(x, y)).breaks_into)
		var found := battle.grid.search(mission.deployment[0], 999, "foot")
		var wanted: Array = mission.deployment.duplicate()
		for spawn: Variant in mission.all_spawns():
			wanted.append(spawn.cell)
		if mission.objective.kind == "reach":
			wanted.append(mission.objective.cell)
		var cut_off := wanted.filter(func(cell: Vector2i) -> bool: return not found.has(cell))
		check(cut_off.is_empty(), "%s: unreachable cells %s" % [id, cut_off])


## A rule that must hold after every action, or "" when all do.
func broken_invariant(battle: Battle) -> String:
	var taken := {}
	for unit in battle.units:
		if unit.hp < 0 or unit.hp > unit.max_hp or unit.sp < 0:
			return "%s has impossible health or SP" % unit.name
		if not unit.is_alive():
			continue
		if taken.has(unit.cell) or not battle.grid.is_passable(unit.cell, unit.move_type):
			return "%s stands where it cannot" % unit.name
		taken[unit.cell] = true
	return ""


## The computer plays both sides of each shipped mission, which exercises the AI,
## skills and statuses on the real maps.
func test_every_shipped_mission_plays_to_a_decision() -> void:
	var data := GameData.new()
	check(data.load_directory(), "
".join(data.errors))
	var campaign := Campaign.new(data)
	var path: Array[String] = []
	for i in data.route.steps.size():
		var step := data.route.steps[i]
		for mission in step.options:
			campaign.progress = i
			campaign.taken = path.duplicate()
			campaign.taken.append(mission.id)
			var battle := campaign.create_battle()
			var problem := ""
			var actions := 0
			while problem == "" and not battle.is_over() and battle.turn <= 40 and actions < 1500:
				if EnemyAI.step(battle) == null:
					battle.end_turn()
				actions += 1
				problem = broken_invariant(battle)
			equal(problem, "", "%s: rules hold" % mission.id)
			check(battle.is_over(), "%s: reaches a result" % mission.id)
		path.append(step.options[0].id)
		for member in campaign.roster:
			member.gain_experience(150)
		for recruit in step.options[0].recruits:
			campaign.roster.append(recruit.clone())
