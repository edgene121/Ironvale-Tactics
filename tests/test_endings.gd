extends "res://tests/case.gd"
## Act III's machinery: choices whose roads open only after earlier choices
## or close bonds, branches the road so far decides, and the endings.

const Bonds := preload("res://scripts/bonds.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const Describe := preload("res://scripts/ui/describe.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")

const RouteTests := preload("res://tests/test_route.gd")


## start, a choice of left (setting "lit") or right, then a branch to "bright"
## if "lit" is set or "dark" otherwise, then a choice of "close" (needing Ann
## and Bo at bond rank B) or "far", and the endings "together" (took close, one
## pair at A), "lit" (the flag) and "plain".
static func ending_tables() -> Dictionary:
	var source := Fixtures.tables()
	source["bonds"] = {
		"ranks": [{"name": "C", "points": 10}, {"name": "B", "points": 20}, {"name": "A", "points": 30}],
		"points": {"side_by_side": 1, "shared_kill": 1, "aid": 1},
		"talks": {
			"fighter": {"open": ["a", "b", "c"], "reply": ["a", "b", "c"]},
			"caster": {"open": ["a", "b", "c"], "reply": ["a", "b", "c"]},
		},
	}
	source["missions"] = {
		"start": RouteTests.mission({"deployment": [[0, 0], [1, 0]]}),
		"left": RouteTests.mission({"deployment": [[0, 0], [1, 0]], "sets": ["lit"]}),
		"right": RouteTests.mission({"deployment": [[0, 0], [1, 0]]}),
		"bright": RouteTests.mission({"deployment": [[0, 0], [1, 0]]}),
		"dark": RouteTests.mission({"deployment": [[0, 0], [1, 0]]}),
		"close": RouteTests.mission({"deployment": [[0, 0], [1, 0]]}),
		"far": RouteTests.mission({"deployment": [[0, 0], [1, 0]]}),
	}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter"}, {"name": "Bo", "class": "caster"}],
		"missions": [
			"start",
			{"choice": "Which way?", "options": ["left", "right"]},
			{"branch": [{"mission": "bright", "if": {"flags": ["lit"]}}, "dark"]},
			{"choice": "Together?", "options": [{"mission": "close", "if": {"bond": {"between": ["Ann", "Bo"], "rank": "B"}}}, "far"]},
		],
		"endings": [
			{"id": "together", "name": "Together", "text": "They stayed.", "if": {"took": ["close"], "bonds": {"rank": "A", "pairs": 1}}},
			{"id": "lit", "name": "Lit", "text": "The lamps burned.", "if": {"flags": ["lit"]}},
			{"id": "plain", "name": "Plain", "text": "It ended."},
		],
	}
	return source


var data := Fixtures.data(ending_tables())


func win(campaign: Campaign) -> Campaign.Report:
	var battle := campaign.create_battle()
	for foe in battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	return campaign.finish(battle)


## Plays the campaign to its end along `left_or_right`, with Ann and Bo at
## `bond_points` before the last choice.
func play(left_or_right: String, bond_points: int) -> Campaign:
	var campaign := Campaign.new(data)
	win(campaign)
	campaign.choose(left_or_right)
	win(campaign)
	win(campaign)
	campaign.bonds.restore("Ann", "Bo", bond_points, 0)
	if campaign.needs_choice():
		campaign.choose("close")
	win(campaign)
	return campaign


func test_conditions_are_read() -> void:
	var steps := data.route.steps
	check(steps[2].branch and not steps[2].is_choice(), "a branch asks nothing")
	equal(steps[2].conditions[0].flags, ["lit"] as Array[String], "the branch's flag")
	check(steps[2].conditions[1].is_empty(), "its last road is always open")
	equal(steps[3].conditions[0].pair, ["Ann", "Bo"] as Array[String], "the pair named")
	equal(steps[3].conditions[0].pair_rank, 2, "rank B is the second rank")
	equal(data.route.endings.size(), 3, "three endings")


func test_a_branch_follows_the_flags() -> void:
	var lit := Campaign.new(data)
	win(lit)
	lit.choose("left")
	win(lit)
	check(not lit.needs_choice(), "a branch is not a choice")
	equal(lit.current_mission().id, "bright", "the flag leads to the bright road")
	var unlit := Campaign.new(data)
	win(unlit)
	unlit.choose("right")
	win(unlit)
	equal(unlit.current_mission().id, "dark", "and without it, the other")
	win(unlit)
	equal(unlit.taken[2], "dark", "the road taken is remembered")


func test_a_road_opens_only_to_close_friends() -> void:
	var campaign := Campaign.new(data)
	win(campaign)
	campaign.choose("right")
	win(campaign)
	win(campaign)
	check(not campaign.needs_choice(), "with one road open there is nothing to choose")
	equal(campaign.current_mission().id, "far", "the open road is taken")
	check(not campaign.choose("close"), "the closed one cannot be chosen")
	campaign.bonds.restore("Ann", "Bo", 20, 0)
	check(campaign.needs_choice(), "at rank B the other road opens")
	equal(campaign.choices().size(), 2, "both are offered")
	check(campaign.choose("close"), "and can be taken")
	var needs := data.route.steps[3].conditions[0].describe(campaign.bonds.rank_name)
	equal(needs, "Ann and Bo at bond rank B", "the condition in words")


