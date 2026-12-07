extends "res://tests/case.gd"
## The hall of heroes and achievements: lifetime figures from battles, saving
## them, and earning achievements that outlast any one campaign.

const AchievementDef := preload("res://scripts/data/achievement_def.gd")
const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Hall := preload("res://scripts/campaign/hall.gd")
const Profile := preload("res://scripts/campaign/profile.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")

const RouteTests := preload("res://tests/test_route.gd")
const PROFILE := "user://test_profile/profile.json"


## Ann and Bo against two fighters on one row, with a few achievements.
static func hall_tables() -> Dictionary:
	var source := Fixtures.tables()
	source["missions"] = {
		"field": RouteTests.mission({
			"map": ["........"], "deployment": [[0, 0], [1, 0]],
			"enemies": [{"class": "fighter", "at": [3, 0]}, {"class": "fighter", "at": [7, 0]}],
		}),
		"field2": RouteTests.mission({"deployment": [[0, 0], [1, 0]]}),
	}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter"}, {"name": "Bo", "class": "caster"}], "missions": ["field", "field2"],
	}
	source["achievements"] = {
		"blood": {"name": "Blood", "description": "", "kind": "hero", "stat": "kills", "total": 1},
		"pair": {"name": "Pair", "description": "", "kind": "battle", "stat": "kills", "total": 2},
		"clean": {"name": "Clean", "description": "", "kind": "flawless"},
		"won": {"name": "Won", "description": "", "kind": "missions", "total": 1},
		"skirmisher": {"name": "Skirmisher", "description": "", "kind": "skirmishes", "total": 2},
		"drawn": {"name": "Drawn", "description": "", "kind": "maps", "total": 1},
	}
	return source


var data := Fixtures.data(hall_tables())


func clean_up() -> void:
	if FileAccess.file_exists(PROFILE):
		DirAccess.remove_absolute(PROFILE)
	if DirAccess.dir_exists_absolute(PROFILE.get_base_dir()):
		DirAccess.remove_absolute(PROFILE.get_base_dir())


## Ann fells both foes, the second after walking up to it.
func ann_wins(campaign: Campaign) -> Battle:
	var battle := campaign.create_battle()
	var ann := battle.units[0]
	battle.units[2].hp = 1
	battle.units[3].hp = 1
	battle.move(ann, Vector2i(2, 0))
	battle.attack(ann, battle.units[2])
	battle.end_turn()
	battle.end_turn()
	battle.units[3].cell = Vector2i(3, 0)
	battle.attack(ann, battle.units[3])
	return battle


func test_a_battle_goes_into_the_hall() -> void:
	var campaign := Campaign.new(data)
	var battle := ann_wins(campaign)
	campaign.finish(battle)
	var hall := campaign.hall
	equal(hall.stat("Ann", "battles"), 1, "Ann fought")
	equal(hall.stat("Bo", "battles"), 1, "so did Bo, without lifting a finger")
	equal(hall.stat("Ann", "kills"), 2, "Ann felled two")
	equal(hall.stat("Ann", "victories"), 1, "a victory")
	equal(hall.stat("Ann", "mvp"), 1, "and the most valuable")
	equal(hall.stat("Ann", "distance"), 2, "cells marched")
	equal(hall.total("kills"), 2, "the company's total")
	equal(hall.leader("kills"), "Ann", "the leader")
	check(not hall.records.has("Test"), "foes have no place in it")


func test_a_lost_battle_counts_too() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	for hero in battle.living(Unit.Team.PLAYER):
		hero.hp = 0
	campaign.finish(battle)
	equal(campaign.hall.stat("Ann", "battles"), 1, "fought")
	equal(campaign.hall.stat("Ann", "victories"), 0, "not won")
	equal(campaign.progress, 0, "and the campaign has not moved on")


