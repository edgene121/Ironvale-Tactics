extends "res://tests/case.gd"

const Campaign := preload("res://scripts/campaign/campaign.gd")
const Character := preload("res://scripts/character.gd")
const GameData := preload("res://scripts/data/game_data.gd")


## The fighter may become a champion, who wears mail and hits harder, or a
## guardian, who learns to brace.
static func promotion_data() -> GameData:
	var source := Fixtures.tables()
	source["items"]["mail"] = {"name": "Mail", "description": "", "slot": "armor", "type": "heavy"}
	source["items"]["cap"] = {"name": "Cap", "description": "", "slot": "armor", "type": "cloth"}
	source["items"]["greatblade"] = Fixtures.weapon([1, 1], {"modifiers": {"attack": 2}})
	var fighter: Dictionary = source["classes"]["fighter"]
	fighter["growth"] = {"hp": 100, "attack": 100}
	fighter["armour"] = ["cloth"]
	fighter["equipment"] = {"weapon": "blade", "armor": "cap"}
	source["classes"]["champion"] = {
		"name": "Champion", "glyph": "Ch", "description": "", "advances_from": "fighter",
		"bonus": {"hp": 5, "attack": 2}, "growth": {"hp": 300},
		"weapons": ["any"], "armour": ["heavy"], "equipment": {"weapon": "greatblade", "armor": "mail"},
		"skills": {"bolt": 6},
	}
	source["classes"]["guardian"] = {
		"name": "Guardian", "glyph": "Gu", "description": "", "advances_from": "fighter",
		"weapons": ["any"], "armour": ["cloth"], "skills": {"brace": 8},
	}
	source["missions"] = {}
	source["campaign"] = {"party": [{"name": "Ann", "class": "fighter", "level": 6}], "missions": []}
	return Fixtures.data(source)


var data := promotion_data()


func test_classes_know_their_promotions() -> void:
	var fighter: Variant = data.classes["fighter"]
	equal(fighter.promotions.size(), 2, "two paths")
	check(data.classes["champion"].base_class == fighter, "linked back")
	check(data.classes["champion"].root() == fighter, "the root of an advanced class")
	check(fighter.root() == fighter, "a starting class is its own root")


## A starting class and its promotions point at each other; the link down is
## weak, so the classes are freed with their table instead of leaking.
func test_class_links_do_not_keep_each_other_alive() -> void:
	var tables := promotion_data()
	var fighter: WeakRef = weakref(tables.classes["fighter"])
	var champion: WeakRef = weakref(tables.classes["champion"])
	check(fighter.get_ref() != null and champion.get_ref() != null, "alive while the table is")
	tables = null
	check(fighter.get_ref() == null, "the starting class is freed")
	check(champion.get_ref() == null, "the advanced class is freed")


func test_promotion_needs_the_level() -> void:
	var hero := Character.new("Ann", data.classes["fighter"], Character.PROMOTION_LEVEL - 1)
	check(not hero.can_promote(), "too young")
	check(not hero.promote(data.classes["champion"]), "refused")
	hero.level = Character.PROMOTION_LEVEL
	check(hero.can_promote(), "ready")
	check(not hero.promote(data.classes["fighter"]), "only into an advanced class")
	check(hero.promote(data.classes["champion"]), "promoted")
	check(not hero.can_promote(), "only once")
	check(not hero.promote(data.classes["guardian"]), "no second promotion")


func test_stats_continue_from_the_promotion() -> void:
	var hero := Character.new("Ann", data.classes["fighter"], 6)
	var hp_before := hero.stat("hp")
	var attack_before := hero.stat("attack")
	hero.promote(data.classes["champion"])
	equal(hero.stat("hp"), hp_before + 5, "the bonus at once")
	equal(hero.stat("attack"), attack_before + 2, "attack bonus too")
	hero.level = 8
	equal(hero.stat("hp"), hp_before + 5 + 6, "the new growth from then on")
	equal(hero.stat("attack"), attack_before + 2, "the old growth no longer applies")


func test_skills_are_kept_and_added() -> void:
	var hero := Character.new("Ann", data.classes["fighter"], 6)
	var before := hero.skills().size()
	hero.promote(data.classes["guardian"])
	equal(hero.skills().size(), before, "the new skill comes later")
	var advance := hero.gain_experience(200)
	equal(hero.level, 8, "two levels")
	check(advance.learned.any(func(skill: Variant) -> bool: return skill.id == "brace"), "learned on time")
	equal(hero.skills().size(), before + 1, "and kept")