func test_the_first_ending_that_holds_is_reached() -> void:
	equal(play("left", 30).ending().id, "together", "the closest company ends together")
	equal(play("left", 20).ending().id, "lit", "rank B is not enough for that, but the flag counts")
	equal(play("right", 0).ending().id, "plain", "otherwise the plain ending")
	var unfinished := Campaign.new(data)
	check(unfinished.ending() == null, "no ending before the end")


func test_the_ending_is_fixed_when_the_last_mission_is_won() -> void:
	var campaign := play("left", 30)
	campaign.bonds.forget("Bo")
	equal(campaign.ending().id, "together", "later changes do not rewrite it")


func test_endings_survive_a_save() -> void:
	var campaign := play("right", 0)
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign)))
	equal(encoded["campaign"]["ending"], "plain", "saved")
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.errors, [] as Array[String], "loads")
	equal(loaded.campaign.ending().id, "plain", "restored")
	encoded["campaign"]["ending"] = "nonsense"
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "an unknown ending is refused")


func test_a_finished_campaign_from_an_older_save_works_out_its_ending() -> void:
	var campaign := play("left", 0)
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign)))
	encoded["version"] = 4
	encoded["campaign"].erase("ending")
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.errors, [] as Array[String], "loads")
	equal(loaded.campaign.ending().id, "lit", "the ending the company would have reached")
	var unfinished := SaveGame.encode(Campaign.new(data))
	unfinished["campaign"]["ending"] = "plain"
	check(not SaveGame.new(data).decode(JSON.parse_string(JSON.stringify(unfinished))).errors.is_empty(), "an unfinished campaign has no ending")


func test_the_epilogue_names_each_hero_and_their_closest_friend() -> void:
	var campaign := play("left", 30)
	var lines := Describe.epilogue(campaign)
	equal(lines.size(), 2, "a line per hero")
	check(lines[0].begins_with("Ann") and lines[0].contains("close to Bo") and lines[0].ends_with("(bond A)."), "Ann stayed close to Bo")
	campaign.bonds = Bonds.new(data.bond_rules)
	check(Describe.epilogue(campaign)[1].contains("alone"), "without bonds, alone")


func test_broken_roads_and_endings_are_reported() -> void:
	var cases := {
		"needs no condition": func(source: Dictionary) -> void:
			source["campaign"]["missions"][2] = {"branch": ["dark", {"mission": "bright", "if": {"flags": ["lit"]}}]},
		"one mission must be open": func(source: Dictionary) -> void:
			source["campaign"]["missions"][1] = {"choice": "?", "options": [
				{"mission": "left", "if": {"heroes": 1}}, {"mission": "right", "if": {"heroes": 2}},
			]},
		"not a mission of an earlier step": func(source: Dictionary) -> void:
			source["campaign"]["missions"][1]["options"][0] = {"mission": "left", "if": {"took": ["far"]}},
		"'rank' must be one of": func(source: Dictionary) -> void:
			source["campaign"]["endings"][0]["if"]["bonds"]["rank"] = "S",
		"the last ending is reached when no other is": func(source: Dictionary) -> void:
			source["campaign"]["endings"][2]["if"] = {"flags": ["lit"]},
		"two endings are called 'lit'": func(source: Dictionary) -> void:
			source["campaign"]["endings"][0]["id"] = "lit",
		"'between' must name two heroes": func(source: Dictionary) -> void:
			source["campaign"]["missions"][3]["options"][0]["if"]["bond"]["between"] = ["Ann"],
	}
	for expected: String in cases:
		var source := ending_tables()
		cases[expected].call(source)
		var broken := GameData.new()
		check(not broken.load_tables(source), "refused: " + expected)
		check("\n".join(broken.errors).contains(expected), "explains: " + expected)


func test_act_three_follows_the_road_through_acts_one_and_two() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	var steps := shipped.route.steps
	var campaign := Campaign.new(shipped)
	campaign.progress = 11
	campaign.taken.assign(["ford", "marsh", "watchtower", "pass", "keep", "crossroads", "bridge", "abbey", "woods", "stair", "spire"])
	equal(campaign.current_act().name, "Act III: The Hollow Crown", "act III begins")
	equal(campaign.current_mission().id, "harbor", "without the mines sealed, only the harbour is open")
	campaign.taken[6] = "mines"
	check(campaign.needs_choice(), "sealing the mines opens the barrows")
	campaign.choose("barrows")
	campaign.progress = 12
	equal(campaign.current_mission().id, "pyre", "nobody came for Ashford: the pyres")
	campaign.taken[8] = "village"
	equal(campaign.current_mission().id, "ashford", "Ashford freed stands with the company")
	campaign.taken.append("ashford")
	campaign.progress = 13
	equal(campaign.current_mission().id, "causeway", "the vault stays shut to strangers")
	var heroes := campaign.roster
	campaign.bonds.restore(heroes[0].name, heroes[1].name, 50, 0)
	campaign.bonds.restore(heroes[1].name, heroes[2].name, 50, 0)
	check(campaign.needs_choice(), "two bonds at rank B open it")
	equal(steps[14].options[0].id, "throne", "the throne comes last")
	equal(shipped.route.endings.size(), 3, "three endings")