func test_the_hall_survives_a_save() -> void:
	var campaign := Campaign.new(data)
	campaign.finish(ann_wins(campaign))
	campaign.hall.restore("Cy", {"kills": 3})
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign)))
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.errors, [] as Array[String], "loads")
	equal(loaded.campaign.hall.stat("Ann", "kills"), 2, "Ann's deeds")
	equal(loaded.campaign.hall.stat("Cy", "kills"), 3, "the fallen keep their place")
	encoded["campaign"]["hall"]["Ann"]["kills"] = -4
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "figures are counts")
	encoded["campaign"].erase("hall")
	encoded["version"] = 7
	var old := SaveGame.new(data).decode(encoded)
	check(old.errors.is_empty() and old.campaign.hall.records.is_empty(), "an older save starts with an empty hall")


func test_achievements_measure_their_progress() -> void:
	var campaign := Campaign.new(data)
	var battle := ann_wins(campaign)
	campaign.finish(battle)
	var profile := Profile.new(PROFILE)
	var situation := profile.context(campaign, battle.record, true)
	var defs := data.achievements
	check(defs["blood"].is_met(situation), "a hero felled a foe")
	check(defs["pair"].is_met(situation), "two in one battle")
	check(defs["clean"].is_met(situation), "nobody fell")
	check(defs["won"].is_met(situation), "a mission won")
	equal(defs["skirmisher"].progress(situation), Vector2i(0, 2), "no skirmishes yet")
	check(not defs["pair"].is_met(profile.context(campaign, battle.record, false)), "single-battle feats need a victory")
	check(defs["drawn"].is_met(profile.context(null, null, false, 1)), "a map was saved")


func test_a_fall_spoils_a_flawless_victory() -> void:
	var campaign := Campaign.new(data)
	var battle := ann_wins(campaign)
	battle.units[1].hp = 0
	battle.unit_tally(battle.units[1]).falls = 1
	var profile := Profile.new(PROFILE)
	check(not data.achievements["clean"].is_met(profile.context(campaign, battle.record, true)), "Bo fell")


func test_earned_achievements_are_kept_across_campaigns() -> void:
	var campaign := Campaign.new(data)
	var battle := ann_wins(campaign)
	campaign.finish(battle)
	var profile := Profile.new(PROFILE)
	var fresh := profile.award(data.achievement_list(), profile.context(campaign, battle.record, true))
	equal(fresh.map(func(found: AchievementDef) -> String: return found.id), ["blood", "pair", "clean", "won"], "four earned")
	check(profile.award(data.achievement_list(), profile.context(campaign, battle.record, true)).is_empty(), "each only once")
	profile.skirmish_wins = 2
	profile.save()
	var again := Profile.new(PROFILE)
	check(again.has("pair") and again.earned.size() == 4, "read back from the file")
	equal(again.skirmish_wins, 2, "with the skirmishes won")
	var later := Campaign.new(data)
	equal(again.award(data.achievement_list(), again.context(later)).size(), 1, "a new campaign earns only what is new: the skirmishes")


func test_a_damaged_profile_starts_afresh() -> void:
	DirAccess.make_dir_recursive_absolute(PROFILE.get_base_dir())
	var file := FileAccess.open(PROFILE, FileAccess.WRITE)
	file.store_string("{not json")
	file.close()
	var profile := Profile.new(PROFILE)
	check(profile.earned.is_empty() and profile.skirmish_wins == 0, "nothing is lost but the file")


func test_broken_achievements_are_reported() -> void:
	var cases := {
		"'kind' must be one of": {"name": "X", "description": "", "kind": "nonsense"},
		"'total' must be at least 1": {"name": "X", "description": "", "kind": "missions", "total": 0},
		"'stat' must be one of": {"name": "X", "description": "", "kind": "hero", "stat": "luck", "total": 1},
		"no ending 'happy'": {"name": "X", "description": "", "kind": "ending", "ending": "happy"},
	}
	for expected: String in cases:
		var source := hall_tables()
		source["achievements"]["broken"] = cases[expected]
		var broken := GameData.new()
		check(not broken.load_tables(source), "refused: " + expected)
		check("\n".join(broken.errors).contains(expected), "explains: " + expected)


func test_the_shipped_achievements() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	check(shipped.achievements.size() >= 25, "about twenty-five")
	var kinds := {}
	for found: AchievementDef in shipped.achievement_list():
		kinds[found.kind] = true
	equal(kinds.size(), AchievementDef.KINDS.size(), "every kind is used")
