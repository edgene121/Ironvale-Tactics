extends "res://tests/case.gd"
## Difficulty modes, permadeath and the temperaments of enemy commanders.

const ActionScorer := preload("res://scripts/ai/action_scorer.gd")
const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Session := preload("res://scripts/campaign/session.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY
const DIRECTORY := "user://test_modes_saves"


static func mode_tables() -> Dictionary:
	var source := Fixtures.tables()
	source["difficulty"] = {
		"easy": {"name": "Easy", "description": "", "enemy_level": -1, "gold": 150, "experience": 200},
		"normal": {"name": "Normal", "description": ""},
		"hard": {"name": "Hard", "description": "", "enemy_level": 2},
		"ironman": {"name": "Ironman", "description": "", "permadeath": true, "ironman": true},
	}
	source["commanders"] = {
		"defensive": {"name": "Defensive", "description": "", "holds": 3},
		"opportunist": {"name": "Opportunist", "description": "", "kills": 200, "retreat_below": 40},
	}
	source["missions"] = {
		"one": {
			"name": "One", "briefing": "", "map": ["......"], "deployment": [[0, 0], [1, 0]],
			"enemies": [{"class": "fighter", "level": 3, "at": [5, 0]}], "objective": {"type": "rout"},
			"reward": {"gold": 100}, "commander": "defensive",
		},
		"two": {
			"name": "Two", "briefing": "", "map": ["......"], "deployment": [[0, 0], [1, 0]],
			"enemies": [{"class": "fighter", "at": [5, 0]}], "objective": {"type": "rout"},
		},
	}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter"}, {"name": "Bo", "class": "caster"}], "missions": ["one", "two"],
	}
	return source


var data := Fixtures.data(mode_tables())


func clean_up() -> void:
	if DirAccess.dir_exists_absolute(DIRECTORY):
		for file in DirAccess.get_files_at(DIRECTORY):
			DirAccess.remove_absolute(DIRECTORY.path_join(file))
		DirAccess.remove_absolute(DIRECTORY)


func campaign(mode := "normal") -> Campaign:
	return Campaign.new(data, data.difficulties[mode])


## Ends `battle` with the foes beaten and the heroes named in `fallen` down.
func decide(battle: Battle, player_wins: bool, fallen: Array = []) -> void:
	for unit in battle.units:
		if unit.team == ENEMY and player_wins:
			unit.hp = 0
		if unit.team == PLAYER and (fallen.has(unit.name) or not player_wins):
			unit.hp = 0


func test_a_campaign_is_normal_unless_told_otherwise() -> void:
	equal(Campaign.new(data).mode.id, "normal", "the default")
	var bare := Campaign.new(Fixtures.data())
	check(bare.mode == null and not bare.is_permadeath(), "data without difficulties")


func test_difficulty_moves_enemy_levels() -> void:
	var foe_level := func(mode: String) -> int: return campaign(mode).create_battle().units[2].character.level
	equal(foe_level.call("normal"), 3, "as written")
	equal(foe_level.call("easy"), 2, "one lower")
	equal(foe_level.call("hard"), 5, "two higher")


func test_difficulty_scales_gold_and_experience() -> void:
	var easy := campaign("easy")
	var battle := easy.create_battle()
	decide(battle, true)
	var report := easy.finish(battle)
	equal(report.gold, 150, "half again the gold")
	equal(easy.roster[1].xp, Campaign.VICTORY_EXPERIENCE * 2 - 0, "twice the victory experience")


func test_heroes_come_back_without_permadeath() -> void:
	var normal := campaign()
	var battle := normal.create_battle()
	decide(battle, true, ["Bo"])
	var report := normal.finish(battle)
	equal(normal.roster.size(), 2, "Bo is carried home")
	check(report.fallen.is_empty(), "nobody is lost")


