extends "res://tests/case.gd"

const Campaign := preload("res://scripts/campaign/campaign.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")

const Bonds := preload("res://tests/test_bonds.gd")
const Items := preload("res://tests/test_items.gd")
const Promotion := preload("res://tests/test_promotion.gd")

## Kept apart from real saves, and emptied after every test.
const DIRECTORY := "user://test_saves"

var data: GameData = Items.shop_data()
var store := SaveGame.new(data, DIRECTORY)


func clean_up() -> void:
	if not DirAccess.dir_exists_absolute(DIRECTORY):
		return
	for file in DirAccess.get_files_at(DIRECTORY):
		DirAccess.remove_absolute(DIRECTORY.path_join(file))
	DirAccess.remove_absolute(DIRECTORY)


## A campaign with some history and a battle part-way through a turn.
func mid_battle() -> Array:
	var campaign := Campaign.new(data)
	campaign.gold = 77
	campaign.roster[0].xp = 33
	campaign.inventory.add(data.items["mail"])
	campaign.equip(campaign.roster[0], data.items["mail"])
	var battle := campaign.create_battle()
	var ann := battle.units[0]
	battle.units[1].hp = 3
	battle.units[1].sp = 4
	battle.units[2].add_condition(data.statuses["poison"], 2, false)
	battle.units[2].alerted = true
	battle.move(ann, Vector2i(2, 0))
	return [campaign, battle]


func test_a_battle_survives_the_round_trip() -> void:
	var state := mid_battle()
	equal(store.write("1", state[0], state[1]), OK, "written")
	var loaded := store.read("1")
	equal(loaded.errors, [] as Array[String], "reads back cleanly")
	equal(loaded.campaign.gold, 77, "gold")
	equal(loaded.campaign.roster[0].xp, 33, "experience")
	equal(loaded.campaign.roster[0].equipment["armor"].id, "mail", "equipment")
	equal(loaded.campaign.inventory.count(data.items["tonic"]), 1, "stores")
	var ann := loaded.battle.units[0]
	equal(ann.cell, Vector2i(2, 0), "position")
	check(loaded.battle.undo_move(ann), "the move can still be taken back")
	equal(ann.cell, Vector2i.ZERO, "to where it started")
	equal(loaded.battle.units[1].hp, 3, "health")
	equal(loaded.battle.units[1].sp, 4, "skill points")
	var foe := loaded.battle.units[2]
	equal(foe.condition_of("poison").turns, 2, "statuses")
	check(foe.alerted, "alertness")


func test_a_loaded_battle_plays_on_to_victory() -> void:
	var state := mid_battle()
	store.write("1", state[0], state[1])
	var loaded := store.read("1")
	loaded.battle.units[2].take_damage(100)
	check(loaded.campaign.finish(loaded.battle).victory, "wins")
	equal(loaded.campaign.progress, 1, "progress")
	equal(loaded.campaign.roster.size(), 2, "the company is intact")


func test_removed_equipment_stays_removed() -> void:
	var source := Fixtures.tables()
	source["items"]["cap"] = {"name": "Cap", "description": "", "slot": "armor", "type": "any"}
	source["classes"]["fighter"]["armour"] = ["any"]
	source["classes"]["fighter"]["equipment"] = {"weapon": "blade", "armor": "cap"}
	source["missions"] = {}
	source["campaign"] = {"party": [{"name": "Ann", "class": "fighter"}], "missions": []}
	var own := Fixtures.data(source)
	var campaign := Campaign.new(own)
	check(campaign.unequip(campaign.roster[0], "armor"), "taken off")
	var loaded := SaveGame.new(own).decode(JSON.parse_string(JSON.stringify(SaveGame.encode(campaign))))
	check(not loaded.campaign.roster[0].equipment.has("armor"), "class kit is not restored")


