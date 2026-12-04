extends "res://tests/case.gd"

const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY


func skill(unit: Unit, id: String) -> Variant:
	for action in unit.skills():
		if action.id == id:
			return action
	return null


## One attacker at the left end of a corridor and foes at the given columns.
func line(class_id: String, foes: Array, rows: PackedStringArray = ["........"]) -> Battle:
	var units := [[class_id, PLAYER, Vector2i.ZERO]]
	for column: int in foes:
		units.append(["fighter", ENEMY, Vector2i(column, 0)])
	return Fixtures.battle(rows, units)


func test_skills_unlock_with_level() -> void:
	var battle := line("fighter", [1])
	var hero := battle.units[0]
	check(skill(hero, "blast") == null, "not known at level one")
	hero.character.level = 3
	check(skill(hero, "blast") != null, "learned at level three")


func test_power_scales_damage_and_costs_skill_points() -> void:
	var battle := line("caster", [3])
	var hero := battle.units[0]
	var foe := battle.units[1]
	check(battle.use(hero, skill(hero, "bolt"), foe.cell), "bolt reaches three cells")
	equal(foe.hp, 6, "magic 5 against resistance 1")
	equal(hero.sp, 7, "the cost is paid")


func test_unaffordable_skill_is_refused() -> void:
	var battle := line("caster", [1])
	var hero := battle.units[0]
	hero.sp = 2
	equal(battle.why_unusable(hero, skill(hero, "bolt")), "Not enough SP", "reason is given")
	check(not battle.use(hero, skill(hero, "bolt"), Vector2i(1, 0)), "nothing happens")
	check(not hero.has_acted, "the action is kept")


func test_physical_damage_is_reduced_by_terrain_but_magic_is_not() -> void:
	var battle := Fixtures.battle([".f"], [["caster", PLAYER, Vector2i.ZERO], ["fighter", ENEMY, Vector2i(1, 0)]])
	var hero := battle.units[0]
	var physical := Actions.forecast(battle, hero, hero.attack_action(), hero.cell, Vector2i(1, 0))
	equal(physical[0].damage, 2, "forest adds two defense")
	var magical := Actions.forecast(battle, hero, skill(hero, "bolt"), hero.cell, Vector2i(1, 0))
	equal(magical[0].damage, 4, "resistance only")


func test_wounded_targets_take_more() -> void:
	var battle := line("fighter", [1])
	var hero := battle.units[0]
	var foe := battle.units[1]
	var execute: Variant = skill(hero, "execute")
	equal(Actions.forecast(battle, hero, execute, hero.cell, foe.cell)[0].damage, 4, "healthy target")
	foe.hp = 4
	var outcome := Actions.forecast(battle, hero, execute, hero.cell, foe.cell)[0]
	equal(outcome.damage, 10, "double power below half health")
	check(outcome.kills, "and the preview says it is lethal")


func test_shove_pushes_until_blocked() -> void:
	var battle := line("fighter", [1])
	var hero := battle.units[0]
	check(battle.use(hero, skill(hero, "shove"), Vector2i(1, 0)), "shove lands")
	equal(battle.units[1].cell, Vector2i(3, 0), "driven two cells")
	var walled := line("fighter", [1], ["..#.."])
	walled.use(walled.units[0], skill(walled.units[0], "shove"), Vector2i(1, 0))
	equal(walled.units[1].cell, Vector2i(1, 0), "a wall holds the target")


func test_area_skills_respect_affiliation() -> void:
	var battle := Fixtures.battle(
		["......"],
		[
			["fighter", PLAYER, Vector2i.ZERO],
			["fighter", PLAYER, Vector2i(2, 0)],
			["fighter", ENEMY, Vector2i(3, 0)],
			["shooter", PLAYER, Vector2i(5, 0)],
		]
	)
	var fighter := battle.units[0]
	fighter.character.level = 3
	var shooter := battle.units[3]
	var spared := Actions.forecast(battle, fighter, skill(fighter, "blast"), fighter.cell, Vector2i(3, 0))
	equal(spared.size(), 1, "blast only hurts enemies")
	var everyone := Actions.forecast(battle, shooter, skill(shooter, "storm"), shooter.cell, Vector2i(2, 0))
	equal(everyone.size(), 2, "storm hurts both sides")


func test_area_may_be_aimed_at_an_empty_cell_only_if_it_catches_someone() -> void:
	var battle := line("shooter", [4])
	var hero := battle.units[0]
	var storm: Variant = skill(hero, "storm")
	check(battle.can_use(hero, storm, Vector2i(3, 0)), "the blast reaches the foe next door")
	check(not battle.can_use(hero, storm, Vector2i(1, 0)), "nothing to hit there but nobody")


func test_self_centred_skill_needs_someone_in_reach() -> void:
	var battle := line("fighter", [3])
	var hero := battle.units[0]
	check(not battle.can_use(hero, skill(hero, "spin"), hero.cell), "no adjacent foe")
	battle.units[1].cell = Vector2i(1, 0)
	check(battle.use(hero, skill(hero, "spin"), hero.cell), "spins when surrounded")
	equal(battle.units[1].hp, 6, "neighbour is hit")
	equal(hero.hp, 10, "the user is not")


func test_healing_is_capped_and_can_target_oneself() -> void:
	var battle := line("caster", [5])
	var hero := battle.units[0]
	hero.hp = 7
	check(battle.use(hero, skill(hero, "mend"), hero.cell), "mend on oneself")
	equal(hero.hp, 10, "cannot exceed maximum")


func test_skill_points_regenerate() -> void:
	var battle := line("caster", [5])
	battle.units[0].sp = 4
	battle.end_turn()
	battle.end_turn()
	equal(battle.units[0].sp, 5, "one point per own turn")
