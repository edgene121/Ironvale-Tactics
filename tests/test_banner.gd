extends "res://tests/case.gd"
## Auras: a bearer renews its condition on allies within reach at the start of
## each of its side's turns, and the enemy places bearers among their friends.

const Battle := preload("res://scripts/battle.gd")
const Describe := preload("res://scripts/ui/describe.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY

var data: GameData = _data()


static func _tables() -> Dictionary:
	var source := Fixtures.tables()
	source["statuses"]["rallied"] = Fixtures.status({"duration": 1, "modifiers": {"attack": 2}})
	source["classes"]["bearer"] = Fixtures.unit_class({"aura": {"status": "rallied", "radius": 2}})
	return source


static func _data() -> GameData:
	return Fixtures.data(_tables())


## A bearer and two allies on the enemy side, one near and one far, with a
## hero well away; the turn is handed to the enemy.
func _rally() -> Battle:
	var battle := Fixtures.battle(PackedStringArray(["..........", ".........."]), [
		["fighter", PLAYER, Vector2i(0, 0)],
		["bearer", ENEMY, Vector2i(6, 0)],
		["fighter", ENEMY, Vector2i(7, 1)],
		["fighter", ENEMY, Vector2i(9, 1)],
	], data)
	battle.end_turn()
	return battle


func test_a_bearer_rallies_allies_within_reach() -> void:
	var battle := _rally()
	var near := battle.units[2]
	var far := battle.units[3]
	check(near.condition_of("rallied") != null, "an ally two cells away is rallied")
	check(far.condition_of("rallied") == null, "one four cells away is not")
	check(battle.units[1].condition_of("rallied") == null, "the bearer does not rally itself")
	check(battle.units[0].condition_of("rallied") == null, "nor the other side")
	equal(near.attack, battle.units[0].attack + 2, "the condition raises attack")


func test_the_rally_lasts_through_the_other_side_and_is_renewed() -> void:
	var battle := _rally()
	var near := battle.units[2]
	battle.end_turn()
	check(near.condition_of("rallied") != null, "kept while the heroes act")
	battle.units[1].cell = Vector2i(2, 0)
	battle.end_turn()
	check(near.condition_of("rallied") != null, "it fades only at the end of the side's next turn")
	battle.end_turn()
	check(near.condition_of("rallied") == null, "gone once the bearer is away")


func test_a_stunned_or_fallen_bearer_rallies_nobody() -> void:
	var battle := Fixtures.battle(PackedStringArray(["........"]), [
		["fighter", PLAYER, Vector2i(0, 0)],
		["bearer", ENEMY, Vector2i(5, 0)],
		["fighter", ENEMY, Vector2i(6, 0)],
		["bearer", ENEMY, Vector2i(7, 0)],
	], data)
	battle.units[1].add_condition(data.statuses["stun"], 1, false)
	battle.units[3].hp = 0
	battle.end_turn()
	check(battle.units[2].condition_of("rallied") == null, "nobody rallies")


func test_the_enemy_keeps_a_bearer_among_its_friends() -> void:
	var battle := Fixtures.battle(PackedStringArray(["...........", "...........", "..........."]), [
		["fighter", PLAYER, Vector2i(0, 0)],
		["bearer", ENEMY, Vector2i(10, 2)],
		["fighter", ENEMY, Vector2i(6, 0)],
		["fighter", ENEMY, Vector2i(6, 2)],
	], data)
	battle.end_turn()
	var threat := EnemyAI.ThreatMap.new(battle, ENEMY)
	var bearer := battle.units[1]
	var among := EnemyAI._position_score(battle, bearer, Vector2i(7, 1), threat)
	var apart := EnemyAI._position_score(battle, bearer, Vector2i(10, 1), threat)
	check(among > apart, "a cell reaching both friends is worth more (%s against %s)" % [among, apart])
	var plain := EnemyAI._position_score(battle, battle.units[2], Vector2i(7, 1), threat)
	equal(plain, EnemyAI._position_score(battle, battle.units[2], Vector2i(10, 1), threat), "no matter to a unit without an aura")


func test_auras_are_checked_and_described() -> void:
	var source := _tables()
	source["classes"]["bearer"]["aura"] = {"status": "glory", "radius": 0}
	var broken := GameData.new()
	check(not broken.load_tables(source), "refused")
	var text := "\n".join(broken.errors)
	check(text.contains("unknown aura status 'glory'"), "an unknown status")
	check(text.contains("at least 1 cell"), "a reach of nothing")
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	var bearer: Variant = shipped.classes["standard_bearer"]
	equal(bearer.aura.id, "rallied", "the shipped standard bearer rallies")
	check("\n".join(Describe.class_sheet(bearer)).contains("Rallies allies within 2 cells"), "and says so")
	check(shipped.missions["causeway"].enemies.any(func(spawn: Variant) -> bool:
		return spawn.character.class_def == bearer
	), "one holds the causeway")
