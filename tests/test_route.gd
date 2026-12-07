extends "res://tests/case.gd"
## Branching routes, campaign flags, and the foes that came with act II:
## draining, summoning and bosses that rise again.

const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY


static func mission(extra := {}) -> Dictionary:
	var entry := {
		"name": "M", "briefing": "", "map": ["......"], "deployment": [[0, 0]],
		"enemies": [{"class": "fighter", "at": [5, 0]}], "objective": {"type": "rout"},
	}
	entry.merge(extra, true)
	return entry


## start, then a choice of left (which sets "left_taken") or right, then an end
## mission whose second foe stays away once the left road was taken.
static func route_data() -> GameData:
	var source := Fixtures.tables()
	source["skills"]["leech"] = Fixtures.skill("enemy", [1, 1], [Fixtures.damage(100, "physical", {"drain": 50})])
	source["skills"]["call"] = Fixtures.skill("cell", [1, 1], [{"type": "summon", "class": "minion", "limit": 1}])
	source["classes"]["vampire"] = Fixtures.unit_class({"skills": {"leech": 1, "call": 1}})
	source["classes"]["minion"] = Fixtures.unit_class({"base": {
		"hp": 4, "sp": 0, "attack": 3, "magic": 0, "defense": 0, "resistance": 0, "movement": 3,
	}})
	source["missions"] = {
		"start": mission(),
		"left": mission({"sets": ["left_taken"]}),
		"right": mission(),
		"end": mission({"enemies": [
			{"class": "fighter", "at": [5, 0]},
			{"class": "fighter", "at": [4, 0], "unless": "left_taken"},
		]}),
	}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter"}],
		"missions": ["start", {"choice": "Which way?", "options": ["left", "right"]}, "end"],
		"acts": [{"name": "One", "start": 0}, {"name": "Two", "intro": "Onward.", "start": 1}],
	}
	return Fixtures.data(source)


var data := route_data()


func win(campaign: Campaign) -> Campaign.Report:
	var battle := campaign.create_battle()
	for foe in battle.living(ENEMY):
		foe.hp = 0
	return campaign.finish(battle)


func test_a_choice_waits_for_the_player() -> void:
	var campaign := Campaign.new(data)
	equal(campaign.current_mission().id, "start", "first mission")
	check(not campaign.needs_choice(), "nothing to choose yet")
	win(campaign)
	check(campaign.needs_choice(), "the road forks")
	check(campaign.current_mission() == null, "no mission until one is chosen")
	check(not campaign.choose("end"), "only an option of this step")
	check(campaign.choose("left"), "chosen")
	check(not campaign.choose("right"), "final once made")
	equal(campaign.current_mission().id, "left", "the chosen mission")
	win(campaign)
	equal(campaign.taken, ["start", "left"] as Array[String], "the road so far")
	equal(campaign.current_mission().id, "end", "and the one ahead")


func test_flags_keep_foes_away() -> void:
	var campaign := Campaign.new(data)
	win(campaign)
	campaign.choose("right")
	win(campaign)
	equal(campaign.create_battle().living(ENEMY).size(), 2, "the right road leaves both foes")
	var other := Campaign.new(data)
	win(other)
	other.choose("left")
	win(other)
	check(other.flags().has("left_taken"), "the flag is set")
	equal(other.create_battle().living(ENEMY).size(), 1, "the left road kept one away")


func test_acts_follow_the_steps() -> void:
	var campaign := Campaign.new(data)
	equal(campaign.current_act().name, "One", "the first act")
	win(campaign)
	equal(campaign.current_act().name, "Two", "the second")
	equal(data.route.act_of(2).intro, "Onward.", "with its introduction")


func test_route_mistakes_are_reported() -> void:
	var source := Fixtures.tables()
	source["missions"] = {"a": mission(), "b": mission()}
	source["campaign"] = {
		"party": [{"name": "Ann", "class": "fighter"}],
		"missions": ["a", {"choice": "Alone", "options": ["b"]}, "a", "nowhere"],
		"acts": [{"name": "Late", "start": 1}],
	}
	var broken := GameData.new()
	check(not broken.load_tables(source), "rejected")
	var report := "\n".join(broken.errors)
	check(report.contains("a choice needs at least two missions"), "a lonely choice")
	check(report.contains("mission 'a' appears twice"), "repeated mission")
	check(report.contains("unknown mission 'nowhere'"), "unknown mission")
	check(report.contains("the first act must start at step 0"), "acts cover the start")


