extends "res://tests/case.gd"
## Talent trees of the advanced classes: reading them, earning and spending
## points, what talents change, unlearning at camp, and saving.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const Character := preload("res://scripts/character.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")


## A fighter who becomes a "champion" with a six-talent tree: two roots, a
## talent on each, a skill needing both roots and a capstone.
static func talent_tables() -> Dictionary:
	var source := Fixtures.tables()
	source["classes"]["champion"] = {
		"name": "Champion", "glyph": "Ch", "description": "", "advances_from": "fighter",
		"bonus": {"hp": 2}, "skills": {}, "weapons": ["any"],
	}
	source["talents"] = {
		"points": {"victory": 1, "level": 2},
		"reset_gold": 50,
		"trees": {"champion": [
			{"id": "brawn", "name": "Brawn", "modifiers": {"attack": 1}},
			{"id": "hide", "name": "Hide", "modifiers": {"defense": 1}},
			{"id": "might", "name": "Might", "cost": 2, "requires": ["brawn"], "modifiers": {"attack": 2}},
			{"id": "wall", "name": "Wall", "cost": 2, "requires": ["hide"], "modifiers": {"hp": 5, "defense": 1}},
			{"id": "bolt", "name": "Bolt", "cost": 2, "requires": ["brawn", "hide"], "skill": "bolt"},
			{"id": "titan", "name": "Titan", "cost": 3, "requires": ["might", "wall"], "modifiers": {"attack": 3}},
		]},
	}
	source["missions"] = {
		"arena": {
			"name": "Arena", "briefing": "", "map": ["......"], "deployment": [[0, 0], [1, 0]],
			"enemies": [{"class": "fighter", "at": [5, 0]}], "objective": {"type": "rout"},
		},
		"arena2": {
			"name": "Arena", "briefing": "", "map": ["......"], "deployment": [[0, 0], [1, 0]],
			"enemies": [{"class": "fighter", "at": [5, 0]}], "objective": {"type": "rout"},
		},
	}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "champion", "level": 6}, {"name": "Bo", "class": "fighter"}],
		"missions": ["arena", "arena2"],
	}
	return source


var data := Fixtures.data(talent_tables())


func ann(campaign: Campaign) -> Character:
	return campaign.roster[0]


func test_trees_are_read_in_tiers() -> void:
	var tree: Variant = data.talent_rules.trees["champion"]
	equal(tree.talents.size(), 6, "six talents")
	check(data.classes["champion"].talents == tree, "linked to the class")
	check(data.classes["fighter"].talents == null, "starting classes have none")
	var tiers: Array = tree.tiers().map(func(tier: Array) -> int: return tier.size())
	equal(tiers, [2, 3, 1], "two roots, three that need them, one at the top")
	equal(tree.total_cost(), 11, "the whole tree costs eleven points")
	check(tree.talent("bolt").skill == data.skills["bolt"], "a talent can teach a skill")


func test_talents_are_bought_in_order_with_points() -> void:
	var hero: Character = ann(Campaign.new(data))
	equal(hero.why_not_learn("brawn"), "Needs 1 points", "no points yet")
	hero.talent_points = 4
	equal(hero.why_not_learn("might"), "Needs Brawn first", "the root comes first")
	check(hero.learn_talent("brawn"), "learned")
	equal(hero.talent_points, 3, "it cost a point")
	check(not hero.learn_talent("brawn"), "only once")
	equal(hero.why_not_learn("bolt"), "Needs Hide first", "all prerequisites are needed")
	check(hero.learn_talent("might"), "the next tier opens")
	equal(hero.talent_points, 1, "two more")
	equal(hero.why_not_learn("nonsense"), "Not a talent of the Champion", "unknown talents")
	var plain := Character.new("Bo", data.classes["fighter"])
	plain.talent_points = 5
	check(not plain.learn_talent("brawn"), "a starting class has no talents")


func test_talents_change_stats_and_skills() -> void:
	var hero: Character = ann(Campaign.new(data))
	var attack := hero.stat("attack")
	var health := hero.stat("hp")
	hero.talent_points = 11
	for talent_id in ["brawn", "hide", "might", "wall", "bolt", "titan"]:
		hero.learn_talent(talent_id)
	equal(hero.stat("attack"), attack + 6, "brawn, might and titan")
	equal(hero.stat("hp"), health + 5, "wall")
	check(hero.skills().has(data.skills["bolt"]), "bolt is taught")
	var unit := Unit.new(hero, Unit.Team.PLAYER, Vector2i.ZERO)
	equal(unit.max_hp, health + 5, "the battle sees it too")
	check(unit.skills().has(data.skills["bolt"]), "and the skill")
	equal(hero.clone().stat("attack"), attack + 6, "a copy keeps its talents")


