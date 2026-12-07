extends RefCounted
## The company's progress between battles.

const Battle := preload("res://scripts/battle.gd")
const BattleLog := preload("res://scripts/battle_log.gd")
const Bonds := preload("res://scripts/bonds.gd")
const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")
const DialogueDef := preload("res://scripts/data/dialogue_def.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Hall := preload("res://scripts/campaign/hall.gd")
const Medals := preload("res://scripts/campaign/medals.gd")
const Inventory := preload("res://scripts/inventory.gd")
const MissionEvents := preload("res://scripts/mission_events.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const Objective := preload("res://scripts/objective.gd")
const RouteDef := preload("res://scripts/data/route_def.gd")
const Talk := preload("res://scripts/campaign/talk.gd")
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
	## Bonds that reached a new rank.
	var milestones: Array[Bonds.Milestone] = []
	## Names of heroes lost for good, under permadeath.
	var fallen: Array[String] = []
	## Names of heroes now able to choose a promotion.
	var promotable: Array[String] = []
	## Material -> number taken from the fallen.
	var materials := {}
	## Hero name -> talent points earned.
	var talent_points := {}
	## Set for a skirmish, which does not advance the campaign.
	var skirmish := false
	## How the battle went, for its report and replay; set by the session.
	var record: BattleLog
	## Achievements the battle earned (AchievementDefs); set by the session.
	var achievements: Array = []
	## Set when a won skirmish beat its best record; set by the session.
	var new_best := false
	## The medal the battle earned (Medals), and whether it beat the one kept.
	var medal := 0
	var better_medal := false
	var medal_note := ""


var data: GameData
var roster: Array[Character] = []
## Number of steps of the route completed.
var progress := 0
## Id of the mission taken at each step: those completed, then the current
## one once it is known.
var taken: Array[String] = []
var gold := 0
var inventory: Inventory
var bonds: Bonds
## Names of heroes who have trained since the last mission.
var trained: Array[String] = []
## Names of mercenaries hired so far.
var hired: Array[String] = []
## The difficulty chosen when the campaign began; null only without data for it.
var mode: Defs.DifficultyDef
## Id of the ending reached, set when the last mission is won.
var ending_id := ""
## Conversation id -> the choices made in it, for every scripted talk heard.
var talks := {}
## What each hero has done over all their battles.
var hall := Hall.new()
## Mission id -> the best medal won on it (Medals.BRONZE to GOLD).
var medals := {}


## Begins a new campaign, at the usual difficulty unless another is given.
func _init(game_data: GameData, difficulty: Defs.DifficultyDef = null) -> void:
	data = game_data
	mode = difficulty if difficulty != null else data.default_difficulty()
	gold = data.starting_gold
	inventory = Inventory.new(data.starting_items)
	bonds = Bonds.new(data.bond_rules)
	for member in data.starting_party:
		roster.append(member.clone())


func is_complete() -> bool:
	return progress >= data.route.steps.size()


func current_step() -> RouteDef.Step:
	return null if is_complete() else data.route.steps[progress]


## The next mission to fight, or null once the campaign is won or while a
## choice of missions is waiting.
func current_mission() -> MissionDef:
	var step := current_step()
	if step == null:
		return null
	if taken.size() > progress:
		return step.option(taken[progress])
	var open := step.open_options(self)
	if open.is_empty() or (step.is_choice() and open.size() > 1):
		return null
	return open[0]


func needs_choice() -> bool:
	var step := current_step()
	return step != null and step.is_choice() and taken.size() <= progress and step.open_options(self).size() > 1


## Missions of the current choice the company could take on.
func choices() -> Array[MissionDef]:
	return current_step().open_options(self) if needs_choice() else [] as Array[MissionDef]


## Settles which mission of a choice the company takes on. Final once made.
func choose(mission_id: String) -> bool:
	if not choices().any(func(mission: MissionDef) -> bool: return mission.id == mission_id):
		return false
	taken.append(mission_id)
	return true


## How the campaign ended, or null while it goes on or without endings.
func ending() -> RouteDef.Ending:
	return data.route.ending(ending_id) if is_complete() else null


## Flags set by the missions won so far and by choices made in camp
## conversations, as {flag: true}.
func flags() -> Dictionary:
	var result := {}
	for i in mini(progress, taken.size()):
		for flag in data.missions[taken[i]].sets_flags:
			result[flag] = true
	for talk_id: String in talks:
		var hearing := hearing_of(talk_id)
		if hearing != null:
			for flag: String in hearing.flags:
				result[flag] = true
	return result


## The saved hearing of a scripted conversation, replayed, or null.
func hearing_of(talk_id: String) -> Talk:
	if data.dialogue == null or not data.dialogue.conversations.has(talk_id) or not talks.has(talk_id):
		return null
	return Talk.replay(data.dialogue.conversations[talk_id], talks[talk_id])


## Interludes the company can sit down to now, in the order the data lists them.
func interludes_due() -> Array[DialogueDef.Conversation]:
	var result: Array[DialogueDef.Conversation] = []
	if data.dialogue == null:
		return result
	for talk in data.dialogue.interludes():
		if not talks.has(talk.id) and talk.step <= progress and talk.condition.holds(self):
			result.append(talk)
	return result


## The talk `pair` has next: the one written for them at that rank if there
## is one, or else the lines their classes always say.
func next_bond_talk(pair: Bonds.Pair) -> DialogueDef.Conversation:
	var level := pair.heard + 1
	if data.dialogue != null:
		var scripted := data.dialogue.bond_talk(pair.first, pair.second, level)
		if scripted != null:
			return scripted
	var first := member_named(pair.first)
	var second := member_named(pair.second)
	var title := "%s and %s" % [pair.first, pair.second]
	return DialogueDef.from_lines("bond:%s:%d" % [Bonds.key_of(pair.first, pair.second), level], title, bonds.conversation(first, second, level))


## Settles a talk heard to its end: the choices are kept, and a bond talk
## moves its pair on and adds the bond points its choices gave.
func finish_talk(hearing: Talk, pair: Bonds.Pair = null) -> bool:
	if not hearing.is_over():
		return false
	if data.dialogue != null and data.dialogue.conversations.has(hearing.conversation.id):
		talks[hearing.conversation.id] = hearing.path.duplicate()
	if pair != null:
		pair.heard += 1
		pair.points = mini(pair.points + hearing.bond, bonds.rules.most_points())
	return true


func member_named(hero_name: String) -> Character:
	for member in roster:
		if member.name == hero_name:
			return member
	return null


## The act the company is in, or null for a campaign without acts.
func current_act() -> RouteDef.Act:
	return data.route.act_of(mini(progress, data.route.steps.size() - 1))


## A battle for the current mission. It works on copies, so abandoning or losing
## it leaves the company as it was.
func create_battle() -> Battle:
	return battle_for(current_mission())


## Levels the difficulty adds to the enemies of `mission`. Skirmishes have a
## difficulty of their own.
func enemy_level(mission: MissionDef) -> int:
	return mode.enemy_level if mode != null and mission.id != "" else 0


## Whether fallen heroes are lost for good.
func is_permadeath() -> bool:
	return mode != null and mode.permadeath


func is_ironman() -> bool:
	return mode != null and mode.ironman


## An ironman campaign whose last hero has fallen.
func is_lost() -> bool:
	return roster.is_empty()


## A battle on `mission` for copies of the company, as many as it has room for.
func battle_for(mission: MissionDef) -> Battle:
	var party: Array[Character] = []
	for member in roster:
		party.append(member.clone())
	var battle := build_battle(data, mission, party, flags(), enemy_level(mission))
	battle.inventory = inventory.clone()
	battle.bonds = bonds.clone()
	return battle


## Foes are left out when the campaign flags in `set_flags` say they do not come.
static func build_battle(
	game_data: GameData, mission: MissionDef, party: Array[Character], set_flags: Dictionary = {},
	levels := 0
) -> Battle:
	var battle := Battle.new(Grid.new(mission.rows, game_data.terrain))
	battle.mission_id = mission.id
	battle.objective = mission.objective
	battle.field.weather = mission.weather
	battle.commander = mission.commander
	battle.deployment = mission.deployment.duplicate()
	for i in mini(party.size(), mission.deployment.size()):
		battle.add_unit(Unit.new(party[i], Unit.Team.PLAYER, mission.deployment[i]))
	for spawn in mission.enemies:
		if spawn.appears(set_flags):
			battle.add_unit(_enemy(spawn, levels))
	for entry in mission.waves:
		var wave := Battle.Wave.new(entry.turn)
		for spawn in entry.spawns:
			if spawn.appears(set_flags):
				wave.units.append(_enemy(spawn, levels))
		if not wave.units.is_empty():
			battle.waves.append(wave)
	battle.place_objects(mission.objects, game_data.object_rules)
	battle.events = MissionEvents.new(mission.events)
	for event in mission.events:
		var held: Array[Unit] = []
		for effect in event.effects_of("reinforce"):
			for spawn: MissionDef.Spawn in effect.spawns:
				if spawn.appears(set_flags):
					held.append(_enemy(spawn, levels))
		if not held.is_empty():
			battle.events.reserves[event.id] = held
	return battle


## Collects the rewards of a won battle. A lost battle changes nothing, unless
## fallen heroes are lost for good.
func finish(battle: Battle) -> Report:
	var report := Report.new()
	var mission := current_mission()
	if mission == null or battle.mission_id != mission.id:
		return report
	_enter_in_hall(battle)
	if battle.winner() != Unit.Team.PLAYER:
		_bury(battle, report)
		return report
	_settle(battle, report)
	award_medal(mission, battle, report)
	report.items = mission.reward_items
	for item: Defs.ItemDef in mission.reward_items:
		inventory.add(item, mission.reward_items[item])
	report.gold = _scaled(mission.reward_gold, mode.gold if mode != null else 100) + battle.found_gold
	gold += report.gold
	for recruit in mission.recruits:
		var joined: Character = recruit.clone()
		roster.append(joined)
		report.recruits.append(joined)
	if taken.size() == progress:
		taken.append(mission.id)
	progress += 1
	trained.clear()
	if is_complete():
		var reached := data.route.ending_for(self)
		ending_id = reached.id if reached != null else ""
	return report


## Settles a won skirmish: the company keeps what it learned and is paid, but
## the campaign does not move on.
func finish_skirmish(battle: Battle, mission: MissionDef) -> Report:
	if battle.mission_id != mission.id:
		var report := Report.new()
		report.skirmish = true
		return report
	return finish_aside(battle, mission.reward_gold)


## Settles a battle fought away from the campaign's road, a skirmish or a
## mission fought again: experience, bonds and spoils are kept, with `gold_won`
## and whatever chests held for a victory, but the campaign does not move on.
func finish_aside(battle: Battle, gold_won: int) -> Report:
	var report := Report.new()
	report.skirmish = true
	_enter_in_hall(battle)
	if battle.winner() != Unit.Team.PLAYER:
		_bury(battle, report)
		return report
	_settle(battle, report)
	report.gold = gold_won + battle.found_gold
	gold += report.gold
	return report


## A decided battle goes into the hall of heroes, won or lost.
func _enter_in_hall(battle: Battle) -> void:
	if battle.winner() == Objective.UNDECIDED:
		return
	var heroes: Array[String] = []
	for unit in battle.units:
		if unit.team == Unit.Team.PLAYER and unit.summoner == null:
			heroes.append(unit.name)
	hall.add_battle(battle.record, battle.winner() == Unit.Team.PLAYER, Unit.Team.PLAYER, heroes)


## Takes the heroes, stores and bonds of a won battle home. Fallen heroes are
## carried back and fight again, unless the campaign has permadeath. `battle` holds copies of the first heroes of
## the roster, in order, so they replace the originals.
func _settle(battle: Battle, report: Report) -> void:
	report.victory = true
	var deployed := 0
	for unit in battle.units:
		if unit.team != Unit.Team.PLAYER:
			continue
		if unit.is_alive():
			unit.gain_experience(_scaled(VICTORY_EXPERIENCE, mode.experience if mode != null else 100))
		var advance := unit.character.advance_since(roster[deployed].level)
		if advance != null:
			report.advances.append(advance)
		_award_talent_points(unit.character, advance, report)
		roster[deployed] = unit.character
		deployed += 1
	inventory = battle.inventory.clone()
	report.milestones = battle.bonds.milestones_since(bonds)
	bonds = battle.bonds.clone()
	_gather_spoils(battle, report)
	_bury(battle, report)
	for member in roster:
		if member.can_promote():
			report.promotable.append(member.name)


## Heroes with a talent tree earn points for the victory and for each level
## gained in it.
func _award_talent_points(member: Character, advance: Character.Advance, report: Report) -> void:
	var rules := data.talent_rules
	if rules == null or member.talent_tree() == null:
		return
	var earned := rules.points_per_victory
	if advance != null:
		earned += rules.points_per_level * (advance.to_level - advance.from_level)
	member.talent_points += earned
	if earned > 0:
		report.talent_points[member.name] = earned


## Unlearns a hero's talents at camp, for the price the rules set.
func reset_talents(member: Character) -> bool:
	var price := data.talent_rules.reset_gold if data.talent_rules != null else 0
	if member.talents.is_empty() or gold < price:
		return false
	gold -= price
	member.unlearn_talents()
	return true


## Every foe that fell leaves the materials its class is known for. Summoned
## things leave nothing.
func _gather_spoils(battle: Battle, report: Report) -> void:
	if data.camp_rules == null:
		return
	for unit in battle.units:
		if unit.team == Unit.Team.PLAYER or unit.is_alive() or unit.summoner != null:
			continue
		var left: Dictionary = data.camp_rules.spoils.get(unit.character.class_def.id, {})
		for material: Defs.ItemDef in left:
			report.materials[material] = report.materials.get(material, 0) + left[material]
	for material: Defs.ItemDef in report.materials:
		inventory.add(material, report.materials[material])


## Moves `member` up (negative) or down the roster. Only the first heroes, as
## many as a mission has room for, take the field.
func reorder(member: Character, offset: int) -> bool:
	var from := roster.find(member)
	var to := from + offset
	if from < 0 or to < 0 or to >= roster.size():
		return false
	roster.remove_at(from)
	roster.insert(to, member)
	return true

## Turns `member` into the advanced class `into`. Equipment that comes with the
## new class is put on; whatever it replaces, or the class cannot use, goes to
## the stores.
func promote(member: Character, into: Defs.ClassDef) -> bool:
	if not member.promote(into):
		return false
	for slot: String in into.equipment:
		if member.equipment.has(slot):
			inventory.add(member.equipment[slot])
		member.equipment[slot] = into.equipment[slot]
	for slot: String in member.equipment.keys():
		if not into.can_equip(member.equipment[slot]):
			inventory.add(member.equipment[slot])
			member.equipment.erase(slot)
	return true


## Moves an item from the stores onto a hero, returning what it replaces there.
func equip(member: Character, item: Defs.ItemDef) -> bool:
	if not member.class_def.can_equip(item) or not inventory.remove(item):
		return false
	if member.equipment.has(item.slot):
		inventory.add(member.equipment[item.slot])
	member.equipment[item.slot] = item
	return true


## How much `item` is worth to `member`, by the stats it changes: double for
## the stat the hero fights with, more for movement, little for SP.
static func kit_value(member: Character, item: Defs.ItemDef) -> float:
	var fights_with := "attack" if member.stat("attack") >= member.stat("magic") else "magic"
	var weights := {"hp": 0.5, "sp": 0.3, "defense": 1.0, "resistance": 1.0, "movement": 3.0}
	weights[fights_with] = 2.0
	var value := 0.0
	for stat: String in item.modifiers:
		value += item.modifiers[stat] * weights.get(stat, 0.0)
	return value


## Puts the best piece of the stores that `member` can use in each slot, when
## it is worth more than what is worn. A weapon is only changed for one with the
## same reach, so an archer stays an archer. Returns how many pieces changed.
func outfit(member: Character) -> int:
	var changed := 0
	for slot in Defs.EQUIPMENT_SLOTS:
		var worn: Defs.ItemDef = member.equipment.get(slot)
		var best: Defs.ItemDef = null
		var best_value := kit_value(member, worn) if worn != null else 0.0
		for item in inventory.items(slot):
			if not member.class_def.can_equip(item):
				continue
			if slot == "weapon" and (worn == null or not _same_reach(worn, item)):
				continue
			var value := kit_value(member, item)
			if value > best_value:
				best = item
				best_value = value
		if best != null and equip(member, best):
			changed += 1
	return changed


## Outfits the whole company in its line order, so those who take the field
## choose first. Returns how many pieces changed.
func outfit_company() -> int:
	var changed := 0
	for member in roster:
		changed += outfit(member)
	return changed


static func _same_reach(a: Defs.ItemDef, b: Defs.ItemDef) -> bool:
	return a.attack.min_range == b.attack.min_range and a.attack.max_range == b.attack.max_range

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


static func _enemy(spawn: MissionDef.Spawn, levels := 0) -> Unit:
	var unit := Unit.new(_stronger(spawn.character, levels), Unit.Team.ENEMY, spawn.cell)
	unit.behavior = spawn.behavior
	unit.is_leader = spawn.is_leader
	for phase in spawn.phases:
		unit.phases.append(Unit.Phase.new(_stronger(phase.character, levels), phase.announcement))
	return unit


## A copy of `character` some levels up or down, never below level 1 nor below
## the level it was promoted at.
static func _stronger(character: Character, levels: int) -> Character:
	var copy: Character = character.clone()
	var floor_level := maxi(copy.promoted_at, 1)
	copy.level = clampi(copy.level + levels, floor_level, Character.MAX_LEVEL)
	return copy


static func _scaled(amount: int, percent: int) -> int:
	@warning_ignore("integer_division")
	return amount * percent / 100


## Under permadeath, heroes who fell in `battle` leave the company for good,
## won or lost. What they carried is brought back to the stores.
func _bury(battle: Battle, report: Report) -> void:
	if not is_permadeath() or battle.winner() == Objective.UNDECIDED:
		return
	var fallen: Array[Character] = []
	var deployed := 0
	for unit in battle.units:
		if unit.team != Unit.Team.PLAYER:
			continue
		if not unit.is_alive():
			fallen.append(roster[deployed])
		deployed += 1
	for member in fallen:
		roster.erase(member)
		bonds.forget(member.name)
		for slot: String in member.equipment:
			inventory.add(member.equipment[slot])
		report.fallen.append(member.name)


## Judges a won battle on `mission` and keeps the medal if it beats the one
## the mission had. Fills in the medal of `report`.
func award_medal(mission: MissionDef, battle: Battle, report: Report) -> void:
	report.medal = Medals.rank(battle, mission.par)
	report.medal_note = Medals.describe(report.medal, battle, mission.par)
	report.better_medal = report.medal > medals.get(mission.id, Medals.NONE)
	if report.better_medal:
		medals[mission.id] = report.medal
