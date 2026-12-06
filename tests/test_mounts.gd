extends "res://tests/case.gd"
## Riders who can get down from their mounts, and flyers that ignore the ground.

const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const Field := preload("res://scripts/field.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY


static func mount_tables() -> Dictionary:
	var source := Fixtures.tables()
	var terrain: Dictionary = source["terrain"]
	terrain["."]["cost"]["mounted"] = 1
	terrain["f"]["cost"]["mounted"] = 3
	terrain["~"] = {"name": "Marsh", "color": "000000", "cost": {"foot": 2}}
	terrain["w"] = {"name": "Water", "color": "000000"}
	terrain["g"] = {"name": "Grass", "color": "000000", "cost": {"foot": 1, "mounted": 1}, "burns_into": "."}
	source["items"]["spear"] = Fixtures.weapon([1, 1], {"versus": {"mounted": 150}})
	source["items"]["sling"] = Fixtures.weapon([2, 3], {"versus": {"flying": 200}})
	source["classes"]["rider"] = Fixtures.unit_class({
		"mount": {"name": "Horse", "move_type": "mounted", "modifiers": {"movement": 2, "attack": 1}},
	})
	source["classes"]["pikeman"] = Fixtures.unit_class({}, "spear")
	source["classes"]["slinger"] = Fixtures.unit_class({}, "sling")
	source["classes"]["bird"] = Fixtures.unit_class({"move_type": "flying"})
	return source


var data := Fixtures.data(mount_tables())


func battle(rows: PackedStringArray, units: Array) -> Battle:
	return Fixtures.battle(rows, units, data)


func test_a_rider_starts_in_the_saddle() -> void:
	var fight := battle(["....."], [["rider", PLAYER, Vector2i(0, 0)]])
	var rider := fight.units[0]
	check(rider.mounted and rider.can_ride(), "mounted")
	equal(rider.move_type, "mounted", "moves as a rider")
	equal(rider.movement, 5, "two more steps")
	equal(rider.attack, 7, "and a heavier blow")
	check(not battle(["."], [["fighter", PLAYER, Vector2i(0, 0)]]).units[0].can_ride(), "a footman has no horse")


func test_riders_cannot_enter_a_marsh_until_they_dismount() -> void:
	var fight := battle([".~~.."], [["rider", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(4, 0)]])
	var rider := fight.units[0]
	equal(fight.destinations(rider), [Vector2i(0, 0)] as Array[Vector2i], "the horse will not go in")
	check(fight.switch_mount(rider), "gets down")
	check(not rider.mounted and rider.has_acted, "on foot, and the action is spent")
	equal(rider.movement, 3, "back to a walk")
	check(not fight.switch_mount(rider), "only once a turn")
	fight.end_turn()
	fight.end_turn()
	check(fight.destinations(rider).has(Vector2i(1, 0)), "now the marsh is open")
	check(fight.move(rider, Vector2i(1, 0)), "walks in")
	check(not fight.can_switch_mount(rider), "and cannot mount where the horse cannot stand")


func test_thick_woods_slow_a_horse() -> void:
	var fight := battle([".f...."], [["rider", PLAYER, Vector2i(0, 0)]])
	var rider := fight.units[0]
	check(not fight.destinations(rider).has(Vector2i(4, 0)), "the wood costs three")
	check(fight.destinations(rider).has(Vector2i(3, 0)), "but still passable")


func test_lances_hit_riders_hard() -> void:
	var fight := battle(["...", "..."], [
		["pikeman", PLAYER, Vector2i(0, 0)], ["rider", ENEMY, Vector2i(1, 0)], ["fighter", ENEMY, Vector2i(0, 1)],
	])
	var pike := fight.units[0]
	var at_rider := Actions.forecast(fight, pike, pike.attack_action(), pike.cell, Vector2i(1, 0))[0].damage
	var at_foot := Actions.forecast(fight, pike, pike.attack_action(), pike.cell, Vector2i(0, 1))[0].damage
	equal(at_foot, 4, "attack 6 against defense 2")
	equal(at_rider, 7, "half again against a rider")
	fight.units[1].mounted = false
	var dismounted := Actions.forecast(fight, pike, pike.attack_action(), pike.cell, Vector2i(1, 0))[0].damage
	equal(dismounted, 4, "not once he is down")


func test_flyers_cross_anything_at_one_point_a_cell() -> void:
	var fight := battle([".#w~f.."], [["bird", PLAYER, Vector2i(0, 0)]])
	var bird := fight.units[0]
	check(bird.is_flying(), "flying")
	var reach := fight.destinations(bird)
	for x in 4:
		check(reach.has(Vector2i(x, 0)), "reaches %d" % x)
	check(not reach.has(Vector2i(4, 0)), "but only three cells")


func test_flyers_take_no_cover_and_fear_arrows() -> void:
	var fight := battle(["f..f"], [
		["slinger", PLAYER, Vector2i(1, 0)], ["bird", ENEMY, Vector2i(3, 0)], ["fighter", ENEMY, Vector2i(0, 0)],
	])
	equal(fight.cover(fight.units[1], Vector2i(3, 0)), 0, "no cover for the bird")
	equal(fight.cover(fight.units[2], Vector2i(0, 0)), 2, "the forest covers a footman")
	var sling := fight.units[0]
	var at_bird := Actions.forecast(fight, sling, sling.attack_action(), Vector2i(1, 0), Vector2i(3, 0))[0].damage
	equal(at_bird, 10, "double power, no cover: 12 - 2")


func test_flyers_are_above_the_flames() -> void:
	var fight := battle(["gg.."], [["fighter", PLAYER, Vector2i(3, 0)], ["bird", ENEMY, Vector2i(0, 0)]])
	fight.field.ignite([Vector2i(0, 0)] as Array[Vector2i])
	fight.end_turn()
	equal(fight.units[1].hp, fight.units[1].max_hp, "unburnt")


func test_a_rider_facing_a_marsh_gets_down() -> void:
	var fight := battle(["..~~~.."], [["fighter", PLAYER, Vector2i(0, 0)], ["rider", ENEMY, Vector2i(6, 0)]])
	var rider := fight.units[1]
	fight.end_turn()
	EnemyAI.take_turn(fight)
	check(not rider.mounted, "dismounted to cross")
	fight.end_turn()
	fight.end_turn()
	EnemyAI.take_turn(fight)
	check(rider.cell.x < 6, "and wades in")


func test_a_rider_on_open_ground_stays_mounted_or_remounts() -> void:
	var fight := battle(["............"], [["fighter", PLAYER, Vector2i(0, 0)], ["rider", ENEMY, Vector2i(11, 0)]])
	var rider := fight.units[1]
	fight.end_turn()
	EnemyAI.take_turn(fight)
	check(rider.mounted, "no reason to get down")
	equal(rider.cell, Vector2i(6, 0), "gallops five cells")
	rider.mounted = false
	rider.cell = Vector2i(11, 0)
	fight.end_turn()
	fight.end_turn()
	EnemyAI.take_turn(fight)
	check(rider.mounted, "back in the saddle for the long ride")


func test_mounts_are_saved() -> void:
	var source := mount_tables()
	source["missions"] = {
		"one": {
			"name": "One", "briefing": "", "map": ["......"], "deployment": [[0, 0]],
			"enemies": [{"class": "rider", "at": [5, 0]}], "objective": {"type": "rout"},
		},
	}
	source["campaign"] = {"party": [{"name": "Ann", "class": "fighter"}], "missions": ["one"]}
	var own := Fixtures.data(source)
	var campaign := Campaign.new(own)
	var fight := campaign.create_battle()
	fight.units[1].mounted = false
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign, fight)))
	var loaded := SaveGame.new(own).decode(encoded)
	equal(loaded.errors.size(), 0, "loads")
	check(not loaded.battle.units[1].mounted, "still on foot")
	check(not encoded["battle"]["units"][0].has("mounted"), "footmen do not mention it")
	encoded["battle"]["units"][0]["mounted"] = true
	check(not SaveGame.new(own).decode(encoded).errors.is_empty(), "a footman cannot be mounted")


func test_a_rider_cannot_start_in_a_marsh() -> void:
	var source := mount_tables()
	source["missions"] = {
		"one": {
			"name": "One", "briefing": "", "map": ["....~"], "deployment": [[0, 0]],
			"enemies": [{"class": "rider", "at": [4, 0]}], "objective": {"type": "rout"},
		},
	}
	check(not GameData.new().load_tables(source), "the horse cannot stand there")


func test_the_shipped_riders_and_flyers() -> void:
	var shipped := GameData.new()
	shipped.load_directory()
	check(shipped.classes["paladin"].mount != null, "paladins ride")
	check(shipped.classes["lancer"].mount != null, "lancers ride")
	equal(shipped.classes["harpy"].move_type, "flying", "harpies fly")
	check(shipped.items["short_bow"].attack.effects[0].versus.has("flying"), "bows bring flyers down")
