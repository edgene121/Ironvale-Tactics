extends "res://tests/case.gd"
## Skirmish records: the best victory on each seed, difficulty and map, kept
## in the profile, and the seed of the day.

const GameData := preload("res://scripts/data/game_data.gd")
const Profile := preload("res://scripts/campaign/profile.gd")
const Records := preload("res://scripts/skirmish/records.gd")
const Session := preload("res://scripts/campaign/session.gd")
const Unit := preload("res://scripts/unit.gd")

const DIRECTORY := "user://test_records"


func clean_up() -> void:
	for folder in [DIRECTORY.path_join("maps"), DIRECTORY]:
		if DirAccess.dir_exists_absolute(folder):
			for file in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file))
			DirAccess.remove_absolute(folder)


func test_fewer_turns_then_fewer_falls_make_a_better_record() -> void:
	var records := Records.new()
	var key := Records.key_for("", " 42 ", "hard")
	equal(key, "|42|hard", "a key from the seed and difficulty")
	check(records.submit(key, 6, 1), "the first victory is the best so far")
	check(not records.submit(key, 7, 0), "a slower one is not")
	check(not records.submit(key, 6, 1), "nor an equal one")
	check(records.submit(key, 6, 0), "as quick with nobody fallen is")
	check(records.submit(key, 5, 3), "a quicker one is, whatever it cost")
	equal(records.record(key)["turns"], 5, "the best is kept")
	check(records.record("|1|easy").is_empty(), "nothing for a fight never won")


func test_records_are_described_and_ranked() -> void:
	var records := Records.new()
	records.submit(Records.key_for("", "9", "normal"), 8, 0)
	records.submit(Records.key_for("Harbour", "3", "hard"), 4, 2)
	records.submit(Records.key_for("", "1", "easy"), 4, 1)
	equal(records.ranked(), ["|1|easy", "Harbour|3|hard", "|9|normal"] as Array[String], "quickest first")
	equal(Records.describe(records.record("|9|normal")), "Won on turn 8, no hero fallen", "described")
	equal(Records.describe(records.record("|1|easy")), "Won on turn 4, 1 fallen", "with its losses")
	equal(Records.title("Harbour|3|hard"), "Harbour, seed 3, hard", "a drawn map")
	equal(Records.title("|9|normal"), "Seed 9, normal", "generated ground")
	for i in Records.SHOWN + 3:
		records.submit(Records.key_for("", str(100 + i), "easy"), 10, 0)
	equal(records.ranked().size(), Records.SHOWN, "only the best few are listed")


func test_the_seed_of_the_day() -> void:
	equal(Records.daily_seed({"year": 2026, "month": 3, "day": 9}), "day-2026-03-09", "from the date")
	check(Records.today().begins_with("day-"), "today's")
	check(Records.daily_seed({"year": 2026, "month": 3, "day": 10}) != "day-2026-03-09", "a new one each day")


func test_records_are_kept_in_the_profile() -> void:
	var path := DIRECTORY.path_join("profile.json")
	var profile := Profile.new(path)
	profile.records.submit("|42|hard", 5, 1, 1000)
	equal(profile.save(), OK, "written")
	var again := Profile.new(path)
	equal(again.records.record("|42|hard"), {"turns": 5, "falls": 1, "when": 1000}, "read back")
	var records := Records.new()
	records.apply_dict({
		"|1|easy": {"turns": 3, "falls": 0, "when": 5},
		"|2|easy": {"turns": 0, "falls": 0, "when": 5},
		"|3|easy": {"turns": "fast", "falls": 0, "when": 5},
		"|4|easy": {"turns": 3},
		"|5|easy": [1, 2],
	})
	equal(records.best.keys(), ["|1|easy"], "only sensible records are taken")
	records.apply_dict("nonsense")
	check(records.best.is_empty(), "a damaged list starts empty")


func test_a_won_skirmish_sets_a_record() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	var session := Session.new(shipped, DIRECTORY)
	session.new_campaign()
	var first := _win(session)
	check(first.new_best, "the first victory sets the record")
	var key: String = session.skirmish.record_key()
	equal(session.profile.records.record(key)["turns"], 1, "won on the first turn")
	var second := _win(session)
	check(not second.new_best, "an equal victory does not")
	var reread := Profile.new(DIRECTORY.path_join("profile.json"))
	check(not reread.records.record(key).is_empty(), "saved in the profile")


## Plans skirmish 5 and wins it at once.
func _win(session: Session) -> RefCounted:
	session.skirmish = session.plan_skirmish("5", "normal")
	var battle: Variant = session.skirmish.create_battle()
	for foe: Unit in battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	battle.waves.clear()
	battle.end_turn()
	equal(battle.winner(), Unit.Team.PLAYER, "won")
	return session.finish_mission(battle)
