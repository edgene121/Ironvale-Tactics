extends "res://tests/case.gd"
## Trading places: the swap effect, its limits, how it is told, and how the
## computer weighs it.

const ActionScorer := preload("res://scripts/ai/action_scorer.gd")
const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const Describe := preload("res://scripts/ui/describe.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const ThreatMap := preload("res://scripts/ai/threat_map.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY

var data: GameData = _data()


static func _tables() -> Dictionary:
	var source := Fixtures.tables()
	source["skills"]["switch"] = Fixtures.skill("ally", [1, 3], [{"type": "swap"}])
	source["skills"]["feint"] = Fixtures.skill("enemy", [1, 1], [Fixtures.damage(50), {"type": "swap"}])
	# Tougher than a fighter, so taking a blow in a friend's place pays.
	source["classes"]["trickster"] = Fixtures.unit_class({
		"skills": {"switch": 1, "feint": 1},
		"base": {"hp": 10, "sp": 10, "attack": 6, "magic": 5, "defense": 5, "resistance": 1, "movement": 3},
	})
	return source


static func _data() -> GameData:
	return Fixtures.data(_tables())


func _skill(unit: Unit, id: String) -> Variant:
	return unit.skills().filter(func(action: Variant) -> bool: return action.id == id)[0]


func test_a_friend_and_the_user_trade_places() -> void:
	var battle := Fixtures.battle(PackedStringArray(["......"]), [
		["trickster", PLAYER, Vector2i(0, 0)], ["fighter", PLAYER, Vector2i(2, 0)], ["fighter", ENEMY, Vector2i(5, 0)],
	], data)
	var trickster := battle.units[0]
	var friend := battle.units[1]
	var forecast := Actions.forecast(battle, trickster, _skill(trickster, "switch"), trickster.cell, friend.cell)
	equal(Describe.outcome(forecast[0]), "Unit 1: trades places", "the forecast says so")
	check(battle.use(trickster, _skill(trickster, "switch"), friend.cell), "used")
	equal(trickster.cell, Vector2i(2, 0), "the user took the friend's place")
	equal(friend.cell, Vector2i(0, 0), "and the friend the user's")
	check(battle.record.lines.any(func(line: Variant) -> bool: return line.text.contains("trade places")), "told")


func test_a_foe_is_struck_and_swapped() -> void:
	var battle := Fixtures.battle(PackedStringArray(["....."]), [
		["trickster", PLAYER, Vector2i(1, 0)], ["fighter", ENEMY, Vector2i(2, 0)],
	], data)
	var trickster := battle.units[0]
	var foe := battle.units[1]
	check(battle.use(trickster, _skill(trickster, "feint"), foe.cell), "used")
	equal(trickster.cell, Vector2i(2, 0), "behind the foe now")
	equal(foe.cell, Vector2i(1, 0), "the foe where the user stood")
	check(foe.hp < foe.max_hp, "and struck")


func test_a_swap_needs_ground_both_can_stand_on() -> void:
	var source := _tables()
	source["terrain"]["w"] = {"name": "Water", "color": "000000", "cost": {"beast": 1}}
	var definitions := Fixtures.data(source)
	var battle := Fixtures.battle(PackedStringArray(["w...."]), [
		["hound", PLAYER, Vector2i(0, 0)], ["trickster", PLAYER, Vector2i(2, 0)],
	], definitions)
	var trickster := battle.units[1]
	var outcome := Actions.forecast(battle, trickster, _skill(trickster, "switch"), trickster.cell, Vector2i(0, 0))[0]
	check(outcome.swapper == null and not outcome.pushed, "the trickster cannot stand in the water")
	battle.units[0].cell = Vector2i(1, 0)
	battle.units[0].add_condition(definitions.statuses["root"], 1, true)
	outcome = Actions.forecast(battle, trickster, _skill(trickster, "switch"), trickster.cell, Vector2i(1, 0))[0]
	check(outcome.swapper == null, "a rooted friend stays put")


func test_swaps_are_only_for_actions_aimed_at_one_unit() -> void:
	var source := _tables()
	source["skills"]["mass_switch"] = Fixtures.skill("cell", [1, 3], [{"type": "swap"}], {"radius": 1})
	var broken := GameData.new()
	check(not broken.load_tables(source), "refused")
	check("\n".join(broken.errors).contains("only actions aimed at one unit can push or swap"), "and why")
	equal(Describe.effect(data.skills["switch"].effects[0]), "Trades places with the target", "described")


func test_the_computer_pulls_a_friend_out_of_danger() -> void:
	var battle := Fixtures.battle(PackedStringArray(["........"]), [
		["fighter", PLAYER, Vector2i(0, 0)],
		["trickster", ENEMY, Vector2i(6, 0)], ["fighter", ENEMY, Vector2i(3, 0)],
	], data)
	battle.end_turn()
	var trickster := battle.units[1]
	var threat := ThreatMap.new(battle, ENEMY)
	var rescue := ActionScorer.score(battle, trickster, _skill(trickster, "switch"), trickster.cell, Vector2i(3, 0), threat)
	battle.units[2].cell = Vector2i(7, 0)
	trickster.cell = Vector2i(5, 0)
	var pointless := ActionScorer.score(battle, trickster, _skill(trickster, "switch"), trickster.cell, Vector2i(7, 0), threat)
	check(rescue > pointless, "a swap that spares a friend is worth more (%s against %s)" % [rescue, pointless])


func test_the_shipped_rogue_learns_shadow_swap() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	var learned: Array = shipped.classes["rogue"].learnset.map(func(entry: Dictionary) -> String: return entry["skill"].id)
	check(learned.has("shadow_swap"), "the rogue's new skill")
