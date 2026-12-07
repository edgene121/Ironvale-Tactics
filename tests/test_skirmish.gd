extends "res://tests/case.gd"
## Skirmishes use the shipped data, so the generator is tested against the
## real terrain and enemy classes.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const MapGenerator := preload("res://scripts/skirmish/map_generator.gd")
const Skirmish := preload("res://scripts/skirmish/skirmish.gd")
const Unit := preload("res://scripts/unit.gd")

const Missions := preload("res://tests/test_missions.gd")

const SEEDS := 40

var data: GameData = _shipped()


static func _shipped() -> GameData:
	var result := GameData.new()
	result.load_directory()
	return result


func plan(seed_text: String, difficulty := "normal", company: Campaign = null) -> Skirmish:
	if company == null:
		company = Campaign.new(data)
	return Skirmish.new(data, seed_text, data.skirmish_rules.difficulty(difficulty), company)


func test_the_same_seed_gives_the_same_map() -> void:
	var generator := MapGenerator.new(data.skirmish_rules, data.terrain)
	equal(generator.generate(1234).rows, generator.generate(1234).rows, "identical rows")
	var first := plan("1234")
	var second := plan("1234")
	equal(first.layout.rows, second.layout.rows, "through the skirmish too")
	equal(first.mission.objective.kind, second.mission.objective.kind, "same objective")
	equal(_cells(first), _cells(second), "same foes in the same places")


func test_different_seeds_differ() -> void:
	var generator := MapGenerator.new(data.skirmish_rules, data.terrain)
	var seen := {}
	for i in 10:
		seen["\n".join(generator.generate(i).rows)] = true
	check(seen.size() >= 9, "ten seeds give (nearly) ten maps")


func test_words_make_seeds_too() -> void:
	equal(Skirmish.seed_from_text(" 42 "), 42, "numbers are taken as they are")
	equal(Skirmish.seed_from_text("ironvale"), "ironvale".hash(), "words are hashed")
	equal(plan("ironvale").layout.rows, plan("ironvale").layout.rows, "and repeat")


func test_maps_fit_and_use_varied_ground() -> void:
	var symbols := {}
	for i in SEEDS:
		var layout := plan(str(i)).layout
		check(layout.size.x >= MapGenerator.MIN_SIZE.x and layout.size.x <= 16, "width %d" % i)
		check(layout.size.y >= MapGenerator.MIN_SIZE.y and layout.size.y <= 12, "height %d" % i)
		for row in layout.rows:
			for symbol in row:
				symbols[symbol] = true
	for role: String in data.skirmish_rules.terrain:
		check(symbols.has(data.skirmish_rules.terrain[role]), "%s appears on some map" % role)


func test_generated_missions_are_valid_and_connected() -> void:
	for i in SEEDS:
		var skirmish := plan(str(i), "hard")
		equal(skirmish.errors, [] as Array[String], "seed %d reads cleanly" % i)
		var mission := skirmish.mission
		var battle := skirmish.create_battle()
		var found := battle.grid.search(mission.deployment[0], 1 << 20, "foot")
		var wanted: Array = mission.deployment.duplicate()
		for spawn in mission.all_spawns():
			wanted.append(spawn.cell)
		if mission.objective.kind == "reach":
			wanted.append(mission.objective.cell)
		var cut_off := wanted.filter(func(cell: Vector2i) -> bool: return not found.has(cell))
		check(cut_off.is_empty(), "seed %d: unreachable %s" % [i, cut_off])
		for cell in mission.deployment:
			check(cell.x < MapGenerator.ZONE_DEPTH, "seed %d: heroes start on their edge" % i)


func test_every_objective_turns_up() -> void:
	var kinds := {}
	for i in SEEDS:
		var mission := plan(str(i)).mission
		kinds[mission.objective.kind] = true
		match mission.objective.kind:
			"defeat_leader":
				check(mission.enemies.any(func(spawn: Variant) -> bool: return spawn.is_leader), "%d: a leader" % i)
			"survive":
				check(not mission.waves.is_empty(), "%d: reinforcements" % i)
			"reach":
				check(mission.objective.turn_limit > 0, "%d: a time limit" % i)
	equal(kinds.size(), 4, "all four kinds of objective")