func test_promotion_changes_equipment() -> void:
	var campaign := Campaign.new(data)
	var ann := campaign.roster[0]
	check(campaign.promote(ann, data.classes["champion"]), "promoted")
	equal(ann.weapon().id, "greatblade", "receives the new weapon")
	equal(ann.equipment["armor"].id, "mail", "and armour")
	equal(campaign.inventory.count(data.items["blade"]), 1, "the old weapon is stored")
	equal(campaign.inventory.count(data.items["cap"]), 1, "the old armour too")


func test_unusable_equipment_goes_to_the_stores() -> void:
	var campaign := Campaign.new(data)
	var ann := campaign.roster[0]
	data.classes["guardian"].armour.clear()
	campaign.promote(ann, data.classes["guardian"])
	check(not ann.equipment.has("armor"), "the cap no longer fits")
	equal(campaign.inventory.count(data.items["cap"]), 1, "it is kept")
	equal(ann.weapon().id, "blade", "the weapon stays")
	data = promotion_data()


func test_clones_remember_the_promotion() -> void:
	var hero := Character.new("Ann", data.classes["fighter"], 7)
	hero.promote(data.classes["champion"])
	var copy: Character = hero.clone()
	equal(copy.promoted_at, 7, "level of promotion")
	equal(copy.stat("hp"), hero.stat("hp"), "same stats")


func test_advanced_classes_may_appear_in_missions() -> void:
	var source := promotion_data_source()
	source["missions"] = {
		"one": {
			"name": "One", "briefing": "", "map": ["....."], "deployment": [[0, 0]],
			"enemies": [{"class": "champion", "level": 7, "at": [4, 0]}],
			"objective": {"type": "rout"},
		},
	}
	source["campaign"]["missions"] = ["one"]
	var own := Fixtures.data(source)
	var foe: Character = own.missions["one"].enemies[0].character
	equal(foe.promoted_at, Character.PROMOTION_LEVEL, "promoted at the usual level")
	equal(foe.weapon().id, "greatblade", "with the advanced kit")
	check(foe.equipment.has("armor"), "and armour")


func test_promotion_mistakes_are_reported() -> void:
	var source := promotion_data_source()
	source["classes"]["lost"] = {
		"name": "Lost", "glyph": "L", "description": "", "advances_from": "nobody", "weapons": ["any"],
	}
	source["classes"]["twice"] = {
		"name": "Twice", "glyph": "T", "description": "", "advances_from": "champion", "weapons": ["any"],
	}
	source["classes"]["unarmed"] = {
		"name": "Unarmed", "glyph": "U", "description": "", "advances_from": "fighter", "weapons": [],
	}
	var broken := GameData.new()
	check(not broken.load_tables(source), "rejected")
	var report := "\n".join(broken.errors)
	check(report.contains("unknown class 'nobody'"), "missing origin")
	check(report.contains("'champion' is itself an advanced class"), "no chains")
	check(report.contains("must keep the Test's 'any' weapons"), "weapons are kept")


func test_shipped_classes_offer_two_promotions_each() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	var advanced := shipped.classes.values().filter(func(entry: Variant) -> bool: return entry.base_class != null)
	equal(advanced.size(), 10, "ten advanced classes")
	for member in shipped.starting_party:
		equal(member.class_def.promotions.size(), 2, "%s has two paths" % member.class_def.name)
	for entry: Variant in advanced:
		check(not entry.learnset.is_empty(), "%s brings a skill" % entry.name)


static func promotion_data_source() -> Dictionary:
	var source := Fixtures.tables()
	source["items"]["mail"] = {"name": "Mail", "description": "", "slot": "armor", "type": "heavy"}
	source["items"]["greatblade"] = Fixtures.weapon([1, 1], {"modifiers": {"attack": 2}})
	source["classes"]["champion"] = {
		"name": "Champion", "glyph": "Ch", "description": "", "advances_from": "fighter",
		"weapons": ["any"], "armour": ["heavy"], "equipment": {"weapon": "greatblade", "armor": "mail"},
	}
	source["missions"] = {}
	source["campaign"] = {"party": [{"name": "Ann", "class": "fighter"}], "missions": []}
	return source