func test_permadeath_after_a_victory() -> void:
	var hard := campaign("ironman")
	hard.bonds.add("Ann", "Bo", 3)
	var battle := hard.create_battle()
	decide(battle, true, ["Bo"])
	var report := hard.finish(battle)
	equal(report.fallen, ["Bo"] as Array[String], "Bo is lost")
	equal(hard.roster.size(), 1, "only Ann is left")
	equal(hard.bonds.points("Ann", "Bo"), 0, "the bond is gone with him")
	equal(hard.inventory.count(data.items["blade"]), 1, "his blade is brought home")
	equal(hard.progress, 1, "the mission is still won")


func test_permadeath_after_a_defeat() -> void:
	var hard := campaign("ironman")
	var battle := hard.create_battle()
	battle.units[0].hp = 0
	battle.units[1].hp = 0
	var report := hard.finish(battle)
	check(not report.victory, "lost")
	equal(report.fallen.size(), 2, "both lost")
	check(hard.is_lost(), "the company is no more")
	equal(hard.progress, 0, "the campaign does not move on")


func test_an_undecided_battle_buries_nobody() -> void:
	var hard := campaign("ironman")
	var battle := hard.create_battle()
	battle.units[1].hp = 0
	hard.finish(battle)
	equal(hard.roster.size(), 2, "the battle never ended")


func test_a_lost_ironman_company_leaves_no_save() -> void:
	var session := Session.new(data, DIRECTORY)
	session.new_campaign("ironman")
	check(session.saves.exists(SaveGame.AUTOSAVE), "autosaved at the start")
	check(not session.allows_manual_saves(), "no saving by hand")
	var battle := session.campaign.create_battle()
	decide(battle, false)
	session.finish_mission(battle)
	check(not session.saves.exists(SaveGame.AUTOSAVE), "the autosave is gone")
	session.new_campaign()
	check(session.allows_manual_saves(), "a normal campaign may save")


func test_the_difficulty_is_saved() -> void:
	var hard := campaign("hard")
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(hard)))
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.campaign.mode.id, "hard", "kept")
	var battle := hard.create_battle()
	encoded = JSON.parse_string(JSON.stringify(SaveGame.encode(hard, battle)))
	equal(SaveGame.new(data).decode(encoded).errors.size(), 0, "a battle at that difficulty loads")
	encoded["campaign"]["mode"] = "nightmare"
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "unknown difficulty refused")
	encoded["campaign"].erase("mode")
	equal(SaveGame.new(data).decode(encoded).campaign.mode.id, "normal", "older saves are normal")


func test_bad_mode_data_is_reported() -> void:
	var broken := [
		func(source: Dictionary) -> void: source["difficulty"]["ironman"]["permadeath"] = false,
		func(source: Dictionary) -> void: source["difficulty"].erase("normal"),
		func(source: Dictionary) -> void: source["commanders"]["defensive"]["holds"] = -1,
		func(source: Dictionary) -> void: source["missions"]["one"]["commander"] = "nobody",
	]
	for i in broken.size():
		var source := mode_tables()
		broken[i].call(source)
		check(not GameData.new().load_tables(source), "case %d is refused" % i)


func test_a_mission_names_its_commander() -> void:
	var battle := campaign().create_battle()
	equal(battle.commander.id, "defensive", "from the mission")
	equal(battle.snapshot().commander, battle.commander, "kept by copies")


func test_a_defensive_commander_waits() -> void:
	var battle := Fixtures.battle(["........"], [["fighter", PLAYER, Vector2i(0, 0)], ["hound", ENEMY, Vector2i(7, 0)]], data)
	battle.commander = data.commanders["defensive"]
	battle.end_turn()
	EnemyAI.take_turn(battle)
	equal(battle.units[1].cell, Vector2i(7, 0), "holds while the hero is far")
	battle.end_turn()
	battle.units[0].cell = Vector2i(4, 0)
	battle.end_turn()
	EnemyAI.take_turn(battle)
	check(battle.units[0].hp < battle.units[0].max_hp, "strikes once the hero comes close")


