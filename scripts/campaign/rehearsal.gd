extends RefCounted
## A mission already won, fought again from the war table. The battle is the
## mission's own, with the foes the campaign flags allow at the campaign's
## difficulty; like a skirmish it is not saved and the campaign does not move
## on. The company keeps the experience, bonds and spoils and may better the
## mission's medal, but earns no gold beyond what chests hold.

const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")

var mission: MissionDef
var company: Campaign
## Never a stand-in: only an open campaign has missions to fight again.
var practice := false


func _init(fought: MissionDef, fighters: Campaign) -> void:
	mission = fought
	company = fighters


## The missions `campaign` has won, in the order it won them.
static func missions_won(campaign: Campaign) -> Array[MissionDef]:
	var result: Array[MissionDef] = []
	for id in campaign.taken.slice(0, campaign.progress):
		if campaign.data.missions.has(id):
			result.append(campaign.data.missions[id])
	return result


## A battle on the mission that is told apart from the campaign's own.
func create_battle() -> Battle:
	var battle := company.battle_for(mission)
	battle.mission_id = ""
	return battle


func finish(battle: Battle) -> Campaign.Report:
	var report := company.finish_aside(battle, 0)
	if report.victory:
		company.award_medal(mission, battle, report)
	return report


## Rehearsals keep no records.
func record_key() -> String:
	return ""
