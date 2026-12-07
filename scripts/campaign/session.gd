extends RefCounted
## One sitting of the game: the loaded data, the campaign being played and when
## it gets saved.

const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const CustomMap := preload("res://scripts/skirmish/custom_map.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const MapLibrary := preload("res://scripts/skirmish/map_library.gd")
const Profile := preload("res://scripts/campaign/profile.gd")
const Rehearsal := preload("res://scripts/campaign/rehearsal.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Settings := preload("res://scripts/settings.gd")
const Skirmish := preload("res://scripts/skirmish/skirmish.gd")
const Unit := preload("res://scripts/unit.gd")

var data: GameData
var saves: SaveGame
## Skirmish maps drawn in the editor, kept beside the saves.
var maps: MapLibrary
## Achievements and skirmish victories, across every campaign.
var profile: Profile
## The player's preferences, kept beside the saves.
var settings: Settings
## Null until a campaign is started or loaded.
var campaign: Campaign
## The skirmish (a Skirmish) or mission fought again (a Rehearsal) last set
## up, so that it can be fought again. Both make battles with no mission id.
var skirmish: Variant = null


func _init(game_data: GameData, save_directory: String) -> void:
	data = game_data
	saves = SaveGame.new(data, save_directory)
	maps = MapLibrary.new(save_directory.path_join("maps"))
	profile = Profile.new(save_directory.path_join("profile.json"))
	settings = Settings.new(save_directory.path_join("settings.json"))


## Starts a campaign at the difficulty `difficulty_id`, or the usual one.
func new_campaign(difficulty_id := "") -> void:
	campaign = Campaign.new(data, data.difficulties.get(difficulty_id))
	autosave()


## Replaces the current campaign when the slot loads cleanly.
func load_game(slot: String) -> SaveGame.Loaded:
	var loaded := saves.read(slot)
	if loaded.errors.is_empty():
		campaign = loaded.campaign
	return loaded


## Sets up a skirmish for the open company. Without one, a stand-in company
## fights, and nothing it gains is kept.
## `drawn` is a map from the editor to fight on instead of a generated one.
func plan_skirmish(seed_text: String, difficulty_id: String, drawn: CustomMap = null) -> Skirmish:
	var company := campaign if campaign != null else Campaign.new(data)
	var difficulty := data.skirmish_rules.difficulty(difficulty_id)
	return Skirmish.new(data, seed_text, difficulty, company, campaign == null, drawn)


## A fresh start of the battle `battle` was fought for.
func rematch(battle: Battle) -> Battle:
	if battle.mission_id == "" and skirmish != null:
		return skirmish.create_battle()
	return campaign.create_battle()


## Settles a decided battle. A defeat leaves the company as it was beforehand.
func finish_mission(battle: Battle) -> Campaign.Report:
	var report: Campaign.Report
	if battle.mission_id == "":
		report = skirmish.finish(battle)
		if skirmish.company == campaign and campaign.is_lost():
			saves.erase(SaveGame.AUTOSAVE)
		elif skirmish.company == campaign:
			autosave()
	else:
		report = campaign.finish(battle)
		if campaign.is_lost():
			# An ironman company that is no more cannot be continued.
			saves.erase(SaveGame.AUTOSAVE)
		else:
			autosave()
	report.record = battle.record
	update_codex(battle)
	var won := battle.winner() == Unit.Team.PLAYER
	if won and battle.mission_id == "" and skirmish.record_key() != "":
		profile.skirmish_wins += 1
		var falls := 0
		for tally in battle.record.standings(Unit.Team.PLAYER):
			falls += tally.falls
		report.new_best = profile.records.submit(
			skirmish.record_key(), battle.turn, falls, int(Time.get_unix_time_from_system())
		)
		profile.save()
	report.achievements = check_achievements(battle.record, won)
	return report


## Earns the achievements the game now meets, judged by the open campaign or
## the skirmish company, and `record` when a battle was just decided.
func check_achievements(record: RefCounted = null, won := false) -> Array[GameData.AchievementDef]:
	var company: Campaign = campaign
	if skirmish != null and record != null and skirmish.practice:
		company = skirmish.company
	var situation := profile.context(company, record, won, maps.maps().size())
	return profile.award(data.achievement_list(), situation)


## Notes in the codex what `battle` showed, if given, and what the open
## campaign holds, saving the profile when anything was new. Returns how many
## entries were new.
func update_codex(battle: Battle = null) -> int:
	var found := 0
	if battle != null:
		found += profile.codex.note_battle(battle)
	if campaign != null:
		found += profile.codex.note_company(campaign)
	if found > 0:
		profile.save()
	return found


## Whether the player may save, load or restart by hand: not in an ironman
## campaign, where the autosave is the only record.
func allows_manual_saves() -> bool:
	return campaign == null or not campaign.is_ironman()


## In an ironman campaign the autosave follows a battle order by order, on
## either side's turn, so leaving and continuing takes nothing back.
func keep_battle(battle: Battle) -> void:
	if campaign != null and campaign.is_ironman() and not battle.is_over():
		autosave(battle)


## Failing to autosave must not stop play, so it is only reported. Skirmishes
## are not saved; the company is, once one is won.
func autosave(battle: Battle = null) -> void:
	if campaign == null or (battle != null and battle.mission_id == ""):
		return
	var outcome := saves.write(SaveGame.AUTOSAVE, campaign, battle)
	if outcome != OK:
		push_warning("Autosave failed: %s" % error_string(outcome))


## Sets up `mission`, already won, to be fought again by the open campaign.
func plan_rehearsal(mission: GameData.MissionDef) -> Rehearsal:
	skirmish = Rehearsal.new(mission, campaign)
	return skirmish
