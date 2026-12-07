extends "res://tests/case.gd"

const Campaign := preload("res://scripts/campaign/campaign.gd")
const GameData := preload("res://scripts/data/game_data.gd")


## A fighter and a caster with a small shop, better gear and one bottle.
static func shop_data() -> GameData:
	var source := Fixtures.tables()
	source["items"]["great_blade"] = Fixtures.weapon([1, 1], {"price": 40, "modifiers": {"attack": 4}})
	source["items"]["barbed"] = Fixtures.weapon([1, 2], {"on_hit": "poison"})
	source["items"]["mail"] = {
		"name": "Mail", "description": "", "slot": "armor", "type": "heavy", "price": 30,
		"modifiers": {"defense": 3, "movement": -1},
	}
	source["items"]["tonic"] = {
		"name": "Tonic", "description": "", "slot": "consumable", "price": 10,
		"use": {"target": "ally", "range": [0, 1], "effects": [{"type": "heal", "bonus": 5}]},
	}
	source["classes"]["fighter"]["armour"] = ["heavy"]
	source["missions"] = {
		"only": {
			"name": "Only", "briefing": "", "map": ["......"], "deployment": [[0, 0], [1, 0]],
			"enemies": [{"class": "fighter", "at": [5, 0]}], "objective": {"type": "rout"},
		}
	}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter"}, {"name": "Bo", "class": "caster"}],
		"gold": 100, "inventory": {"tonic": 1}, "missions": ["only"],
		"shop": {"great_blade": 0, "mail": 0, "tonic": 1},
	}
	return Fixtures.data(source)


var data: GameData = shop_data()


func test_equipment_changes_stats() -> void:
	var campaign := Campaign.new(data)
	var ann := campaign.roster[0]
	check(campaign.buy(data.items["great_blade"]), "sword bought")
	check(campaign.buy(data.items["mail"]), "armour bought")
	equal(campaign.gold, 30, "gold spent")
	check(campaign.equip(ann, data.items["great_blade"]), "sword equipped")
	check(campaign.equip(ann, data.items["mail"]), "armour equipped")
	equal(ann.stat("attack"), 10, "attack raised")
	equal(ann.stat("defense"), 5, "defense raised")
	equal(ann.stat("movement"), 2, "armour slows")
	equal(campaign.inventory.count(data.items["blade"]), 1, "old weapon returned to stores")


func test_equipment_restrictions() -> void:
	var campaign := Campaign.new(data)
	var bo := campaign.roster[1]
	check(not campaign.equip(bo, data.items["great_blade"]), "cannot equip what is not held")
	campaign.inventory.add(data.items["mail"])
	check(not campaign.equip(bo, data.items["mail"]), "casters have no heavy training")
	check(not campaign.unequip(bo, "weapon"), "nobody goes unarmed")
	var ann := campaign.roster[0]
	check(campaign.equip(ann, data.items["mail"]) and campaign.unequip(ann, "armor"), "armour comes off")
	equal(campaign.inventory.count(data.items["mail"]), 1, "back in stores")


func test_weapons_define_reach_and_on_hit_effects() -> void:
	var battle := Fixtures.duel(["...."], Vector2i(2, 0))
	battle.units[0].character.equipment["weapon"] = data.items["barbed"]
	check(battle.attack(battle.units[0], battle.units[1]), "reaches two cells")
	check(battle.units[1].condition_of("poison") != null, "and poisons")


func test_shop_opens_with_progress() -> void:
	var campaign := Campaign.new(data)
	check(not campaign.buy(data.items["tonic"]), "not yet stocked")
	campaign.progress = 1
	check(campaign.buy(data.items["tonic"]), "stocked after a victory")
	campaign.gold = 0
	check(not campaign.buy(data.items["tonic"]), "no money, no tonic")
	check(campaign.sell(data.items["tonic"]), "sells back")
	equal(campaign.gold, 5, "for half")
	check(not campaign.sell(data.items["blade"]), "cannot sell what is not held")


func test_consumables_are_used_up() -> void:
	var campaign := Campaign.new(data)
	var battle := campaign.create_battle()
	var ann := battle.units[0]
	var bo := battle.units[1]
	bo.hp = 2
	var tonic: Variant = data.items["tonic"]
	check(battle.use(ann, tonic.use, bo.cell), "hands a tonic to a neighbour")
	equal(bo.hp, 7, "healed")
	check(ann.has_acted, "using an item is an action")
	equal(battle.inventory.count(tonic), 0, "consumed")
	equal(battle.why_unusable(bo, tonic.use), "None left", "no more")
	equal(campaign.inventory.count(tonic), 1, "the campaign's stores wait for the outcome")
	battle.units[2].take_damage(100)
	campaign.finish(battle)
	equal(campaign.inventory.count(tonic), 0, "a victory keeps the consumption")


func test_silence_does_not_stop_items() -> void:
	var battle := Campaign.new(data).create_battle()
	battle.units[0].add_condition(data.statuses["silence"], 1, false)
	equal(battle.why_unusable(battle.units[0], data.items["tonic"].use), "", "bottles still open")


func test_equipment_mistakes_are_reported() -> void:
	var source := Fixtures.tables()
	source["classes"]["fighter"]["equipment"] = {"armor": "blade"}
	var broken := GameData.new()
	check(not broken.load_tables(source), "rejected")
	var report := "\n".join(broken.errors)
	check(report.contains("cannot use 'blade' as armor"), "wrong slot")
	check(report.contains("every class needs a weapon"), "unarmed class")


func test_the_best_kit_is_put_on() -> void:
	var campaign := Campaign.new(data)
	var ann := campaign.roster[0]
	campaign.inventory.add(data.items["great_blade"])
	campaign.inventory.add(data.items["barbed"])
	campaign.inventory.add(data.items["mail"])
	equal(campaign.outfit(ann), 1, "one piece is better")
	equal(ann.weapon().id, "great_blade", "the heavier blade")
	check(not ann.equipment.has("armor"), "mail's lost step outweighs its protection")
	equal(campaign.inventory.count(data.items["blade"]), 1, "the old blade goes to the stores")
	equal(campaign.inventory.count(data.items["barbed"]), 1, "a weapon of another reach is left alone")
	equal(campaign.outfit(ann), 0, "nothing more to gain")


func test_the_company_is_outfitted_in_line_order() -> void:
	var campaign := Campaign.new(data)
	campaign.inventory.add(data.items["great_blade"])
	equal(campaign.outfit_company(), 1, "one blade to give")
	equal(campaign.roster[0].weapon().id, "great_blade", "the first in line takes it")
	equal(campaign.roster[1].weapon().id, "blade", "the next keeps their own")
	check(Campaign.kit_value(campaign.roster[0], data.items["mail"]) == 0.0, "mail is worth nothing to a fighter")
