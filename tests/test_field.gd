extends "res://tests/case.gd"
## Weather, fire, breakable structures and high ground.

const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const Field := preload("res://scripts/field.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const ThreatMap := preload("res://scripts/ai/threat_map.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY


static func field_tables() -> Dictionary:
	var source := Fixtures.tables()
	var terrain: Dictionary = source["terrain"]
	terrain["g"] = {"name": "Grass", "color": "000000", "cost": {"foot": 1, "beast": 1}, "burns_into": "."}
	terrain["h"] = {"name": "Hill", "color": "000000", "cost": {"foot": 1, "beast": 1}, "height": 1}
	terrain["p"] = {"name": "Fence", "color": "000000", "durability": 6, "breaks_into": "r", "burns_into": "r"}
	terrain["r"] = {"name": "Rubble", "color": "000000", "cost": {"foot": 2, "beast": 2}}
	source["weather"] = {
		"rain": {"name": "Rain", "description": "", "ranged_damage": -2, "fire_spread": 0},
		"fog": {"name": "Fog", "description": "", "sight": 2},
		"snow": {"name": "Snow", "description": "", "movement": -1},
		"dry": {"name": "Dry", "description": "", "fire_spread": 2},
		"heat": {"name": "Heat", "description": "", "sp_recovery": 0},
		"storm": {"name": "Storm", "description": "", "lightning": 4},
	}
	source["skills"]["flame"] = Fixtures.skill(
		"cell", [1, 3], [Fixtures.damage(50, "magical"), {"type": "ignite"}], {"radius": 1}
	)
	source["classes"]["caster"]["skills"]["flame"] = 1
	return source


var data := Fixtures.data(field_tables())


func battle(rows: PackedStringArray, units: Array, sky := "") -> Battle:
	var result := Fixtures.battle(rows, units, data)
	result.field.weather = data.weather.get(sky)
	return result


func skill(unit: Unit, id: String) -> Variant:
	return unit.skills().filter(func(action: Variant) -> bool: return action.id == id)[0]


func test_fire_spreads_and_burns_out() -> void:
	var fight := battle(["ggg."], [])
	var field := fight.field
	equal(field.ignite([Vector2i(0, 0), Vector2i(3, 0)] as Array[Vector2i]).size(), 1, "only grass catches")
	field.pass_round()
	check(field.is_burning(Vector2i(1, 0)), "spreads one cell")
	check(not field.is_burning(Vector2i(2, 0)), "and no further")
	var spent := field.pass_round()
	check(spent.has(Vector2i(0, 0)), "the first cell burns out")
	equal(fight.grid.terrain_at(Vector2i(0, 0)).symbol, ".", "leaving bare ground")
	for _round in 4:
		field.pass_round()
	check(field.fires.is_empty(), "the fire dies")
	equal(Array(fight.grid.rows()), ["...."], "all the grass is gone")


func test_weather_changes_how_fire_behaves() -> void:
	var wet := battle(["ggg"], [], "rain")
	equal(wet.field.ignite([Vector2i(0, 0)] as Array[Vector2i]).size(), 0, "nothing burns in rain")
	var dry := battle(["gggg"], [], "dry")
	dry.field.ignite([Vector2i(0, 0)] as Array[Vector2i])
	dry.field.pass_round()
	check(dry.field.is_burning(Vector2i(2, 0)), "two cells a round in a dry spell")
	check(not dry.field.is_burning(Vector2i(3, 0)), "but not three")


func test_a_fire_skill_sets_grass_alight() -> void:
	var fight := battle([".ggg"], [["caster", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(2, 0)]])
	var flame: Variant = skill(fight.units[0], "flame")
	check(fight.use(fight.units[0], flame, Vector2i(2, 0)), "cast")
	for cell: Vector2i in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]:
		check(fight.field.is_burning(cell), "burning at %s" % cell)


func test_a_fire_skill_may_aim_at_empty_grass_only() -> void:
	var fight := battle(["....g.."], [["caster", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(6, 0)]])
	var caster := fight.units[0]
	var flame: Variant = skill(caster, "flame")
	check(Actions.can_target(fight, caster, flame, caster.cell, Vector2i(3, 0)), "grass in the blast")
	check(not Actions.can_target(fight, caster, flame, caster.cell, Vector2i(1, 0)), "bare ground and nobody there")
	fight.field.weather = data.weather["rain"]
	check(not Actions.can_target(fight, caster, flame, caster.cell, Vector2i(3, 0)), "not in rain")