func test_squads_grow_with_difficulty_and_level() -> void:
	var easy := 0
	var brutal := 0
	for i in 10:
		easy += plan(str(i), "easy").mission.enemies.size()
		brutal += plan(str(i), "brutal").mission.enemies.size()
	check(brutal > easy, "more foes on brutal (%d against %d)" % [brutal, easy])
	var veterans := Campaign.new(data)
	for member in veterans.roster:
		member.level = 8
	var green := plan("7", "normal")
	var seasoned := plan("7", "normal", veterans)
	equal(green.layout.rows, seasoned.layout.rows, "the ground does not depend on the company")
	equal(seasoned.mission.enemies[0].character.level, 7, "foes are made one below the company")
	check(green.mission.enemies[0].character.level < 7, "and lower for a green company")


func test_a_won_skirmish_rewards_the_company_but_not_the_campaign() -> void:
	var campaign := Campaign.new(data)
	var skirmish := plan("99", "normal", campaign)
	var battle := skirmish.create_battle()
	equal(battle.mission_id, "", "a skirmish battle belongs to no mission")
	for foe in battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	battle.waves.clear()
	var gold := campaign.gold
	var report := skirmish.finish(battle)
	check(report.victory and report.skirmish, "won")
	equal(campaign.gold, gold + skirmish.difficulty.gold, "paid")
	equal(campaign.progress, 0, "the campaign stays where it was")
	check(campaign.roster[0].xp > 0, "experience kept")


func test_a_mission_battle_cannot_settle_a_skirmish() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	for foe in battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	check(not campaign.finish_skirmish(battle, plan("1").mission).victory, "refused")


func test_skirmishes_play_to_a_decision() -> void:
	var tester: Variant = Missions.new()
	for seed_text in ["3", "11", "Gorrak"]:
		var battle := plan(seed_text, "hard").create_battle()
		var problem := ""
		var actions := 0
		while problem == "" and not battle.is_over() and battle.turn <= 40 and actions < 1500:
			if EnemyAI.step(battle) == null:
				battle.end_turn()
			actions += 1
			problem = tester.broken_invariant(battle)
		equal(problem, "", "%s: rules hold" % seed_text)
		check(battle.is_over(), "%s: reaches a result" % seed_text)


static func _cells(skirmish: Skirmish) -> Array:
	return skirmish.mission.enemies.map(func(spawn: Variant) -> Vector2i: return spawn.cell)


func test_weather_comes_with_the_seed() -> void:
	var skies := {}
	var grassy := 0
	for i in SEEDS:
		var mission := plan(str(i)).mission
		skies[mission.weather.id if mission.weather != null else "clear"] = true
		if "".join(mission.rows).contains(data.skirmish_rules.terrain["grass"]):
			grassy += 1
	equal(skies.size(), data.weather.size() + 1, "every weather, and clear skies")
	check(grassy > SEEDS / 3, "long grass is common")
	var first := plan("storm", "easy").mission.weather
	equal(plan("storm", "brutal").mission.weather, first, "the difficulty does not change the sky")


func test_objects_come_with_the_seed() -> void:
	var kinds := {}
	for i in SEEDS:
		var skirmish := plan(str(i))
		for placed in skirmish.mission.objects:
			kinds[placed.kind] = kinds.get(placed.kind, 0) + 1
			check(not skirmish.mission.deployment.has(placed.cell), "seed %d keeps objects off the start" % i)
			check(_cells(skirmish).all(func(cell: Vector2i) -> bool: return cell != placed.cell), "seed %d keeps them from under foes" % i)
	for kind: String in ["chest", "trap", "ballista", "ladder"]:
		check(kinds.get(kind, 0) > 0, "%ss turn up" % kind)
	var first := plan("vault", "easy").mission.objects.map(func(placed: Variant) -> Vector2i: return placed.cell)
	var again := plan("vault", "brutal").mission.objects.map(func(placed: Variant) -> Vector2i: return placed.cell)
	equal(again, first, "the difficulty does not move them")
	var battle := plan("vault").create_battle()
	equal(battle.objects.size(), first.size(), "the battle sets them out")


## Seed 39974 once sent a rider in through the marsh on the enemy's edge.
func test_reinforcements_only_arrive_where_they_can_stand() -> void:
	for difficulty: Variant in data.skirmish_rules.difficulties:
		var skirmish := plan("39974", difficulty.id)
		equal(skirmish.errors, [] as Array[String], "%s reads cleanly" % difficulty.id)
		var grid := skirmish.create_battle().grid
		for wave in skirmish.mission.waves:
			for spawn in wave.spawns:
				var move_type: String = spawn.character.class_def.starting_move_type()
				check(grid.terrain_at(spawn.cell).cost_for(move_type) > 0, "%s can stand at %s" % [spawn.character.class_def.id, spawn.cell])
