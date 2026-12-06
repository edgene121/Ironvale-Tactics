extends "res://tests/case.gd"
## The forge, the training ground, mercenaries and the spoils that feed them.

const Camp := preload("res://scripts/campaign/camp.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const Character := preload("res://scripts/character.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")


static func camp_tables() -> Dictionary:
	var source := Fixtures.tables()
	source["items"]["ore"] = {"name": "Ore", "description": "", "slot": "material", "price": 10}
	source["items"]["good_blade"] = Fixtures.weapon([1, 1], {"modifiers": {"attack": 2}})
	source["camp"] = {
		"roster_limit": 3,
		"training": {"cost": 20, "experience": 60, "gap": 1},
		"recipes": {
			"good": {"makes": "good_blade", "from": "blade", "materials": {"ore": 2}, "gold": 10},
			"bow": {"makes": "bow", "materials": {"ore": 1}, "gold": 5, "unlocks_at": 1},
		},
		"mercenaries": [
			{"name": "Merc", "class": "fighter", "cost": 50},
			{"name": "Late", "class": "caster", "cost": 50, "arrives_at": 1},
		],
		"spoils": {"fighter": {"ore": 1}},
	}
	var mission := {
		"name": "One", "briefing": "", "map": ["......"], "deployment": [[0, 0], [1, 0]],
		"enemies": [{"class": "fighter", "at": [4, 0]}, {"class": "fighter", "at": [5, 0]}],
		"objective": {"type": "rout"},
	}
	source["missions"] = {"one": mission, "two": mission.duplicate(true)}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter", "level": 3}, {"name": "Bo", "class": "caster"}],
		"gold": 100, "missions": ["one", "two"],
	}
	return source


var data := Fixtures.data(camp_tables())


func ore() -> Variant:
	return data.items["ore"]


## Wins the current mission outright.
func win(campaign: Campaign) -> Campaign.Report:
	var battle := campaign.create_battle()
	for unit in battle.units:
		if unit.team == Unit.Team.ENEMY:
			unit.hp = 0
	return campaign.finish(battle)


func test_the_smith_learns_as_the_campaign_goes_on() -> void:
	var campaign := Campaign.new(data)
	equal(Camp.recipes(campaign).size(), 1, "one recipe at first")
	win(campaign)
	equal(Camp.recipes(campaign).size(), 2, "two after a victory")


func test_an_upgrade_from_the_stores() -> void:
	var campaign := Campaign.new(data)
	var recipe := data.camp_rules.recipe("good")
	equal(Camp.why_not_forge(campaign, recipe), "No test in the stores", "nothing to rework")
	campaign.inventory.add(data.items["blade"])
	equal(Camp.why_not_forge(campaign, recipe), "Not enough ore", "no ore")
	campaign.inventory.add(ore(), 2)
	check(Camp.forge(campaign, recipe), "forged")
	equal(campaign.gold, 90, "paid")
	equal(campaign.inventory.count(ore()), 0, "ore used")
	equal(campaign.inventory.count(data.items["blade"]), 0, "the old blade is gone")
	equal(campaign.inventory.count(data.items["good_blade"]), 1, "the new one is in the stores")


func test_an_upgrade_on_a_hero() -> void:
	var campaign := Campaign.new(data)
	var ann := campaign.roster[0]
	var recipe := data.camp_rules.recipe("good")
	equal(Camp.wearers(campaign, recipe), [ann, campaign.roster[1]] as Array[Character], "both carry blades")
	campaign.inventory.add(ore(), 2)
	var attack := ann.stat("attack")
	check(Camp.forge(campaign, recipe, ann), "reworked in place")
	equal(ann.weapon().id, "good_blade", "Ann holds the new blade")
	equal(ann.stat("attack"), attack + 2, "and hits harder")
	check(Camp.why_not_forge(campaign, recipe, ann).begins_with("Ann is not wearing"), "only once")


func test_forging_needs_gold_and_knowledge() -> void:
	var campaign := Campaign.new(data)
	campaign.inventory.add(ore(), 5)
	var bow := data.camp_rules.recipe("bow")
	equal(Camp.why_not_forge(campaign, bow), "The smith does not know how yet", "locked")
	campaign.progress = 1
	campaign.gold = 4
	equal(Camp.why_not_forge(campaign, bow), "Not enough gold", "too poor")
	campaign.gold = 5
	check(Camp.forge(campaign, bow), "made from nothing but ore")
	equal(campaign.inventory.count(data.items["bow"]), 1, "a new bow")


func test_fallen_foes_leave_materials() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	var summoned := battle.units[2]
	summoned.summoner = battle.units[3]
	for unit in battle.units:
		if unit.team == Unit.Team.ENEMY:
			unit.hp = 0
	var report := campaign.finish(battle)
	equal(report.materials, {ore(): 1}, "one fighter's ore; the summoned leave nothing")
	equal(campaign.inventory.count(ore()), 1, "into the stores")


