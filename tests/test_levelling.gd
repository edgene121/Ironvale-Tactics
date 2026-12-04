extends "res://tests/case.gd"

const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const Character := preload("res://scripts/character.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Unit := preload("res://scripts/unit.gd")

const Missions := preload("res://tests/test_missions.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY


static func growing_data() -> GameData:
	var source := Fixtures.tables()
	source["classes"]["fighter"]["growth"] = {"hp": 300, "sp": 100, "attack": 100}
	return Fixtures.data(source)


func battle_of(units: Array) -> Battle:
	return Fixtures.battle(["....."], units, growing_data())


func test_experience_carries_over_levels() -> void:
	var hero := battle_of([["fighter", PLAYER, Vector2i.ZERO]]).units[0].character
	check(hero.gain_experience(99) == null, "not yet")
	var advance := hero.gain_experience(151)
	equal(hero.level, 3, "two levels")
	equal(hero.xp, 50, "remainder kept")
	equal([advance.from_level, advance.to_level], [1, 3], "reported")
	equal(advance.learned.size(), 1, "the level three skill")
	equal(hero.stat("hp"), 16, "growth applied")


func test_level_cap() -> void:
	var hero := battle_of([["fighter", PLAYER, Vector2i.ZERO]]).units[0].character
	hero.gain_experience(100000)
	equal(hero.level, Character.MAX_LEVEL, "capped")
	equal(hero.xp, 0, "nothing banked")
	check(hero.gain_experience(100) == null, "no further advance")


func test_fighting_earns_experience_and_killing_earns_more() -> void:
	var battle := battle_of([["fighter", PLAYER, Vector2i.ZERO], ["fighter", ENEMY, Vector2i(1, 0)]])
	var hero := battle.units[0]
	battle.attack(hero, battle.units[1])
	equal(hero.character.xp, 12, "a hit on an equal")
	hero.reset_turn()
	battle.units[1].hp = 1
	battle.attack(hero, battle.units[1])
	equal(hero.character.xp, 54, "twelve for the hit and thirty for the kill")


func test_levelling_mid_battle_raises_current_health() -> void:
	var battle := battle_of([["fighter", PLAYER, Vector2i.ZERO], ["fighter", ENEMY, Vector2i(1, 0)]])
	var hero := battle.units[0]
	hero.hp = 4
	hero.character.xp = 95
	battle.attack(hero, battle.units[1])
	equal(hero.character.level, 2, "level up")
	equal(hero.hp, 7, "gains the new hit points")
	equal(hero.max_hp, 13, "maximum raised")


func test_enemies_and_wasted_actions_learn_nothing() -> void:
	var battle := battle_of([["caster", PLAYER, Vector2i.ZERO], ["fighter", ENEMY, Vector2i(1, 0)]])
	var healer := battle.units[0]
	battle.use(healer, healer.skills()[1], healer.cell)
	equal(healer.character.xp, 0, "mending a healthy unit")
	battle.end_turn()
	battle.attack(battle.units[1], healer)
	equal(battle.units[1].character.xp, 0, "enemies do not level")


func test_healing_earns_experience() -> void:
	var battle := battle_of(
		[["caster", PLAYER, Vector2i.ZERO], ["fighter", PLAYER, Vector2i(1, 0)], ["fighter", ENEMY, Vector2i(4, 0)]]
	)
	var healer := battle.units[0]
	battle.units[1].hp = 2
	check(battle.use(healer, healer.skills()[1], Vector2i(1, 0)), "mends")
	equal(healer.character.xp, 14, "support award")


func test_victory_keeps_progress_and_reports_it() -> void:
	var campaign := Campaign.new(Missions.campaign_data())
	campaign.roster[0].xp = 80
	var battle := campaign.create_battle()
	battle.units[1].take_damage(100)
	var report := campaign.finish(battle)
	equal(campaign.roster[0].level, 2, "victory experience carried the hero over")
	equal(campaign.roster[0].xp, 10, "remainder")
	equal(report.advances.size(), 1, "reported once")