func test_standing_in_fire_hurts_at_the_start_of_a_turn() -> void:
	var fight := battle(["gg.."], [["fighter", PLAYER, Vector2i(3, 0)], ["fighter", ENEMY, Vector2i(0, 0)]])
	var foe := fight.units[1]
	fight.field.ignite([Vector2i(0, 0)] as Array[Vector2i])
	fight.end_turn()
	equal(foe.hp, foe.max_hp - Field.FIRE_DAMAGE, "burnt")
	fight.end_turn()
	check(fight.field.is_burning(Vector2i(1, 0)), "the round passing spread it")


func test_a_structure_can_be_struck_until_it_breaks() -> void:
	var fight := battle([".p.."], [["fighter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(3, 0)]])
	var hero := fight.units[0]
	var fence := Vector2i(1, 0)
	check(Actions.can_target(fight, hero, hero.attack_action(), hero.cell, fence), "a fence is a target")
	check(not Actions.can_target(fight, hero, hero.attack_action(), hero.cell, Vector2i(-1, 0)), "nothing outside")
	var blow := Actions.structure_damage(hero, hero.attack_action())
	equal(blow, 6, "attack 6 against no armour")
	check(fight.use(hero, hero.attack_action(), fence), "struck")
	equal(fight.grid.terrain_at(fence).symbol, "r", "the fence breaks into rubble")
	check(fight.grid.is_passable(fence, "foot"), "and the way is open")
	equal(fight.grid.wear_record().size(), 0, "nothing left to wear")


func test_wear_adds_up() -> void:
	var fight := battle([".p"], [])
	check(not fight.grid.wear(Vector2i(1, 0), 4), "holds")
	equal(fight.grid.structure_left(Vector2i(1, 0)), 2, "two left")
	check(fight.grid.wear(Vector2i(1, 0), 2), "breaks")


func test_walls_that_are_not_structures_cannot_be_struck() -> void:
	var fight := battle([".#"], [["fighter", PLAYER, Vector2i(0, 0)]])
	var hero := fight.units[0]
	check(not Actions.can_target(fight, hero, hero.attack_action(), hero.cell, Vector2i(1, 0)), "stone stands")


func test_striking_down_from_a_height_hurts_more() -> void:
	var fight := battle(["h..", "..."], [["fighter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(1, 0)]])
	var hero := fight.units[0]
	var foe := fight.units[1]
	var from_above := Actions.forecast(fight, hero, hero.attack_action(), hero.cell, foe.cell)[0].damage
	var level := Actions.forecast(fight, hero, hero.attack_action(), Vector2i(1, 1), foe.cell)[0].damage
	equal(from_above, level + Actions.HEIGHT_DAMAGE, "high ground bonus")
	fight.end_turn()
	var upward := Actions.forecast(fight, foe, foe.attack_action(), foe.cell, hero.cell)[0].damage
	equal(upward, level, "no bonus striking up")


func test_rain_dampens_arrows_but_not_blades() -> void:
	var fight := battle(["....."], [["shooter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(2, 0)]])
	var archer := fight.units[0]
	var dry := Actions.forecast(fight, archer, archer.attack_action(), archer.cell, Vector2i(2, 0))[0].damage
	fight.field.weather = data.weather["rain"]
	var wet := Actions.forecast(fight, archer, archer.attack_action(), archer.cell, Vector2i(2, 0))[0].damage
	equal(wet, maxi(dry - 2, 1), "two less in the rain")
	var foe := fight.units[1]
	var close := Actions.forecast(fight, foe, foe.attack_action(), Vector2i(1, 0), archer.cell)[0].damage
	fight.field.weather = null
	equal(Actions.forecast(fight, foe, foe.attack_action(), Vector2i(1, 0), archer.cell)[0].damage, close, "blades alike")


func test_snow_slows_everyone() -> void:
	var fight := battle(["........"], [["fighter", PLAYER, Vector2i(0, 0)]])
	var hero := fight.units[0]
	equal(fight.destinations(hero).size(), 4, "three steps and staying put")
	fight.field.weather = data.weather["snow"]
	equal(fight.movement_of(hero), 2, "one step fewer")
	equal(fight.destinations(hero).size(), 3, "two steps")


func test_fog_hides_what_is_far_away() -> void:
	var fight := battle(["......"], [["shooter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(3, 0)]], "fog")
	var archer := fight.units[0]
	var foe := fight.units[1]
	check(not fight.can_see(PLAYER, foe), "three cells is too far")
	check(fight.can_see(ENEMY, foe), "a side always sees itself")
	check(not fight.sees_cell(PLAYER, Vector2i(3, 0)), "the cell is dark")
	foe.cell = Vector2i(2, 0)
	check(fight.can_see(PLAYER, foe), "two cells is close enough")
	check(fight.can_attack(archer, foe), "and a target")
	foe.cell = Vector2i(3, 0)
	archer.cell = Vector2i(0, 0)
	check(not Actions.can_target(fight, archer, archer.attack_action(), archer.cell, foe.cell), "unseen in range")


func test_the_enemy_cannot_plan_around_what_it_cannot_see() -> void:
	var fight := battle(["......."], [["shooter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(5, 0)]], "fog")
	var threat := ThreatMap.new(fight, ENEMY)
	equal(threat.expected_damage(fight.units[1], Vector2i(2, 0)), 0, "the hidden archer is no threat")
	fight.field.weather = null
	threat = ThreatMap.new(fight, ENEMY)
	check(threat.expected_damage(fight.units[1], Vector2i(2, 0)) > 0, "seen, it is")


func test_guards_in_fog_wake_only_on_sight() -> void:
	var fight := battle(["......."], [["fighter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(4, 0)]], "fog")
	var guard := fight.units[1]
	guard.behavior = "guard"
	fight.end_turn()
	EnemyAI.take_turn(fight)
	check(not guard.alerted, "too far to see in the fog")
	equal(guard.cell, Vector2i(4, 0), "and stays put")


func test_the_enemy_marches_on_the_sound_of_battle() -> void:
	var fight := battle(["........"], [["fighter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(7, 0)]], "fog")
	fight.end_turn()
	EnemyAI.take_turn(fight)
	equal(fight.units[1].cell, Vector2i(4, 0), "comes on regardless")


func test_the_enemy_breaks_through_a_fence_in_its_way() -> void:
	var walled := PackedStringArray(["..p..", "..#..", "..#.."])
	var fight := battle(walled, [["fighter", PLAYER, Vector2i(0, 0)], ["hound", ENEMY, Vector2i(4, 0)]])
	fight.end_turn()
	EnemyAI.take_turn(fight)
	equal(fight.units[1].cell, Vector2i(3, 0), "walks up to the fence")
	equal(fight.grid.terrain_at(Vector2i(2, 0)).symbol, "r", "and breaks it")


func test_the_enemy_steps_out_of_the_fire() -> void:
	var fight := battle(["gg......."], [["fighter", PLAYER, Vector2i(8, 0)], ["fighter", ENEMY, Vector2i(0, 0)]])
	var foe := fight.units[1]
	fight.field.ignite([Vector2i(0, 0)] as Array[Vector2i])
	fight.end_turn()
	EnemyAI.take_turn(fight)
	check(not fight.field.is_burning(foe.cell), "off the burning ground")


func test_fire_and_breakage_are_saved() -> void:
	var source := field_tables()
	source["missions"] = {
		"one": {
			"name": "One", "briefing": "", "map": ["..gggp", "......"], "deployment": [[0, 0]], "weather": "dry",
			"enemies": [{"class": "fighter", "at": [0, 1]}], "objective": {"type": "rout"},
		},
	}
	source["campaign"] = {"party": [{"name": "Ann", "class": "fighter"}], "missions": ["one"]}
	var own := Fixtures.data(source)
	var campaign := Campaign.new(own)
	var fight := campaign.create_battle()
	equal(fight.field.weather.id, "dry", "the mission's weather")
	fight.field.ignite([Vector2i(2, 0)] as Array[Vector2i])
	fight.field.pass_round()
	fight.grid.wear(Vector2i(5, 0), 2)
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign, fight)))
	var loaded := SaveGame.new(own).decode(encoded)
	equal(loaded.errors.size(), 0, "loads cleanly")
	var again := loaded.battle
	equal(Array(again.grid.rows()), Array(fight.grid.rows()), "the same ground")
	equal(again.field.fires, fight.field.fires, "the same fires")
	equal(again.grid.wear_record(), fight.grid.wear_record(), "the same cracks")
	equal(again.field.weather.id, "dry", "the same weather")
	encoded["battle"]["fires"] = [{"at": [0, 1], "rounds": 1}]
	check(not SaveGame.new(own).decode(encoded).errors.is_empty(), "plain ground cannot burn")
	encoded["battle"].erase("fires")
	encoded["battle"].erase("wear")
	encoded["battle"].erase("map")
	equal(SaveGame.new(own).decode(encoded).errors.size(), 0, "older saves have none of it")


func test_terrain_links_are_checked() -> void:
	var source := field_tables()
	source["terrain"]["g"]["burns_into"] = "?"
	var broken := GameData.new()
	check(not broken.load_tables(source), "unknown terrain left by fire")
	source = field_tables()
	source["terrain"]["p"].erase("breaks_into")
	broken = GameData.new()
	check(not broken.load_tables(source), "a structure needs its remains")


## Bond rules add to the high ground bonus rather than replacing it.
func test_high_ground_counts_when_bonds_are_in_play() -> void:
	var source := field_tables()
	source["bonds"] = {
		"ranks": [{"name": "C", "points": 5, "damage": 1}], "points": {"side_by_side": 1}, "talks": {},
	}
	var bonded := Fixtures.data(source)
	var fight := Fixtures.battle(
		PackedStringArray(["h..", "..."]), [["fighter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(1, 0)]], bonded
	)
	fight.bonds = Battle.Bonds.new(bonded.bond_rules)
	var hero := fight.units[0]
	var foe := fight.units[1]
	var from_above := Actions.forecast(fight, hero, hero.attack_action(), hero.cell, foe.cell)[0].damage
	var level := Actions.forecast(fight, hero, hero.attack_action(), Vector2i(1, 1), foe.cell)[0].damage
	equal(from_above, level + Actions.HEIGHT_DAMAGE, "high ground bonus kept")


func test_a_heatwave_stops_sp_returning() -> void:
	var fight := battle(["...."], [["fighter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(3, 0)]], "heat")
	var foe := fight.units[1]
	foe.sp = 2
	fight.end_turn()
	equal(foe.sp, 2, "nothing comes back in the heat")
	fight.field.weather = null
	fight.end_turn()
	fight.end_turn()
	equal(foe.sp, 3, "the usual point once it breaks")


func test_lightning_strikes_the_high_and_the_flying() -> void:
	var source := field_tables()
	source["classes"]["flyer"] = Fixtures.unit_class({"move_type": "flying"})
	var definitions := Fixtures.data(source)
	var fight := Fixtures.battle(PackedStringArray(["h...."]), [
		["fighter", PLAYER, Vector2i(4, 0)], ["fighter", ENEMY, Vector2i(0, 0)],
		["flyer", ENEMY, Vector2i(2, 0)], ["fighter", ENEMY, Vector2i(3, 0)],
	], definitions)
	fight.field.weather = definitions.weather["storm"]
	check(fight.field.is_exposed(Vector2i(0, 0), false), "a hill is exposed")
	check(fight.field.is_exposed(Vector2i(2, 0), true), "so is the air")
	check(not fight.field.is_exposed(Vector2i(3, 0), false), "the plain is not")
	fight.end_turn()
	equal(fight.units[1].hp, fight.units[1].max_hp - 4, "struck on the hill")
	equal(fight.units[2].hp, fight.units[2].max_hp - 4, "struck in the air")
	equal(fight.units[3].hp, fight.units[3].max_hp, "spared on the plain")
	fight.units[1].hp = 2
	fight.end_turn()
	fight.end_turn()
	check(not fight.units[1].is_alive(), "lightning can strike a unit down")
	check(fight.record.lines.any(func(line: Variant) -> bool: return line.text.contains("struck by lightning")), "and is told")


func test_the_enemy_comes_down_off_a_hill_in_a_storm() -> void:
	var fight := battle(["h........"], [["fighter", PLAYER, Vector2i(8, 0)], ["fighter", ENEMY, Vector2i(0, 0)]], "storm")
	var foe := fight.units[1]
	fight.end_turn()
	foe.hp = foe.max_hp
	var threat := ThreatMap.new(fight, ENEMY)
	check(EnemyAI._position_score(fight, foe, Vector2i(0, 0), threat) < EnemyAI._position_score(fight, foe, Vector2i(1, 0), threat),
		"a hill is worse than the plain beside it")
	EnemyAI.take_turn(fight)
	check(not fight.field.is_exposed(foe.cell, false), "off the high ground")


func test_weather_values_are_checked() -> void:
	var source := field_tables()
	source["weather"]["bad"] = {"name": "Bad", "description": "", "lightning": -1, "sp_recovery": -3}
	var broken := GameData.new()
	check(not broken.load_tables(source), "refused")
	check("\n".join(broken.errors).contains("cannot be negative"), "negative values")
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	equal(shipped.weather["heat"].sp_recovery, 0, "the heatwave")
	check(shipped.weather["storm"].lightning > 0, "the thunderstorm")
	equal(shipped.missions["causeway"].weather.id, "storm", "breaks over the causeway")
