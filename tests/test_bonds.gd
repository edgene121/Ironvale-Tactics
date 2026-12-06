extends "res://tests/case.gd"

const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const Bonds := preload("res://scripts/bonds.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const Character := preload("res://scripts/character.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY


static func bond_table() -> Dictionary:
	return {
		"ranks": [
			{"name": "C", "points": 5, "damage": 1},
			{"name": "B", "points": 10, "damage": 2, "guard": 1},
		],
		"points": {"side_by_side": 3, "shared_kill": 2, "aid": 4},
		"talks": {
			"fighter": {"open": ["Hello {name}.", "Again, {name}."], "reply": ["Hi {name}.", "Yes, {name}."]},
			"caster": {"open": ["Well met, {name}.", "Onward, {name}."], "reply": ["Indeed, {name}.", "Agreed, {name}."]},
		},
	}


static func bond_data() -> GameData:
	var source := Fixtures.tables()
	source["bonds"] = bond_table()
	source["missions"] = {
		"one": {
			"name": "One", "briefing": "", "map": ["......"], "deployment": [[0, 0], [1, 0]],
			"enemies": [{"class": "fighter", "at": [5, 0]}], "objective": {"type": "rout"},
		},
	}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter"}, {"name": "Bo", "class": "caster"}], "missions": ["one"],
	}
	return Fixtures.data(source)


var data := bond_data()


## Ann and Bo side by side at the left, a foe beside Ann.
func duo() -> Battle:
	var battle := Campaign.new(data).create_battle()
	battle.units[2].cell = Vector2i(2, 0)
	battle.units[0].cell = Vector2i(1, 0)
	battle.units[1].cell = Vector2i(0, 0)
	return battle


func test_ranks_follow_points() -> void:
	var bonds := Bonds.new(data.bond_rules)
	equal(bonds.rank("Ann", "Bo"), 0, "strangers")
	equal(bonds.add("Ann", "Bo", 4), 0, "not yet")
	equal(bonds.add("Bo", "Ann", 1), 1, "rank C, whichever way round")
	equal(bonds.add("Ann", "Bo", 100), 2, "rank B")
	equal(bonds.points("Ann", "Bo"), 10, "capped at the top rank")
	equal(bonds.add("Ann", "Ann", 5), 0, "nobody bonds with themselves")


func test_fighting_side_by_side_builds_a_bond() -> void:
	var battle := duo()
	var ann := battle.units[0]
	var messages: Array[String] = []
	battle.message.connect(func(text: String) -> void: messages.append(text))
	battle.attack(ann, battle.units[2])
	equal(battle.bonds.points("Ann", "Bo"), 3, "an attack beside a friend")
	battle.end_turn()
	battle.end_turn()
	battle.attack(ann, battle.units[2])
	equal(battle.bonds.rank("Ann", "Bo"), 1, "rank reached")
	check(messages.has("Ann and Bo reach bond rank C"), "announced")


func test_acting_alone_builds_nothing() -> void:
	var battle := duo()
	battle.units[1].cell = Vector2i(0, 0)
	battle.units[0].cell = Vector2i(3, 0)
	battle.units[2].cell = Vector2i(4, 0)
	battle.attack(battle.units[0], battle.units[2])
	equal(battle.bonds.points("Ann", "Bo"), 0, "too far apart")
	battle.end_turn()
	battle.end_turn()
	battle.wait(battle.units[1])
	equal(battle.bonds.points("Ann", "Bo"), 0, "waiting is not fighting")


func test_healing_builds_a_bond_from_afar() -> void:
	var battle := duo()
	var bo := battle.units[1]
	battle.units[0].cell = Vector2i(2, 0)
	battle.units[2].cell = Vector2i(5, 0)
	battle.units[0].hp = 3
	var mend: Variant = bo.skills().filter(func(skill: Variant) -> bool: return skill.id == "mend")[0]
	check(battle.use(bo, mend, Vector2i(2, 0)), "mends at range")
	equal(battle.bonds.points("Ann", "Bo"), 4, "aid points only")


func test_a_kill_beside_a_friend_counts_extra() -> void:
	var battle := duo()
	battle.units[2].hp = 1
	battle.attack(battle.units[0], battle.units[2])
	equal(battle.bonds.points("Ann", "Bo"), 5, "side by side plus the kill")


