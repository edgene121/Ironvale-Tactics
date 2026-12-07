extends RefCounted
## Reads and writes save files. A save holds the company and, when one was in
## progress, the battle. Loading checks everything against the current data, so
## a damaged or outdated file is refused with a reason instead of breaking the game.

const Battle := preload("res://scripts/battle.gd")
const Bonds := preload("res://scripts/bonds.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const Character := preload("res://scripts/character.gd")
const Field := preload("res://scripts/field.gd")
const Hall := preload("res://scripts/campaign/hall.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Inventory := preload("res://scripts/inventory.gd")
const MapObject := preload("res://scripts/map_object.gd")
const Medals := preload("res://scripts/campaign/medals.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const Reader := preload("res://scripts/data/data_reader.gd")
const ShareText := preload("res://scripts/share_text.gd")
const Unit := preload("res://scripts/unit.gd")

## Saves from version 1 onward load; fields added since then are optional.
## Version 3 records whose turn a saved battle stopped in, and the scripted
## events that have happened. Version 4 adds the state of the map's objects,
## the gold found in chests and what foes have carried off. Version 5 records
## the ending a finished campaign reached. Version 6 adds heroes' talents, and
## version 7 the choices made in camp conversations, and version 8 the hall
## of heroes.
const VERSION := 8
const AUTOSAVE := "auto"
const MANUAL_SLOTS: Array[String] = ["1", "2", "3"]
const DEFAULT_DIRECTORY := "user://saves"
## Shared saves start with this.
const PREFIX := "ironvale-save:"
const TEAMS: Array[String] = ["player", "enemy"]


## The result of loading. `campaign` is null when `errors` is not empty.
class Loaded:
	var campaign: Campaign
	## Null when the save was made between battles.
	var battle: Battle
	var saved_at := 0
	var errors: Array[String] = []


var data: GameData
var directory: String


func _init(game_data: GameData, save_directory := DEFAULT_DIRECTORY) -> void:
	data = game_data
	directory = save_directory


func path_for(slot: String) -> String:
	return directory.path_join("slot_%s.json" % slot)


func exists(slot: String) -> bool:
	return FileAccess.file_exists(path_for(slot))


## Mission battles can be saved while undecided, on either side's turn.
## Skirmishes are never saved.
static func can_save(battle: Battle) -> bool:
	return battle == null or (battle.mission_id != "" and not battle.is_over())


func write(slot: String, campaign: Campaign, battle: Battle = null) -> Error:
	if not can_save(battle):
		return ERR_UNAVAILABLE
	var made := DirAccess.make_dir_recursive_absolute(directory)
	if made != OK:
		return made
	# Written beside the target and moved into place, so a failure part-way
	# leaves any earlier save intact.
	var draft := path_for(slot) + ".tmp"
	var file := FileAccess.open(draft, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(encode(campaign, battle), "\t"))
	var failed := file.get_error()
	file.close()
	if failed != OK:
		return failed
	return DirAccess.rename_absolute(draft, path_for(slot))


func read(slot: String) -> Loaded:
	var problems: Array[String] = []
	var source: Variant = GameData.read_json(path_for(slot), problems)
	if not problems.is_empty():
		var failure := Loaded.new()
		failure.errors = problems
		return failure
	return decode(source)


## The most recently written slot, or "" when there are no saves.
func latest_slot() -> String:
	var newest := ""
	var newest_time := -1
	for slot: String in [AUTOSAVE] + MANUAL_SLOTS:
		if not exists(slot):
			continue
		var loaded := read(slot)
		if loaded.errors.is_empty() and loaded.saved_at > newest_time:
			newest = slot
			newest_time = loaded.saved_at
	return newest


func erase(slot: String) -> void:
	if exists(slot):
		DirAccess.remove_absolute(path_for(slot))


## Why the save in `slot` may not be copied or shared, or "" when it may: it
## must be readable, and an ironman campaign has only its autosave.
func why_not_share(slot: String) -> String:
	if not exists(slot):
		return "The slot is empty."
	var loaded := read(slot)
	if not loaded.errors.is_empty():
		return "The save is damaged."
	if loaded.campaign.is_ironman():
		return "An ironman campaign keeps only its autosave."
	return ""


## Copies the save in `from` to the manual slot `to`, replacing what is there.
func copy(from: String, to: String) -> Error:
	if not MANUAL_SLOTS.has(to) or from == to or why_not_share(from) != "":
		return ERR_UNAVAILABLE
	var made := DirAccess.make_dir_recursive_absolute(directory)
	if made != OK:
		return made
	return DirAccess.copy_absolute(path_for(from), path_for(to))


## The save in `slot` as one line of text, or "" when it may not be shared.
func export_text(slot: String) -> String:
	if why_not_share(slot) != "":
		return ""
	return ShareText.encode(PREFIX, GameData.read_json(path_for(slot), []))


## Writes the save in shared `text` to the manual slot `slot`. Returns what
## stopped it, or nothing when it was written.
func import_text(slot: String, text: String) -> Array[String]:
	var errors: Array[String] = []
	if not MANUAL_SLOTS.has(slot):
		errors.append("Shared saves go in a numbered slot.")
		return errors
	var source: Variant = ShareText.decode(text, PREFIX, "save", errors)
	if source == null:
		return errors
	var loaded := decode(source)
	if not loaded.errors.is_empty():
		errors.append_array(loaded.errors.slice(0, 6))
		return errors
	if loaded.campaign.is_ironman():
		errors.append("An ironman campaign cannot be shared.")
		return errors
	var made := DirAccess.make_dir_recursive_absolute(directory)
	var file := FileAccess.open(path_for(slot), FileAccess.WRITE) if made == OK else null
	if file == null:
		errors.append("The slot could not be written.")
		return errors
	file.store_string(JSON.stringify(source, "\t"))
	file.close()
	return errors


static func encode(campaign: Campaign, battle: Battle = null) -> Dictionary:
	var roster: Array = []
	for member in campaign.roster:
		roster.append(_encode_character(member))
	var result := {
		"version": VERSION,
		"saved_at": int(Time.get_unix_time_from_system() * 1000.0),
		"campaign": {
			"progress": campaign.progress,
			"route": campaign.taken,
			"gold": campaign.gold,
			"inventory": _encode_inventory(campaign.inventory),
			"roster": roster,
			"bonds": _encode_bonds(campaign.bonds),
			"trained": campaign.trained,
			"hired": campaign.hired,
			"mode": campaign.mode.id if campaign.mode != null else "",
			"ending": campaign.ending_id,
			"talks": campaign.talks,
			"hall": campaign.hall.records,
			"medals": campaign.medals,
		},
	}
	if battle != null:
		var units: Array = []
		for unit in battle.units:
			units.append(_encode_unit(unit, battle.units))
		result["battle"] = {
			"mission": battle.mission_id,
			"turn": battle.turn,
			"active": TEAMS[battle.active_team],
			"inventory": _encode_inventory(battle.inventory),
			"units": units,
			"bonds": _encode_bonds(battle.bonds),
			"events": battle.events.fired,
			"objects": battle.objects.map(func(object: MapObject) -> Dictionary: return object.state()),
			"found_gold": battle.found_gold,
		}
		result["battle"].merge(_encode_field(battle))
	return result


func decode(source: Variant) -> Loaded:
	var result := Loaded.new()
	var reader := Reader.new(source, "save", result.errors)
	var version := reader.integer("version")
	if version < 1 or version > VERSION:
		result.errors.append("save: made by an incompatible version of the game")
		return result
	result.saved_at = reader.integer("saved_at")
	var campaign := _decode_campaign(reader.child("campaign") as Reader)
	if not result.errors.is_empty():
		return result
	if reader.has("battle"):
		result.battle = _decode_battle(reader.child("battle") as Reader, campaign)
	reader.finish()
	if result.errors.is_empty():
		result.campaign = campaign
	else:
		result.battle = null
	return result


static func _encode_character(character: Character) -> Dictionary:
	var worn := {}
	for slot: String in character.equipment:
		worn[slot] = character.equipment[slot].id
	var result := {
		"name": character.name,
		"class": character.class_def.id,
		"level": character.level,
		"xp": character.xp,
		"equipment": worn,
	}
	if character.promoted_at > 0:
		result["promoted_at"] = character.promoted_at
	if not character.talents.is_empty():
		result["talents"] = character.talents
	if character.talent_points > 0:
		result["talent_points"] = character.talent_points
	return result


## The missions taken at each step. Saves from before the route had choices
## have none, and every step they passed had only one mission.
func _decode_route(reader: Reader, progress: int) -> Array[String]:
	var steps := data.route.steps
	var taken: Array[String] = []
	if not reader.has("route"):
		for i in progress:
			if steps[i].is_choice():
				reader.error("the route through step %d is missing" % (i + 1))
				break
			taken.append(steps[i].options[0].id)
		return taken
	taken = reader.strings("route")
	if taken.size() < progress or taken.size() > mini(progress + 1, steps.size()):
		reader.error("the route does not match the progress")
		return [] as Array[String]
	for i in taken.size():
		if not steps[i].has(taken[i]):
			reader.error("'%s' is not a mission of step %d" % [taken[i], i + 1])
	return taken


static func _encode_bonds(bonds: Bonds) -> Array:
	var result: Array = []
	for pair in bonds.pairs():
		result.append({"pair": [pair.first, pair.second], "points": pair.points, "heard": pair.heard})
	return result


## Bonds are optional, as saves from before they existed have none.
func _decode_bonds(reader: Reader, roster: Array[Character]) -> Bonds:
	var bonds := Bonds.new(data.bond_rules)
	var names: Array[String] = []
	for member in roster:
		names.append(member.name)
	var most := data.bond_rules.most_points() if data.bond_rules != null else 0
	for entry: Reader in reader.children("bonds", []):
		var pair := entry.strings("pair")
		var earned := _bounded(entry, "points", 0, most)
		var rank := data.bond_rules.rank_for(earned) if data.bond_rules != null else 0
		var heard := _bounded(entry, "heard", 0, rank)
		entry.finish()
		if pair.size() != 2 or pair[0] == pair[1] or not names.has(pair[0]) or not names.has(pair[1]):
			entry.error("a bond must join two heroes of the company")
		elif bonds.pair(pair[0], pair[1]) != null:
			entry.error("the bond of %s and %s is listed twice" % [pair[0], pair[1]])
		else:
			bonds.restore(pair[0], pair[1], earned, heard)
	return bonds


static func _encode_inventory(inventory: Inventory) -> Dictionary:
	var result := {}
	for item in inventory.items():
		result[item.id] = inventory.count(item)
	return result


## The ground as fighting has left it: burnt and broken cells, cracks, fires.
static func _encode_field(battle: Battle) -> Dictionary:
	var fires: Array = []
	for cell: Vector2i in battle.field.fires:
		fires.append({"at": [cell.x, cell.y], "rounds": battle.field.fires[cell]})
	var wear: Array = []
	var record := battle.grid.wear_record()
	for cell: Vector2i in record:
		wear.append({"at": [cell.x, cell.y], "damage": record[cell]})
	return {"map": Array(battle.grid.rows()), "fires": fires, "wear": wear}


## Every part is optional, as saves from before the weather have none.
func _decode_field(reader: Reader, battle: Battle) -> void:
	var grid := battle.grid
	var rows := reader.strings("map", Array(grid.rows()))
	if rows.size() != grid.height or rows.any(func(row: String) -> bool: return row.length() != grid.width):
		reader.error("the saved map is not the mission's size")
		return
	for y in grid.height:
		for x in grid.width:
			var symbol := rows[y][x]
			if not data.terrain.has(symbol):
				reader.error("unknown terrain '%s' in the saved map" % symbol)
				return
			if symbol != grid.terrain_at(Vector2i(x, y)).symbol:
				grid.set_terrain(Vector2i(x, y), symbol)
	for entry: Reader in reader.children("wear", []):
		var cell := entry.cell("at")
		var damage := entry.integer("damage")
		if not grid.is_structure(cell) or damage < 1 or damage >= grid.structure_left(cell):
			entry.error("no structure there could have taken %d damage" % damage)
		else:
			grid.wear(cell, damage)
		entry.finish()
	for entry: Reader in reader.children("fires", []):
		var cell := entry.cell("at")
		var rounds := _bounded(entry, "rounds", 1, Field.BURN_ROUNDS + 1)
		if not grid.contains(cell) or not grid.terrain_at(cell).flammable:
			entry.error("nothing at %s can burn" % cell)
		else:
			battle.field.fires[cell] = rounds
		entry.finish()


## `everyone` is the battle's units, which summoned units point into.
static func _encode_unit(unit: Unit, everyone: Array[Unit]) -> Dictionary:
	var conditions: Array = []
	for condition in unit.conditions:
		conditions.append({"status": condition.status.id, "turns": condition.turns, "fresh": condition.fresh})
	var result := {
		"character": _encode_character(unit.character),
		"team": TEAMS[unit.team],
		"at": [unit.cell.x, unit.cell.y],
		"hp": unit.hp,
		"sp": unit.sp,
		"conditions": conditions,
		"acted": unit.has_acted,
		"behavior": unit.behavior,
		"alerted": unit.alerted,
		"leader": unit.is_leader,
	}
	if unit.has_moved:
		result["moved_from"] = [unit.move_origin.x, unit.move_origin.y]
	if not unit.phases.is_empty():
		var forms: Array = []
		for phase in unit.phases:
			forms.append({"character": _encode_character(phase.character), "announce": phase.announcement})
		result["phases"] = forms
	if unit.can_ride():
		result["mounted"] = unit.mounted
	if unit.summoner != null:
		result["summoner"] = everyone.find(unit.summoner)
	if not unit.loot.is_empty() or unit.loot_gold > 0:
		result["loot"] = _encode_inventory(Inventory.new(unit.loot))
		result["loot_gold"] = unit.loot_gold
	return result


func _decode_campaign(reader: Reader) -> Campaign:
	var campaign := Campaign.new(data)
	var mode_id := reader.text("mode", GameData.DEFAULT_DIFFICULTY)
	if data.difficulties.has(mode_id):
		campaign.mode = data.difficulties[mode_id]
	elif not data.difficulties.is_empty() or mode_id not in ["", GameData.DEFAULT_DIFFICULTY]:
		reader.error("unknown difficulty '%s'" % mode_id)
	campaign.progress = _bounded(reader, "progress", 0, data.route.steps.size())
	campaign.taken = _decode_route(reader, campaign.progress)
	campaign.gold = _bounded(reader, "gold", 0, 1_000_000_000)
	campaign.inventory = Inventory.new(MissionDef.read_stock(reader, "inventory", data.items))
	campaign.roster.clear()
	var names := {}
	for entry: Reader in reader.children("roster"):
		var member := _decode_character(entry)
		entry.finish()
		if member == null:
			continue
		if names.has(member.name):
			entry.error("two heroes are called '%s'" % member.name)
		names[member.name] = true
		campaign.roster.append(member)
	if campaign.roster.is_empty():
		reader.error("the company is empty")
	campaign.bonds = _decode_bonds(reader, campaign.roster)
	campaign.trained = reader.strings("trained", [])
	for hero_name in campaign.trained:
		if not names.has(hero_name):
			reader.error("'%s' trained but is not in the company" % hero_name)
	campaign.hired = reader.strings("hired", [])
	for hire_name in campaign.hired:
		if data.camp_rules == null or data.camp_rules.mercenary(hire_name) == null:
			reader.error("nobody called '%s' is for hire" % hire_name)
	_decode_talks(reader, campaign)
	_decode_hall(reader, campaign)
	_decode_ending(reader, campaign)
	_decode_medals(reader, campaign)
	reader.finish()
	return campaign


## The hall may name heroes lost for good, so any name is accepted, but every
## figure must be a count. Saves from before version 8 start with an empty hall.
func _decode_hall(reader: Reader, campaign: Campaign) -> void:
	var halls := reader.child("hall", {}) as Reader
	for hero in halls.keys():
		var figures := halls.child(hero) as Reader
		var saved := {}
		for stat_name in Hall.STATS:
			saved[stat_name] = _bounded(figures, stat_name, 0, 100_000_000) if figures.has(stat_name) else 0
		figures.finish()
		campaign.hall.restore(hero, saved)
	halls.finish()


## Each conversation heard is replayed with the choices saved, which must
## take it to its end. Saves from before version 7 have none.
func _decode_talks(reader: Reader, campaign: Campaign) -> void:
	var heard := reader.child("talks", {}) as Reader
	for talk_id in heard.keys():
		var choices: Array[int] = []
		for value: Variant in heard.list(talk_id):
			choices.append(int(value) if value is float or value is int else -1)
		var known := data.dialogue != null and data.dialogue.conversations.has(talk_id)
		if not known:
			heard.error("'%s' is not a conversation of the game" % talk_id)
			continue
		campaign.talks[talk_id] = choices
		if campaign.hearing_of(talk_id) == null:
			heard.error("the choices saved for '%s' do not fit it" % talk_id)
			campaign.talks.erase(talk_id)
	heard.finish()


## Saves from before version 5 finished the campaign without an ending, which
## is then worked out from the company as it stands.
func _decode_ending(reader: Reader, campaign: Campaign) -> void:
	campaign.ending_id = reader.text("ending", "")
	if campaign.ending_id != "" and (not campaign.is_complete() or data.route.ending(campaign.ending_id) == null):
		reader.error("'%s' is not an ending this campaign could have reached" % campaign.ending_id)
		campaign.ending_id = ""
	if campaign.is_complete() and campaign.ending_id == "":
		var reached := data.route.ending_for(campaign)
		campaign.ending_id = reached.id if reached != null else ""


## Null when the entry is too broken to build a character from.
func _decode_character(reader: Reader) -> Character:
	var errors_before := reader.error_count()
	var character := MissionDef.read_identity(reader, data.classes)
	character.xp = _bounded(reader, "xp", 0, Character.XP_PER_LEVEL - 1)
	if character.level > Character.MAX_LEVEL:
		reader.error("'level' is above the maximum")
	if character.class_def != null:
		character.equipment = character.class_def.read_equipment(reader.child("equipment") as Reader, data.items)
		if not character.equipment.has("weapon"):
			reader.error("'%s' has no weapon" % character.name)
		_decode_talents(reader, character)
	return character if reader.error_count() == errors_before else null


## Talents are relearned in the order saved, each from points given back for
## the purpose, so a talent out of order or of another class is refused.
## Saves from before version 6 have none.
func _decode_talents(reader: Reader, character: Character) -> void:
	var learned := reader.strings("talents", [])
	var spare := _bounded(reader, "talent_points", 0, 1_000_000) if reader.has("talent_points") else 0
	for talent_id in learned:
		var tree := character.talent_tree()
		var talent: RefCounted = tree.talent(talent_id) if tree != null else null
		character.talent_points = talent.cost if talent != null else 0
		if not character.learn_talent(talent_id):
			reader.error("%s cannot have learned '%s'" % [character.name, talent_id])
	character.talent_points = spare


func _decode_battle(reader: Reader, campaign: Campaign) -> Battle:
	var mission := campaign.current_mission()
	if mission == null or reader.text("mission") != mission.id:
		reader.error("the battle does not match the campaign's progress")
		return null
	var battle := Campaign.build_battle(
		data, mission, [] as Array[Character], campaign.flags(), campaign.enemy_level(mission)
	)
	battle.units.clear()
	battle.turn = _bounded(reader, "turn", 1, 1_000_000)
	# Older saves were only made on the player's turn.
	battle.active_team = maxi(TEAMS.find(reader.choice("active", TEAMS, "player")), 0) as Unit.Team
	battle.waves.assign(battle.waves.filter(
		func(wave: Battle.Wave) -> bool: return wave.turn > battle.turn
	))
	battle.inventory = Inventory.new(MissionDef.read_stock(reader, "inventory", data.items))
	battle.bonds = _decode_bonds(reader, campaign.roster)
	_decode_field(reader, battle)
	for event_id in battle.events.restore(reader.strings("events", [])):
		reader.error("'%s' is not an event of this mission, or is listed twice" % event_id)
	var goal: Variant = battle.events.current_objective()
	if goal != null:
		battle.objective = goal
	_decode_objects(reader, battle)
	var heroes: Array[String] = []
	var summoners := {}
	for entry: Reader in reader.children("units"):
		var unit := _decode_unit(entry, battle, summoners)
		if unit == null:
			continue
		battle.units.append(unit)
		if unit.team == Unit.Team.PLAYER:
			heroes.append(unit.name)
	for unit: Unit in summoners:
		var index: int = summoners[unit]
		if index < 0 or index >= battle.units.size() or battle.units[index] == unit:
			reader.error("%s was summoned by nobody in the battle" % unit.name)
		else:
			unit.summoner = battle.units[index]
	# Rewards are handed back to the company by position.
	var expected: Array[String] = []
	for i in mini(campaign.roster.size(), mission.deployment.size()):
		expected.append(campaign.roster[i].name)
	if heroes != expected:
		reader.error("the heroes in the battle are not the company's")
	reader.finish()
	return battle


## Null when the entry is broken. Reads in the order units were saved.
## Units that were summoned are entered in `summoners` with the index of
## their summoner, to be linked once every unit is read.
func _decode_unit(reader: Reader, battle: Battle, summoners: Dictionary) -> Unit:
	var errors_before := reader.error_count()
	var identity := reader.child("character") as Reader
	var character := _decode_character(identity)
	identity.finish()
	if character == null:
		return null
	var team := TEAMS.find(reader.choice("team", TEAMS)) as Unit.Team
	var unit := Unit.new(character, maxi(team, 0) as Unit.Team, reader.cell("at"))
	unit.mounted = reader.boolean("mounted", unit.mounted)
	if unit.mounted and not unit.can_ride():
		reader.error("%s has no mount to ride" % unit.name)
	for entry: Reader in reader.children("conditions"):
		var status_id := entry.choice("status", data.statuses.keys())
		var turns := _bounded(entry, "turns", 1, 1000)
		var fresh := entry.boolean("fresh")
		entry.finish()
		if data.statuses.has(status_id):
			unit.conditions.append(Unit.Condition.new(data.statuses[status_id], turns, fresh))
	unit.hp = _bounded(reader, "hp", 0, unit.max_hp)
	unit.sp = _bounded(reader, "sp", 0, unit.max_sp)
	unit.has_acted = reader.boolean("acted")
	unit.behavior = reader.choice("behavior", MissionDef.BEHAVIORS)
	unit.alerted = reader.boolean("alerted")
	unit.is_leader = reader.boolean("leader")
	if reader.has("moved_from"):
		unit.has_moved = true
		unit.move_origin = reader.cell("moved_from")
	for entry: Reader in reader.children("phases", []):
		var form := entry.child("character") as Reader
		var later := _decode_character(form)
		form.finish()
		if later != null:
			unit.phases.append(Unit.Phase.new(later, entry.text("announce")))
		entry.finish()
	if reader.has("summoner"):
		summoners[unit] = reader.integer("summoner")
	unit.loot = MissionDef.read_stock(reader, "loot", data.items) if reader.has("loot") else {}
	unit.loot_gold = _bounded(reader, "loot_gold", 0, 1_000_000) if reader.has("loot_gold") else 0
	reader.finish()
	if not battle.grid.is_passable(unit.cell, unit.move_type):
		reader.error("%s stands where nobody can" % unit.name)
	elif unit.is_alive() and battle.unit_at(unit.cell) != null:
		reader.error("two units stand at %s" % unit.cell)
	return unit if reader.error_count() == errors_before else null


## Saves from before version 4 have no objects: those of the mission are
## then as they started. The ground they changed is restored with the map.
func _decode_objects(reader: Reader, battle: Battle) -> void:
	battle.found_gold = _bounded(reader, "found_gold", 0, 1_000_000) if reader.has("found_gold") else 0
	if not reader.has("objects"):
		return
	var entries := reader.children("objects")
	if entries.size() != battle.objects.size():
		reader.error("the saved objects are not the mission's")
		return
	for i in entries.size():
		battle.objects[i].restore(entries[i], battle.objects[i].copy())


static func _bounded(reader: Reader, key: String, low: int, high: int) -> int:
	var value := reader.integer(key)
	if value < low or value > high:
		reader.error("'%s' must be between %d and %d, not %d" % [key, low, high, value])
	return clampi(value, low, high)


## Medals may only be held for missions the campaign has won. Saves from
## before medals have none.
func _decode_medals(reader: Reader, campaign: Campaign) -> void:
	var held := reader.child("medals", {}) as Reader
	for mission_id in held.keys():
		var medal := _bounded(held, mission_id, Medals.BRONZE, Medals.GOLD)
		if not campaign.taken.slice(0, campaign.progress).has(mission_id):
			held.error("a medal for '%s', which has not been won" % mission_id)
			continue
		campaign.medals[mission_id] = medal
	held.finish()