func test_victories_and_levels_earn_points() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	battle.units[0].character.gain_experience(Character.XP_PER_LEVEL - 1)
	for foe in battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	var report := campaign.finish(battle)
	equal(ann(campaign).talent_points, 3, "one for the victory and two for the level the win brings")
	equal(report.talent_points, {"Ann": 3}, "reported")
	equal(campaign.roster[1].talent_points, 0, "a starting class earns none")


func test_unlearning_at_camp_costs_gold_and_refunds_points() -> void:
	var campaign := Campaign.new(data)
	var hero := ann(campaign)
	hero.talent_points = 3
	hero.learn_talent("brawn")
	hero.learn_talent("might")
	check(not campaign.reset_talents(hero), "not without the gold")
	campaign.gold = 60
	check(campaign.reset_talents(hero), "unlearned")
	equal(campaign.gold, 10, "for the price")
	equal(hero.talent_points, 3, "every point back")
	check(hero.talents.is_empty(), "nothing learned")
	check(not campaign.reset_talents(hero), "nothing to unlearn")


func test_talents_survive_a_save() -> void:
	var campaign := Campaign.new(data)
	var hero := ann(campaign)
	hero.talent_points = 5
	hero.learn_talent("hide")
	hero.learn_talent("wall")
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign)))
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.errors, [] as Array[String], "loads")
	var again: Character = loaded.campaign.roster[0]
	equal(again.talents, ["hide", "wall"] as Array[String], "the talents")
	equal(again.talent_points, 2, "and the points left")
	equal(again.stat("hp"), hero.stat("hp"), "with their effect")
	encoded["campaign"]["roster"][0]["talents"] = ["wall", "hide"]
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "talents out of order are refused")
	encoded["campaign"]["roster"][0]["talents"] = ["hide"]
	encoded["campaign"]["roster"][1]["talents"] = ["hide"]
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "so are talents of another class")


func test_saves_from_before_talents_still_load() -> void:
	var campaign := Campaign.new(data)
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign)))
	encoded["version"] = 5
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.errors, [] as Array[String], "loads")
	equal(loaded.campaign.roster[0].talent_points, 0, "with no points")


func test_broken_trees_are_reported() -> void:
	var cases := {
		"not an earlier talent": func(trees: Dictionary) -> void:
			trees["champion"][0]["requires"] = ["might"],
		"must give modifiers or a skill": func(trees: Dictionary) -> void:
			trees["champion"][1].erase("modifiers"),
		"needs 6 to 8 talents": func(trees: Dictionary) -> void:
			trees["champion"].pop_back(),
		"is not an advanced class": func(trees: Dictionary) -> void:
			trees["fighter"] = trees["champion"],
		"two talents of 'champion' are called 'brawn'": func(trees: Dictionary) -> void:
			trees["champion"][1]["id"] = "brawn",
		"'cost' must be at least 1": func(trees: Dictionary) -> void:
			trees["champion"][2]["cost"] = 0,
	}
	for expected: String in cases:
		var source := talent_tables()
		cases[expected].call(source["talents"]["trees"])
		var broken := GameData.new()
		check(not broken.load_tables(source), "refused: " + expected)
		check("\n".join(broken.errors).contains(expected), "explains: " + expected)
	var missing := talent_tables()
	missing["talents"]["trees"].erase("champion")
	var broken := GameData.new()
	check(not broken.load_tables(missing), "every advanced class needs a tree")
	check("\n".join(broken.errors).contains("has no talent tree"), "explained")


func test_every_shipped_advanced_class_has_a_tree() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	for id: String in shipped.classes:
		var class_def: Variant = shipped.classes[id]
		if class_def.advances_from == "":
			continue
		var tree: Variant = class_def.talents
		check(tree != null and tree.talents.size() >= 6 and tree.talents.size() <= 8, "%s has 6 to 8 talents" % id)
		check(tree.talents.any(func(talent: Variant) -> bool: return talent.skill != null), "%s can learn a skill" % id)