func test_bonds_add_damage_and_protection_beside_the_partner() -> void:
	var battle := duo()
	var ann := battle.units[0]
	var foe := battle.units[2]
	var plain := Actions.forecast(battle, ann, ann.attack_action(), ann.cell, foe.cell)[0].damage
	battle.bonds.add("Ann", "Bo", 10)
	var bonded := Actions.forecast(battle, ann, ann.attack_action(), ann.cell, foe.cell)[0].damage
	equal(bonded, plain + 2, "rank B adds two damage")
	battle.end_turn()
	var taken := Actions.forecast(battle, foe, foe.attack_action(), foe.cell, ann.cell)[0].damage
	battle.units[1].cell = Vector2i(5, 0)
	var alone := Actions.forecast(battle, foe, foe.attack_action(), foe.cell, ann.cell)[0].damage
	equal(taken, alone - 1, "and one less taken")
	equal(battle.support_rank(ann, ann.cell), 0, "no partner beside her now")


func test_the_support_is_judged_where_the_hero_would_stand() -> void:
	var battle := duo()
	battle.bonds.add("Ann", "Bo", 10)
	var ann := battle.units[0]
	equal(battle.support_rank(ann, Vector2i(1, 0)), 2, "beside Bo")
	equal(battle.support_rank(ann, Vector2i(3, 0)), 0, "away from him")
	check(battle.supporter(ann, Vector2i(1, 0)) == battle.units[1], "Bo supports")
	check(battle.supporter(battle.units[2], Vector2i(1, 0)) == null, "enemies have no bonds")


func test_victory_keeps_the_bonds_and_defeat_does_not() -> void:
	var campaign := Campaign.new(data)
	var lost := campaign.create_battle()
	lost.bonds.add("Ann", "Bo", 7)
	for unit in lost.living(PLAYER):
		unit.hp = 0
	campaign.finish(lost)
	equal(campaign.bonds.points("Ann", "Bo"), 0, "a lost battle teaches nothing")
	var won := campaign.create_battle()
	won.bonds.add("Ann", "Bo", 7)
	won.units[2].hp = 0
	var report := campaign.finish(won)
	equal(campaign.bonds.points("Ann", "Bo"), 7, "kept after victory")
	equal(report.milestones.size(), 1, "the new rank is reported")
	equal(report.milestones[0].rank, 1, "rank C")


func test_talks_are_heard_once_per_rank_in_turn() -> void:
	var campaign := Campaign.new(data)
	var ann := campaign.roster[0]
	var bo := campaign.roster[1]
	var everyone: Array[String] = ["Ann", "Bo"]
	equal(campaign.bonds.pending(everyone).size(), 0, "nothing to say yet")
	campaign.bonds.add("Ann", "Bo", 10)
	equal(campaign.bonds.pending(everyone).size(), 1, "a talk is waiting")
	equal(campaign.bonds.hear(ann, bo), ["Ann: Hello Bo.", "Bo: Indeed, Ann."] as Array[String], "rank C, Ann opens")
	equal(campaign.bonds.hear(bo, ann), ["Bo: Onward, Ann.", "Ann: Yes, Bo."] as Array[String], "rank B, Bo opens")
	equal(campaign.bonds.hear(ann, bo), [] as Array[String], "nothing more")
	equal(campaign.bonds.pending(everyone).size(), 0, "all heard")


func test_heroes_under_the_computer_strike_beside_their_partners() -> void:
	var battle := Fixtures.battle(
		["......", "......", "......"],
		[["fighter", PLAYER, Vector2i(0, 0)], ["fighter", PLAYER, Vector2i(3, 0)], ["fighter", ENEMY, Vector2i(2, 1)]],
		data
	)
	battle.bonds = Bonds.new(data.bond_rules)
	battle.bonds.add("Unit 0", "Unit 1", 10)
	battle.units[2].behavior = "hold"
	battle.units[1].has_acted = true
	var plan := EnemyAI.next_plan(battle)
	equal(plan.destination, Vector2i(2, 0), "attacks from beside the partner rather than from the left")


func test_bond_mistakes_are_reported() -> void:
	var source := Fixtures.tables()
	source["bonds"] = bond_table()
	source["bonds"]["ranks"][1]["points"] = 3
	source["bonds"]["talks"]["nobody"] = {"open": [], "reply": []}
	source["bonds"]["talks"]["fighter"]["open"] = ["Only one line"]
	var broken := GameData.new()
	check(not broken.load_tables(source), "rejected")
	var report := "\n".join(broken.errors)
	check(report.contains("more points than the one before"), "ranks must climb")
	check(report.contains("talks belong to a starting class"), "unknown class")
	check(report.contains("'open' needs one line per rank"), "lines per rank")


func test_every_hero_has_a_voice_in_the_shipped_data() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	check(shipped.bond_rules != null and shipped.bond_rules.ranks.size() == 3, "three ranks")