func test_a_lost_battle_leaves_nothing() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	battle.units[2].hp = 0
	for unit in battle.units:
		if unit.team == Unit.Team.PLAYER:
			unit.hp = 0
	campaign.finish(battle)
	equal(campaign.inventory.count(ore()), 0, "no spoils from a defeat")


func test_training_once_between_missions() -> void:
	var campaign := Campaign.new(data)
	var bo := campaign.roster[1]
	equal(Camp.training_cap(campaign), 2, "one below Ann")
	check(Camp.train(campaign, bo), "trained")
	equal(bo.xp, 60, "experience gained")
	equal(campaign.gold, 80, "paid")
	check(not Camp.train(campaign, bo), "not twice")
	check(Camp.why_not_train(campaign, campaign.roster[0]).contains("as good as"), "Ann is the best already")
	win(campaign)
	check(Camp.why_not_train(campaign, bo) == "", "again after the next mission")


func test_training_stops_at_the_cap() -> void:
	var campaign := Campaign.new(data)
	var bo := campaign.roster[1]
	data.camp_rules.training_experience = 250
	Camp.train(campaign, bo)
	data.camp_rules.training_experience = 60
	equal(bo.level, 2, "held at the cap")
	equal(bo.xp, Character.XP_PER_LEVEL - 1, "just short of the next level")


func test_hiring_mercenaries() -> void:
	var campaign := Campaign.new(data)
	equal(Camp.offers(campaign).size(), 1, "one in camp at first")
	var merc := data.camp_rules.mercenary("Merc")
	var recruit := Camp.hire(campaign, merc)
	check(recruit != null, "hired")
	equal(campaign.roster.size(), 3, "joins the company")
	check(campaign.roster[2] == recruit, "at the back")
	equal(recruit.level, 2, "at the average level")
	equal(campaign.gold, 50, "paid")
	check(Camp.hire(campaign, merc) == null, "only once")
	campaign.progress = 1
	equal(Camp.why_not_hire(campaign, data.camp_rules.mercenary("Late")), "The company is full", "room for three")


func test_the_first_heroes_take_the_field() -> void:
	var campaign := Campaign.new(data)
	campaign.gold = 500
	var merc := Camp.hire(campaign, data.camp_rules.mercenary("Merc"))
	equal(campaign.create_battle().living(Unit.Team.PLAYER).size(), 2, "two places")
	check(campaign.reorder(merc, -2), "moved to the front")
	check(campaign.roster[0] == merc, "first")
	var fielded := campaign.create_battle().living(Unit.Team.PLAYER).map(func(unit: Variant) -> String: return unit.name)
	equal(fielded, ["Merc", "Ann"], "the mercenary fights, Bo waits")
	check(not campaign.reorder(merc, -1), "nowhere further up")
	var report := win(campaign)
	check(report.victory, "won with the new line")
	equal(campaign.roster[2].name, "Bo", "Bo kept his place in reserve")


func test_the_camp_is_saved() -> void:
	var campaign := Campaign.new(data)
	campaign.gold = 500
	Camp.hire(campaign, data.camp_rules.mercenary("Merc"))
	Camp.train(campaign, campaign.roster[1])
	campaign.inventory.add(ore(), 3)
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign)))
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.errors.size(), 0, "loads")
	var again := loaded.campaign
	equal(again.hired, ["Merc"] as Array[String], "the hire remembered")
	equal(again.trained, ["Bo"] as Array[String], "the training remembered")
	equal(again.inventory.count(ore()), 3, "materials kept")
	equal(Camp.offers(again).size(), 0, "nobody to hire twice")
	encoded["campaign"]["hired"] = ["Nobody"]
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "unknown hire refused")
	encoded["campaign"].erase("hired")
	encoded["campaign"].erase("trained")
	equal(SaveGame.new(data).decode(encoded).errors.size(), 0, "older saves have neither")


func test_bad_camp_data_is_reported() -> void:
	var broken := [
		func(camp: Dictionary) -> void: camp["recipes"]["good"]["materials"] = {"blade": 1},
		func(camp: Dictionary) -> void: camp["recipes"]["good"]["makes"] = "ore",
		func(camp: Dictionary) -> void: camp["mercenaries"][0]["class"] = "nobody",
		func(camp: Dictionary) -> void: camp["spoils"]["dragon"] = {"ore": 1},
		func(camp: Dictionary) -> void: camp["training"]["experience"] = 0,
	]
	for i in broken.size():
		var source := camp_tables()
		broken[i].call(source["camp"])
		check(not GameData.new().load_tables(source), "case %d is refused" % i)


func test_the_shipped_camp() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "loads")
	var rules := shipped.camp_rules
	var dropped := {}
	for class_id: String in rules.spoils:
		for material: Variant in rules.spoils[class_id]:
			dropped[material] = true
	for recipe in rules.recipes:
		for material: Variant in recipe.materials:
			check(dropped.has(material), "%s: %s can be found" % [recipe.id, material.id])
	for hire in rules.mercenaries:
		check(shipped.bond_rules.talks.has(hire.class_def.id), "%s has something to say" % hire.name)