func test_reinforcements_are_remembered() -> void:
	var source := Fixtures.tables()
	source["missions"] = {
		"waves": {
			"name": "Waves", "briefing": "", "map": ["......"], "deployment": [[0, 0]],
			"enemies": [{"class": "fighter", "at": [5, 0]}],
			"reinforcements": [
				{"turn": 2, "enemies": [{"class": "fighter", "at": [4, 0]}]},
				{"turn": 5, "enemies": [{"class": "fighter", "at": [3, 0]}]},
			],
			"objective": {"type": "rout"},
		}
	}
	source["campaign"] = {"party": [{"name": "Ann", "class": "fighter"}], "missions": ["waves"]}
	var own := Fixtures.data(source)
	var campaign := Campaign.new(own)
	var battle := campaign.create_battle()
	battle.end_turn()
	battle.end_turn()
	var loaded := SaveGame.new(own).decode(JSON.parse_string(JSON.stringify(SaveGame.encode(campaign, battle))))
	equal(loaded.battle.units.size(), 3, "the arrived wave is on the field")
	equal(loaded.battle.waves.size(), 1, "only the later wave is pending")


func test_saving_between_battles() -> void:
	equal(store.write("2", Campaign.new(data)), OK, "written")
	var loaded := store.read("2")
	check(loaded.errors.is_empty() and loaded.battle == null, "no battle")


func test_a_battle_saved_in_the_enemy_turn_resumes_there() -> void:
	var state := mid_battle()
	state[1].end_turn()
	var foe: Unit = state[1].units[2]
	foe.has_acted = true
	equal(store.write("1", state[0], state[1]), OK, "written")
	var loaded := store.read("1")
	equal(loaded.errors, [] as Array[String], "reads back cleanly")
	equal(loaded.battle.active_team, Unit.Team.ENEMY, "still the enemy's turn")
	check(loaded.battle.units[2].has_acted, "who has acted is kept")


func test_saves_without_a_turn_side_resume_on_the_player_turn() -> void:
	var state := mid_battle()
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(state[0], state[1])))
	encoded["version"] = 2
	encoded["battle"].erase("active")
	var loaded := store.decode(encoded)
	equal(loaded.errors, [] as Array[String], "a version 2 save loads")
	equal(loaded.battle.active_team, Unit.Team.PLAYER, "on the player's turn")


func test_a_decided_battle_is_not_saved() -> void:
	var state := mid_battle()
	for unit: Unit in state[1].living(Unit.Team.ENEMY):
		unit.hp = 0
	equal(store.write("1", state[0], state[1]), ERR_UNAVAILABLE, "refused")
	check(not store.exists("1"), "nothing written")


func test_overwriting_and_finding_the_latest_save() -> void:
	equal(store.latest_slot(), "", "nothing yet")
	var campaign := Campaign.new(data)
	store.write("3", campaign)
	OS.delay_msec(5)
	store.write("1", campaign)
	equal(store.latest_slot(), "1", "newest wins")
	OS.delay_msec(5)
	campaign.gold = 5
	equal(store.write("3", campaign), OK, "overwrites")
	equal(store.latest_slot(), "3", "now newest")
	equal(store.read("3").campaign.gold, 5, "new contents")
	store.erase("3")
	check(not store.exists("3"), "erased")


func test_damaged_files_are_refused() -> void:
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var file := FileAccess.open(store.path_for("1"), FileAccess.WRITE)
	file.store_string("{\"version\": 1, \"camp")
	file.close()
	var loaded := store.read("1")
	check(loaded.campaign == null and not loaded.errors.is_empty(), "truncated file")
	check(not store.read("2").errors.is_empty(), "missing file")
	check(not store.decode([1, 2]).errors.is_empty(), "not an object")


