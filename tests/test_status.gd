extends "res://tests/case.gd"

const Battle := preload("res://scripts/battle.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Unit := preload("res://scripts/unit.gd")

var data: GameData = Fixtures.data()


## A fighter facing an adjacent fighter, in a four-cell corridor.
func setup() -> Battle:
	return Fixtures.battle(
		["...."], [["fighter", Unit.Team.PLAYER, Vector2i.ZERO], ["fighter", Unit.Team.ENEMY, Vector2i(1, 0)]], data
	)


func afflict(unit: Unit, status_id: String, on_own_turn := false) -> void:
	unit.add_condition(data.statuses[status_id], data.statuses[status_id].duration, on_own_turn)


func skill(id: String) -> Variant:
	return data.skills[id]


func test_poison_hurts_for_its_whole_duration() -> void:
	var battle := setup()
	var foe := battle.units[1]
	check(battle.use(battle.units[0], skill("venom"), foe.cell), "venom lands")
	equal(foe.hp, 9, "weak initial hit")
	battle.end_turn()
	equal(foe.hp, 6, "first tick")
	battle.end_turn()
	battle.end_turn()
	equal(foe.hp, 3, "second tick")
	battle.end_turn()
	check(foe.condition_of("poison") == null, "worn off after two turns")
	battle.end_turn()
	equal(foe.hp, 3, "no further damage")


func test_poison_can_decide_a_battle() -> void:
	var battle := setup()
	battle.units[1].hp = 2
	afflict(battle.units[1], "poison")
	battle.end_turn()
	equal(battle.winner(), Unit.Team.PLAYER, "the last foe succumbs")


func test_stun_costs_exactly_one_turn() -> void:
	var battle := setup()
	var foe := battle.units[1]
	battle.use(battle.units[0], skill("daze"), foe.cell)
	battle.end_turn()
	check(foe.has_acted, "stunned unit has no action")
	check(not battle.attack(foe, battle.units[0]), "and cannot attack")
	battle.end_turn()
	battle.end_turn()
	check(not foe.has_acted, "recovered on the following turn")


func test_self_buff_covers_the_opponents_turn() -> void:
	var battle := setup()
	var hero := battle.units[0]
	check(battle.use(hero, skill("brace"), hero.cell), "braces")
	equal(hero.defense, 5, "defense raised at once")
	battle.end_turn()
	equal(hero.defense, 5, "still raised while the enemy acts")
	battle.end_turn()
	battle.end_turn()
	equal(hero.defense, 2, "gone after the next own turn")


func test_root_prevents_movement_only() -> void:
	var battle := setup()
	var hero := battle.units[0]
	battle.units[1].cell = Vector2i(2, 0)
	afflict(hero, "root")
	equal(battle.destinations(hero), [hero.cell] as Array[Vector2i], "may only stay")
	battle.units[1].cell = Vector2i(1, 0)
	check(battle.attack(hero, battle.units[1]), "may still attack")


func test_silence_stops_skills_but_not_attacks() -> void:
	var battle := setup()
	var hero := battle.units[0]
	afflict(hero, "silence")
	equal(battle.why_unusable(hero, skill("strike")), "Silenced", "skills are refused")
	equal(battle.why_unusable(hero, hero.attack_action()), "", "attacks are not")


func test_modifiers_never_go_below_zero() -> void:
	var battle := setup()
	var hero := battle.units[0]
	afflict(hero, "slow")
	equal(hero.movement, 1, "movement reduced")
	hero.character.class_def.base["movement"] = 1
	equal(hero.movement, 0, "clamped")


func test_reapplying_extends_without_stacking() -> void:
	var hero := setup().units[0]
	afflict(hero, "slow")
	hero.condition_of("slow").turns = 1
	afflict(hero, "slow")
	equal(hero.conditions.size(), 1, "one condition")
	equal(hero.condition_of("slow").turns, 2, "duration refreshed")


func test_cleanse_removes_only_harmful_statuses() -> void:
	var battle := Fixtures.battle(
		["...."], [["caster", Unit.Team.PLAYER, Vector2i.ZERO], ["fighter", Unit.Team.ENEMY, Vector2i(3, 0)]], data
	)
	var hero := battle.units[0]
	afflict(hero, "poison")
	afflict(hero, "regen")
	check(battle.use(hero, skill("purge"), hero.cell), "purge")
	check(hero.condition_of("poison") == null, "poison removed")
	check(hero.condition_of("regen") != null, "regeneration kept")


func test_lethal_hits_inflict_nothing() -> void:
	var battle := setup()
	battle.units[1].hp = 1
	battle.use(battle.units[0], skill("venom"), Vector2i(1, 0))
	check(battle.units[1].conditions.is_empty(), "the fallen are not poisoned")


func test_healing_ground() -> void:
	var source := Fixtures.tables()
	source["terrain"]["+"] = {"name": "Shrine", "color": "000000", "cost": {"foot": 1}, "heal": 4}
	var battle := Fixtures.battle(
		["+..."], [["fighter", Unit.Team.PLAYER, Vector2i.ZERO], ["fighter", Unit.Team.ENEMY, Vector2i(3, 0)]], Fixtures.data(source)
	)
	battle.units[0].hp = 3
	battle.end_turn()
	battle.end_turn()
	equal(battle.units[0].hp, 7, "recovers at the start of its turn")