func test_the_route_is_saved() -> void:
	var campaign := Campaign.new(data)
	win(campaign)
	campaign.choose("left")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign)))
	var loaded := SaveGame.new(data).decode(saved)
	equal(loaded.errors, [] as Array[String], "reads back")
	equal(loaded.campaign.current_mission().id, "left", "the choice is remembered")
	saved["campaign"]["route"] = ["start", "end"]
	check(not SaveGame.new(data).decode(saved).errors.is_empty(), "a wrong mission for the step is refused")
	saved["campaign"].erase("route")
	saved["campaign"]["progress"] = 2
	var old := SaveGame.new(data).decode(saved)
	check("\n".join(old.errors).contains("route through step 2 is missing"), "a passed choice must be recorded")


func vampire_battle() -> Battle:
	var battle := Fixtures.battle(
		["......"], [["fighter", PLAYER, Vector2i(0, 0)], ["vampire", ENEMY, Vector2i(1, 0)]], data
	)
	battle.end_turn()
	return battle


func skill(unit: Unit, id: String) -> Variant:
	return unit.skills().filter(func(entry: Variant) -> bool: return entry.id == id)[0]


func test_draining_heals_the_actor_by_half_the_harm() -> void:
	var battle := vampire_battle()
	var vampire := battle.units[1]
	vampire.hp = 2
	var outcome := Actions.forecast(battle, vampire, skill(vampire, "leech"), vampire.cell, Vector2i.ZERO)[0]
	equal(outcome.damage, 4, "six attack against two defense")
	equal(outcome.drained, 2, "half of it drained")
	battle.use(vampire, skill(vampire, "leech"), Vector2i.ZERO)
	equal(vampire.hp, 4, "the vampire recovers")


func test_draining_takes_no_more_than_the_victim_has() -> void:
	var battle := vampire_battle()
	battle.units[0].hp = 1
	var vampire := battle.units[1]
	var outcome := Actions.forecast(battle, vampire, skill(vampire, "leech"), vampire.cell, Vector2i.ZERO)[0]
	equal(outcome.drained, 0, "half of one hit point rounds down")


func test_summoning_fills_an_empty_cell_up_to_the_limit() -> void:
	var battle := vampire_battle()
	var vampire := battle.units[1]
	var call: Variant = skill(vampire, "call")
	check(not Actions.can_target(battle, vampire, call, vampire.cell, Vector2i.ZERO), "not on a unit")
	check(battle.use(vampire, call, Vector2i(2, 0)), "summons")
	var minion := battle.unit_at(Vector2i(2, 0))
	check(minion != null and minion.team == ENEMY, "a minion on the vampire's side")
	check(minion.summoner == vampire and minion.has_acted, "bound to it, and waiting for its next turn")
	vampire.reset_turn()
	equal(battle.why_unusable(vampire, call), "Too many summoned", "one at a time")


func test_summons_crumble_with_their_summoner() -> void:
	var battle := vampire_battle()
	var vampire := battle.units[1]
	battle.use(vampire, skill(vampire, "call"), Vector2i(2, 0))
	battle.end_turn()
	vampire.hp = 1
	battle.attack(battle.units[0], vampire)
	check(not vampire.is_alive(), "the vampire falls")
	equal(battle.living(ENEMY).size(), 0, "and its minion with it")
	check(battle.is_over(), "which wins the battle")


func test_the_computer_summons_when_it_pays() -> void:
	var battle := Fixtures.battle(
		["........"], [["fighter", PLAYER, Vector2i(0, 0)], ["vampire", ENEMY, Vector2i(7, 0)]], data
	)
	battle.units[1].behavior = "hold"
	battle.end_turn()
	EnemyAI.take_turn(battle)
	equal(battle.living(ENEMY).size(), 2, "with nothing in reach, it calls up help")