func test_tampered_values_are_refused() -> void:
	var state := mid_battle()
	var good: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.encode(state[0], state[1])))
	equal(store.decode(good).errors.size(), 0, "the original is fine")
	var cases := {
		"incompatible version": func(save: Dictionary) -> void: save["version"] = 99,
		"'class' must be one of": func(save: Dictionary) -> void: save["campaign"]["roster"][0]["class"] = "dragon",
		"'gold' must be between": func(save: Dictionary) -> void: save["campaign"]["gold"] = -4,
		"unknown key 'crown'": func(save: Dictionary) -> void: save["campaign"]["inventory"]["crown"] = 1,
		"'hp' must be between": func(save: Dictionary) -> void: save["battle"]["units"][0]["hp"] = 999,
		"two units stand at": func(save: Dictionary) -> void: save["battle"]["units"][1]["at"] = [2, 0],
		"stands where nobody can": func(save: Dictionary) -> void: save["battle"]["units"][1]["at"] = [60, 0],
		"does not match": func(save: Dictionary) -> void: save["battle"]["mission"] = "elsewhere",
		"are not the company's": func(save: Dictionary) -> void: save["battle"]["units"].remove_at(1),
	}
	for expected: String in cases:
		var bad := good.duplicate(true)
		cases[expected].call(bad)
		var loaded := store.decode(bad)
		check(loaded.campaign == null and "\n".join(loaded.errors).contains(expected), "refuses: " + expected)


## Ann can be promoted, and she and Bo have bond rules to grow under.
static func growing_data() -> GameData:
	var source := Promotion.promotion_data_source()
	source["bonds"] = Bonds.bond_table()
	source["missions"] = {
		"one": {
			"name": "One", "briefing": "", "map": ["......"], "deployment": [[0, 0], [1, 0]],
			"enemies": [{"class": "fighter", "at": [5, 0]}], "objective": {"type": "rout"},
		},
	}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter", "level": 6}, {"name": "Bo", "class": "caster"}],
		"missions": ["one"],
	}
	return Fixtures.data(source)


func test_promotions_and_bonds_survive_the_round_trip() -> void:
	var own := growing_data()
	var campaign := Campaign.new(own)
	check(campaign.promote(campaign.roster[0], own.classes["champion"]), "promoted")
	campaign.roster[0].level = 7
	campaign.bonds.add("Ann", "Bo", 12)
	campaign.bonds.hear(campaign.roster[0], campaign.roster[1])
	var battle := campaign.create_battle()
	battle.bonds.add("Ann", "Bo", 3)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign, battle)))
	var loaded := SaveGame.new(own).decode(saved)
	equal(loaded.errors, [] as Array[String], "reads back cleanly")
	var ann := loaded.campaign.roster[0]
	equal(ann.class_def.id, "champion", "advanced class")
	equal(ann.promoted_at, 6, "level of promotion")
	equal(ann.stat("hp"), campaign.roster[0].stat("hp"), "same stats")
	equal(loaded.campaign.bonds.points("Ann", "Bo"), 10, "bond points, capped at the top rank")
	equal(loaded.campaign.bonds.pair("Ann", "Bo").heard, 1, "talks heard")
	equal(loaded.battle.bonds.points("Ann", "Bo"), 10, "the battle's own bonds")


func test_saves_from_before_bonds_and_promotions_still_load() -> void:
	var own := growing_data()
	var old := {
		"version": 1, "saved_at": 5,
		"campaign": {
			"progress": 0, "gold": 3, "inventory": {},
			"roster": [
				{"name": "Ann", "class": "fighter", "level": 6, "xp": 0, "equipment": {"weapon": "blade"}},
				{"name": "Bo", "class": "caster", "level": 1, "xp": 0, "equipment": {"weapon": "blade"}},
			],
		},
	}
	var loaded := SaveGame.new(own).decode(old)
	equal(loaded.errors, [] as Array[String], "accepted")
	check(loaded.campaign.roster[0].can_promote(), "may now choose a promotion")
	equal(loaded.campaign.bonds.pairs().size(), 0, "no bonds yet")
	check(loaded.campaign.bonds.rules != null, "but they can grow")