func test_a_hurt_defender_does_not_wait() -> void:
	var battle := Fixtures.battle(["........"], [["fighter", PLAYER, Vector2i(0, 0)], ["hound", ENEMY, Vector2i(7, 0)]], data)
	battle.commander = data.commanders["defensive"]
	battle.units[1].hp -= 1
	battle.end_turn()
	EnemyAI.take_turn(battle)
	check(battle.units[1].cell != Vector2i(7, 0), "a wound stirs it")


func test_an_opportunist_pulls_the_badly_hurt_back() -> void:
	var battle := Fixtures.battle(["........"], [["fighter", PLAYER, Vector2i(3, 0)], ["hound", ENEMY, Vector2i(4, 0)]], data)
	battle.commander = data.commanders["opportunist"]
	var hound := battle.units[1]
	hound.hp = 3
	battle.end_turn()
	EnemyAI.take_turn(battle)
	equal(battle.units[0].hp, battle.units[0].max_hp, "no blow it cannot finish")
	check(hound.cell.x > 4, "backs away")
	battle.end_turn()
	battle.units[0].hp = 2
	battle.units[0].cell = hound.cell + Vector2i.LEFT
	battle.end_turn()
	EnemyAI.take_turn(battle)
	check(not battle.units[0].is_alive(), "but takes the kill when it can")


func test_heroes_under_the_computer_ignore_the_enemy_commander() -> void:
	var battle := Fixtures.battle(["...."], [["fighter", PLAYER, Vector2i(0, 0)], ["hound", ENEMY, Vector2i(3, 0)]], data)
	battle.commander = data.commanders["defensive"]
	check(ActionScorer.commander_of(battle, battle.units[0]) == null, "heroes have none")
	check(ActionScorer.commander_of(battle, battle.units[1]) == battle.commander, "the enemy has it")


func test_skirmishes_draw_a_commander_from_the_seed() -> void:
	var shipped := GameData.new()
	shipped.load_directory()
	var Skirmish: GDScript = load("res://scripts/skirmish/skirmish.gd")
	var seen := {}
	for i in 20:
		var plan: Variant = Skirmish.new(shipped, str(i), shipped.skirmish_rules.difficulty("normal"), Campaign.new(shipped))
		seen[plan.mission.commander.id] = true
		var again: Variant = Skirmish.new(shipped, str(i), shipped.skirmish_rules.difficulty("hard"), Campaign.new(shipped))
		equal(again.mission.commander, plan.mission.commander, "%d: the same commander" % i)
	equal(seen.size(), shipped.commanders.size(), "every temperament turns up")
	var hard := Campaign.new(shipped, shipped.difficulties["hard"])
	var plan: Variant = Skirmish.new(shipped, "7", shipped.skirmish_rules.difficulty("normal"), hard)
	var level: int = plan.mission.enemies[0].character.level
	equal(plan.create_battle().units[-1].character.level, plan.mission.enemies[-1].character.level, "skirmishes ignore the campaign difficulty")
	check(level > 0, "a real level")


func test_only_ironman_battles_are_kept_order_by_order() -> void:
	var session := Session.new(data, DIRECTORY)
	session.new_campaign("normal")
	var battle := session.campaign.create_battle()
	battle.units[1].hp = 0
	session.keep_battle(battle)
	check(session.saves.read(SaveGame.AUTOSAVE).battle == null, "a normal campaign keeps its turn-start save")
	session.new_campaign("ironman")
	battle = session.campaign.create_battle()
	battle.units[1].hp = 0
	battle.end_turn()
	session.keep_battle(battle)
	var kept := session.saves.read(SaveGame.AUTOSAVE)
	check(kept.battle != null and not kept.battle.units[1].is_alive(), "the fall is kept")
	equal(kept.battle.active_team, ENEMY, "even in the enemy's turn")
