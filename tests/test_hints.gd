extends "res://tests/case.gd"
## Field notes: which a battle calls for, giving each once, and keeping what
## was given in the profile.

const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const FieldTests := preload("res://tests/test_field.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Hints := preload("res://scripts/campaign/hints.gd")
const Objective := preload("res://scripts/objective.gd")
const Profile := preload("res://scripts/campaign/profile.gd")
const Unit := preload("res://scripts/unit.gd")

const DIRECTORY := "user://test_hints"

var data := Fixtures.data(FieldTests.field_tables())


func clean_up() -> void:
	var path := DIRECTORY.path_join("profile.json")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if DirAccess.dir_exists_absolute(DIRECTORY):
		DirAccess.remove_absolute(DIRECTORY)


func test_a_plain_battle_needs_no_notes() -> void:
	var battle := Fixtures.battle(PackedStringArray(["....", "...."]), [
		["fighter", Unit.Team.PLAYER, Vector2i.ZERO], ["fighter", Unit.Team.ENEMY, Vector2i(3, 1)],
	], data)
	equal(Hints.relevant(battle), [] as Array[String], "nothing out of the way")


func test_the_ground_sky_and_foes_call_for_notes() -> void:
	var battle := Fixtures.battle(PackedStringArray(["gh..", "..p."]), [
		["fighter", Unit.Team.PLAYER, Vector2i.ZERO], ["hound", Unit.Team.ENEMY, Vector2i(3, 1)],
	], data)
	battle.field.weather = data.weather["fog"]
	battle.objective.kind = "survive"
	battle.waves.append(Battle.Wave.new(3))
	var notes := Hints.relevant(battle)
	equal(notes, ["survive", "reinforcements", "fog", "weather", "fire", "structure", "height"] as Array[String],
		"the goal, the reinforcements, the fog, then the ground, in order")
	battle.field.weather = data.weather["storm"]
	check(Hints.relevant(battle).has("lightning"), "a storm")
	check(not Hints.relevant(battle).has("fog"), "with no fog")


func test_the_shipped_missions_call_for_their_notes() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	var company := Campaign.new(shipped)
	var keep := Hints.relevant(company.battle_for(shipped.missions["keep"]))
	check(keep.has("defeat_leader") and keep.has("lever"), "the keep has a leader and a lever")
	var causeway := Hints.relevant(company.battle_for(shipped.missions["causeway"]))
	check(causeway.has("aura") and causeway.has("flyers") and causeway.has("lightning"), "the causeway's banner, harpies and storm")
	var every := {}
	for mission: Variant in shipped.missions.values():
		for id in Hints.relevant(company.battle_for(mission)):
			every[id] = true
	for id: String in ["riders", "summoner", "trap", "chest", "ballista", "ladder", "reach"]:
		check(every.has(id), "some mission calls for '%s'" % id)


func test_a_note_is_given_once_and_remembered() -> void:
	var battle := Fixtures.battle(PackedStringArray(["gh.."]), [
		["fighter", Unit.Team.PLAYER, Vector2i.ZERO], ["fighter", Unit.Team.ENEMY, Vector2i(3, 0)],
	], data)
	var path := DIRECTORY.path_join("profile.json")
	var profile := Profile.new(path)
	equal(profile.hints.fresh(battle), ["fire", "height"] as Array[String], "both are new")
	profile.hints.mark("fire")
	profile.hints.mark("nonsense")
	equal(profile.hints.fresh(battle), ["height"] as Array[String], "fire was given")
	profile.save()
	var again := Profile.new(path)
	equal(again.hints.to_list(), ["fire"], "remembered, and nothing unknown")
	again.hints.apply_list("damaged")
	check(again.hints.seen.is_empty(), "a damaged list starts empty")
