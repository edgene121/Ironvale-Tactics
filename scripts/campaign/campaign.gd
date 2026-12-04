extends RefCounted
## The company's progress between battles.

const Battle := preload("res://scripts/battle.gd")
const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Inventory := preload("res://scripts/inventory.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const Unit := preload("res://scripts/unit.gd")

## Experience every hero still standing earns for winning a mission.
const VICTORY_EXPERIENCE := 30


## What a finished battle changed.
class Report:
	var victory := false
	var gold := 0
	## Item -> number gained.
	var items := {}
	var recruits: Array[Character] = []
	## Levels gained over the whole mission.
	var advances: Array[Character.Advance] = []


var data: GameData
var roster: Array[Character] = []
## Number of missions won.
var progress := 0
var gold := 0
var inventory: Inventory


## Begins a new campaign.
func _init(game_data: GameData) -> void:
	data = game_data
	gold = data.starting_gold
	inventory = Inventory.new(data.starting_items)
	for member in data.starting_party:
		roster.append(member.clone())


func is_complete() -> bool:
	return progress >= data.mission_order.size()


## The next mission to fight, or null once the campaign is won.
func current_mission() -> MissionDef:
	return null if is_complete() else data.missions[data.mission_order[progress]]


## A battle for the current mission. It works on copies, so abandoning or losing
## it leaves the company as it was.
func create_battle() -> Battle:
	var party: Array[Character] = []
	for member in roster:
		party.append(member.clone())
	var battle := build_battle(data, current_mission(), party)
	battle.inventory = inventory.clone()
	return battle


static func build_battle(game_data: GameData, mission: MissionDef, party: Array[Character]) -> Battle:
	var battle := Battle.new(Grid.new(mission.rows, game_data.terrain))
	battle.mission_id = mission.id
	battle.objective = mission.objective
	for i in mini(party.size(), mission.deployment.size()):
		battle.add_unit(Unit.new(party[i], Unit.Team.PLAYER, mission.deployment[i]))
	for spawn in mission.enemies:
		battle.add_unit(_enemy(spawn))
	for entry in mission.waves:
		var wave := Battle.Wave.new(entry.turn)
		for spawn in entry.spawns:
			wave.units.append(_enemy(spawn))
		battle.waves.append(wave)
	return battle


## Collects the rewards of a won battle. A lost battle changes nothing.
func finish(battle: Battle) -> Report:
	var report := Report.new()
	var mission := current_mission()
	if mission == null or battle.mission_id != mission.id or battle.winner() != Unit.Team.PLAYER:
		return report
	report.victory = true
	# Fallen heroes are carried home and fight again.
	# `battle` holds copies in roster order, so they replace the originals.
	var company: Array[Character] = []
	for unit in battle.units:
		if unit.team != Unit.Team.PLAYER:
			continue
		if unit.is_alive():
			unit.gain_experience(VICTORY_EXPERIENCE)
		var advance := unit.character.advance_since(roster[company.size()].level)
		if advance != null:
			report.advances.append(advance)
		company.append(unit.character)
	roster = company
	inventory = battle.inventory.clone()
	report.items = mission.reward_items
	for item: Defs.ItemDef in mission.reward_items:
		inventory.add(item, mission.reward_items[item])
	report.gold = mission.reward_gold
	gold += mission.reward_gold
	for recruit in mission.recruits:
		var joined: Character = recruit.clone()
		roster.append(joined)
		report.recruits.append(joined)
	progress += 1
	return report


## Moves an item from the stores onto a hero, returning what it replaces there.
func equip(member: Character, item: Defs.ItemDef) -> bool:
	if not member.class_def.can_equip(item) or not inventory.remove(item):
		return false
	if member.equipment.has(item.slot):
		inventory.add(member.equipment[item.slot])
	member.equipment[item.slot] = item
	return true


## Returns a worn item to the stores. A weapon can only be swapped for another.
func unequip(member: Character, slot: String) -> bool:
	if slot == "weapon" or not member.equipment.has(slot):
		return false
	inventory.add(member.equipment[slot])
	member.equipment.erase(slot)
	return true


## Items on sale, in the order the data lists them.
func shop_stock() -> Array[Defs.ItemDef]:
	var result: Array[Defs.ItemDef] = []
	for item: Defs.ItemDef in data.shop:
		if data.shop[item] <= progress:
			result.append(item)
	return result


func buy(item: Defs.ItemDef) -> bool:
	if not shop_stock().has(item) or gold < item.price:
		return false
	gold -= item.price
	inventory.add(item)
	return true


static func sale_value(item: Defs.ItemDef) -> int:
	@warning_ignore("integer_division")
	return item.price / 2


func sell(item: Defs.ItemDef) -> bool:
	if sale_value(item) <= 0 or not inventory.remove(item):
		return false
	gold += sale_value(item)
	return true


static func _enemy(spawn: MissionDef.Spawn) -> Unit:
	var unit := Unit.new(spawn.character.clone(), Unit.Team.ENEMY, spawn.cell)
	unit.behavior = spawn.behavior
	unit.is_leader = spawn.is_leader
	return unit