func test_a_boss_rises_in_its_next_form() -> void:
	var battle := Fixtures.battle(
		["...."], [["fighter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(1, 0)]], data
	)
	var boss := battle.units[1]
	boss.is_leader = true
	battle.objective.kind = "defeat_leader"
	var form := Fixtures.Character.new("Boss", data.classes["vampire"], 3)
	boss.phases.append(Unit.Phase.new(form, "It rises!"))
	boss.add_condition(data.statuses["poison"], 2, false)
	boss.hp = 1
	var messages: Array[String] = []
	battle.message.connect(func(text: String) -> void: messages.append(text))
	var forecast := Actions.forecast(battle, battle.units[0], battle.units[0].attack_action(), Vector2i.ZERO, boss.cell)
	check(forecast[0].kills, "the blow would fell it")
	battle.attack(battle.units[0], boss)
	check(boss.is_alive() and boss.hp == boss.max_hp, "it rises at full health")
	equal(boss.character.class_def.id, "vampire", "in its new form")
	check(boss.conditions.is_empty(), "free of what ailed it")
	check(messages.has("It rises!"), "announced")
	check(not battle.is_over(), "the leader still stands")
	boss.hp = 1
	battle.end_turn()
	battle.end_turn()
	battle.attack(battle.units[0], boss)
	check(battle.is_over(), "the last form falls for good")


func test_phases_and_summons_are_saved() -> void:
	var source := Fixtures.tables()
	source["skills"]["call"] = Fixtures.skill("cell", [1, 1], [{"type": "summon", "class": "fighter"}])
	source["classes"]["vampire"] = Fixtures.unit_class({"skills": {"call": 1}})
	source["missions"] = {"boss": mission({
		"map": ["........"],
		"enemies": [{
			"class": "vampire", "at": [6, 0], "leader": true,
			"phases": [{"class": "fighter", "level": 4, "announce": "Again!"}],
		}],
		"objective": {"type": "defeat_leader"},
	})}
	source["campaign"] = {"party": [{"name": "Ann", "class": "fighter"}], "missions": ["boss"]}
	var own := Fixtures.data(source)
	var campaign := Campaign.new(own)
	var battle := campaign.create_battle()
	var boss := battle.units[1]
	equal(boss.phases.size(), 1, "the boss has a second form")
	equal(boss.phases[0].character.name, boss.name, "named like the first")
	battle.end_turn()
	battle.use(boss, boss.skills()[0], Vector2i(5, 0))
	battle.end_turn()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign, battle)))
	var loaded := SaveGame.new(own).decode(saved)
	equal(loaded.errors, [] as Array[String], "reads back")
	var units := loaded.battle.units
	equal(units[1].phases.size(), 1, "the form to come")
	equal(units[1].phases[0].announcement, "Again!", "and its words")
	check(units[2].summoner == units[1], "the summoned remember their master")
	saved["battle"]["units"][2]["summoner"] = 2
	check(not SaveGame.new(own).decode(saved).errors.is_empty(), "nobody summons themselves")


func test_summon_mistakes_are_reported() -> void:
	var source := Fixtures.tables()
	source["skills"]["bad_call"] = Fixtures.skill("cell", [1, 1], [{"type": "summon", "class": "dragon"}])
	source["skills"]["busy_call"] = Fixtures.skill(
		"cell", [1, 1], [{"type": "summon", "class": "fighter"}, Fixtures.damage(100)]
	)
	var broken := GameData.new()
	check(not broken.load_tables(source), "rejected")
	var report := "\n".join(broken.errors)
	check(report.contains("cannot summon unknown class 'dragon'"), "unknown class")
	check(report.contains("a summoning targets one cell and does nothing else"), "summons stand alone")


func test_the_shipped_finale_has_a_two_form_boss() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	var leaders: Array = shipped.missions["spire"].enemies.filter(func(spawn: Variant) -> bool: return spawn.is_leader)
	equal(leaders.size(), 1, "one leader")
	equal(leaders[0].phases.size(), 1, "with a second form")
	equal(shipped.route.acts.size(), 3, "three acts")
	equal(shipped.route.steps.filter(func(step: Variant) -> bool: return step.is_choice()).size(), 4, "four choices")
	equal(shipped.route.steps.filter(func(step: Variant) -> bool: return step.branch).size(), 1, "one branch")
	var heralds: Array = shipped.missions["throne"].enemies.filter(func(spawn: Variant) -> bool: return spawn.is_leader)
	equal(heralds[0].phases.size(), 1, "the last boss has a second form too")