func test_tampered_promotions_and_bonds_are_refused() -> void:
	var own := growing_data()
	var campaign := Campaign.new(own)
	campaign.promote(campaign.roster[0], own.classes["champion"])
	campaign.bonds.add("Ann", "Bo", 6)
	var good: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign)))
	var reader := SaveGame.new(own)
	equal(reader.decode(good).errors.size(), 0, "the original is fine")
	var cases := {
		"'promoted_at' must be between": func(save: Dictionary) -> void:
			save["campaign"]["roster"][0]["promoted_at"] = 2,
		"unknown field 'promoted_at'": func(save: Dictionary) -> void:
			save["campaign"]["roster"][1]["promoted_at"] = 6,
		"must join two heroes": func(save: Dictionary) -> void:
			save["campaign"]["bonds"][0]["pair"] = ["Ann", "Zed"],
		"listed twice": func(save: Dictionary) -> void:
			save["campaign"]["bonds"].append(save["campaign"]["bonds"][0].duplicate(true)),
		"'heard' must be between": func(save: Dictionary) -> void:
			save["campaign"]["bonds"][0]["heard"] = 2,
	}
	for expected: String in cases:
		var bad := good.duplicate(true)
		cases[expected].call(bad)
		var loaded := reader.decode(bad)
		check(loaded.campaign == null and "\n".join(loaded.errors).contains(expected), "refuses: " + expected)


func test_skirmish_battles_are_not_saved() -> void:
	var state := mid_battle()
	state[1].mission_id = ""
	check(not SaveGame.can_save(state[1]), "refused")


func test_a_save_is_copied_to_another_slot() -> void:
	var state := mid_battle()
	store.write("auto", state[0], state[1])
	equal(store.copy("auto", "2"), OK, "copied")
	var copy := store.read("2")
	check(copy.errors.is_empty() and copy.battle != null, "a whole save, battle and all")
	equal(copy.campaign.gold, 77, "the same campaign")
	equal(store.copy("2", "auto"), ERR_UNAVAILABLE, "the autosave belongs to the game")
	equal(store.copy("2", "2"), ERR_UNAVAILABLE, "not onto itself")
	equal(store.copy("3", "1"), ERR_UNAVAILABLE, "nothing to copy")
	equal(store.why_not_share("3"), "The slot is empty.", "and says so")


func test_a_save_is_shared_as_text_and_pasted_back() -> void:
	var state := mid_battle()
	store.write("1", state[0], state[1])
	var text := store.export_text("1")
	check(text.begins_with(SaveGame.PREFIX), "one line of text")
	equal(store.import_text("3", text), [] as Array[String], "pasted")
	var pasted := store.read("3")
	equal(pasted.campaign.roster[0].xp, 33, "the same company")
	equal(pasted.battle.units[1].hp, 3, "and battle")
	equal(store.import_text("auto", text), ["Shared saves go in a numbered slot."] as Array[String], "not into the autosave")
	check(store.import_text("2", "ironvale-map:e30=")[0].contains("not a shared Ironvale save"), "a map is not a save")
	check(store.import_text("2", SaveGame.PREFIX + "%%%")[0].contains("damaged"), "nor is noise")
	var broken := Marshalls.utf8_to_base64(JSON.stringify({"version": 1, "saved_at": 0, "campaign": {}}))
	check(not store.import_text("2", SaveGame.PREFIX + broken).is_empty(), "a save that does not read is refused")
	check(not store.exists("2"), "and nothing is written")


func test_an_ironman_save_stays_where_it_is() -> void:
	var Modes := preload("res://tests/test_modes.gd")
	var modes: GameData = Fixtures.data(Modes.mode_tables())
	var ironman_store := SaveGame.new(modes, DIRECTORY)
	ironman_store.write("auto", Campaign.new(modes, modes.difficulties["ironman"]))
	equal(ironman_store.why_not_share("auto"), "An ironman campaign keeps only its autosave.", "refused")
	equal(ironman_store.copy("auto", "1"), ERR_UNAVAILABLE, "not copied")
	equal(ironman_store.export_text("auto"), "", "not shared")
	var Sharing := preload("res://scripts/share_text.gd")
	var forged := Sharing.encode(SaveGame.PREFIX, SaveGame.encode(Campaign.new(modes, modes.difficulties["ironman"])))
	equal(ironman_store.import_text("1", forged), ["An ironman campaign cannot be shared."] as Array[String], "nor pasted")
