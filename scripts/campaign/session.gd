extends RefCounted
## One sitting of the game: the loaded data, the campaign being played and when
## it gets saved.

const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Skirmish := preload("res://scripts/skirmish/skirmish.gd")

var data: GameData
var saves: SaveGame
## Null until a campaign is started or loaded.
var campaign: Campaign
## The skirmish last set up, so that it can be fought again.
var skirmish: Skirmish


func _init(game_data: GameData, save_directory: String) -> void:
	data = game_data
	saves = SaveGame.new(data, save_directory)


func new_campaign() -> void:
	campaign = Campaign.new(data)
	autosave()


## Replaces the current campaign when the slot loads cleanly.
func load_game(slot: String) -> SaveGame.Loaded:
	var loaded := saves.read(slot)
	if loaded.errors.is_empty():
		campaign = loaded.campaign
	return loaded


## Sets up a skirmish for the open company. Without one, a stand-in company
## fights, and nothing it gains is kept.
func plan_skirmish(seed_text: String, difficulty_id: String) -> Skirmish:
	var company := campaign if campaign != null else Campaign.new(data)
	var difficulty := data.skirmish_rules.difficulty(difficulty_id)
	return Skirmish.new(data, seed_text, difficulty, company, campaign == null)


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
		if skirmish.company == campaign:
			autosave()
	else:
		report = campaign.finish(battle)
		autosave()
	report.record = battle.record
	return report


## Failing to autosave must not stop play, so it is only reported. Skirmishes
## are not saved; the company is, once one is won.
func autosave(battle: Battle = null) -> void:
	if campaign == null or (battle != null and battle.mission_id == ""):
		return
	var outcome := saves.write(SaveGame.AUTOSAVE, campaign, battle)
	if outcome != OK:
		push_warning("Autosave failed: %s" % error_string(outcome))
