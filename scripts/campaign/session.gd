extends RefCounted
## One sitting of the game: the loaded data, the campaign being played and when
## it gets saved.

const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")

var data: GameData
var saves: SaveGame
## Null until a campaign is started or loaded.
var campaign: Campaign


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


## Settles a decided battle. A defeat leaves the company as it was beforehand.
func finish_mission(battle: Battle) -> Campaign.Report:
	var report := campaign.finish(battle)
	autosave()
	return report


## Failing to autosave must not stop play, so it is only reported.
func autosave(battle: Battle = null) -> void:
	var outcome := saves.write(SaveGame.AUTOSAVE, campaign, battle)
	if outcome != OK:
		push_warning("Autosave failed: %s" % error_string(outcome))
