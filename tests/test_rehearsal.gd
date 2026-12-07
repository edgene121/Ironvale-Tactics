extends "res://tests/case.gd"
## Fighting a won mission again from the war table.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const HallTests := preload("res://tests/test_hall.gd")
const Rehearsal := preload("res://scripts/campaign/rehearsal.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Session := preload("res://scripts/campaign/session.gd")
const Unit := preload("res://scripts/unit.gd")

const DIRECTORY := "user://test_rehearsal"

var data := Fixtures.data(HallTests.hall_tables())


func clean_up() -> void:
	for folder in [DIRECTORY.path_join("maps"), DIRECTORY]:
		if DirAccess.dir_exists_absolute(folder):
			for file in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file))
			DirAccess.remove_absolute(folder)


## A campaign that has won its first mission.
func _veterans() -> Campaign:
	var campaign := Campaign.new(data)
	var battle: Variant = HallTests.new().ann_wins(campaign)
	campaign.finish(battle)
	return campaign


func _win(battle: Variant) -> void:
	for foe: Unit in battle.living(Unit.Team.ENEMY):
		foe.hp = 0


func test_only_won_missions_are_offered() -> void:
	var fresh := Campaign.new(data)
	check(Rehearsal.missions_won(fresh).is_empty(), "nothing won yet")
	var campaign := _veterans()
	var won := Rehearsal.missions_won(campaign)
	equal(won.size(), 1, "one mission won")
	equal(won[0].id, "field", "the first")


func test_a_rehearsal_keeps_experience_but_not_the_road() -> void:
	var campaign := _veterans()
	var plan := Rehearsal.new(data.missions["field"], campaign)
	var battle := plan.create_battle()
	equal(battle.mission_id, "", "told apart from the campaign's own battles")
	check(not SaveGame.can_save(battle), "not saved")
	equal(battle.living(Unit.Team.ENEMY).size(), 2, "the mission's foes")
	var gold := campaign.gold
	var xp := campaign.roster[0].xp
	var level := campaign.roster[0].level
	battle.move(battle.units[0], Vector2i(2, 0))
	battle.units[2].hp = 1
	battle.attack(battle.units[0], battle.units[2])
	_win(battle)
	var report := plan.finish(battle)
	check(report.skirmish, "reported like a skirmish")
	equal(report.gold, 0, "no reward")
	equal(campaign.gold, gold, "and no gold")
	check(campaign.roster[0].xp != xp or campaign.roster[0].level > level, "experience kept")
	equal(campaign.progress, 1, "the campaign does not move on")
	equal(campaign.taken, ["field"] as Array[String], "nor does its road")
	equal(campaign.hall.stat("Ann", "battles"), 2, "the battle goes into the hall")


func test_the_session_fights_a_mission_again() -> void:
	var session := Session.new(data, DIRECTORY)
	session.campaign = _veterans()
	var plan := session.plan_rehearsal(data.missions["field"])
	check(session.skirmish == plan, "set up for fighting again")
	var battle := plan.create_battle()
	_win(battle)
	equal(session.rematch(battle).mission_id, "", "a rematch is the same rehearsal")
	var report := session.finish_mission(battle)
	check(report.victory and not report.new_best, "won, with no record kept")
	equal(session.profile.skirmish_wins, 0, "not counted as a skirmish")
	equal(session.campaign.progress, 1, "the campaign waits")
