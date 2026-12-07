extends "res://tests/case.gd"
## Camp conversations: reading them, hearing them through, the flags and
## bond points their choices give, interludes, saving, and portraits.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const DialogueDef := preload("res://scripts/data/dialogue_def.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Portrait := preload("res://scripts/ui/portrait.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Talk := preload("res://scripts/campaign/talk.gd")
const Unit := preload("res://scripts/unit.gd")

const Endings := preload("res://tests/test_endings.gd")


## The endings campaign, with a bond talk for Ann and Bo at rank C whose kind
## answer adds 5 points, and an interlude at step 1 that can set "lit" (which
## also opens the "bright" branch) once Ann and Bo have any bond.
static func dialogue_tables() -> Dictionary:
	var source := Endings.ending_tables()
	source["dialogue"] = {
		"portraits": {"Ann": {"skin": "f0c8a0", "hair": "402010", "style": "braid", "clothes": "3d5a80", "scar": true}},
		"conversations": {
			"ann_bo_c": {"title": "Ann and Bo", "bond": {"between": ["Bo", "Ann"], "rank": "C"}, "beats": [
				{"speaker": "Ann", "text": "Well fought.", "choices": [
					{"text": "Kindly", "next": 1, "bond": 5}, {"text": "Coldly", "next": -1},
				]},
				{"speaker": "Bo", "text": "And you.", "next": -1},
			]},
			"fireside": {"title": "Fireside", "step": 1, "if": {"bonds": {"rank": "C", "pairs": 1}}, "beats": [
				{"speaker": "Ann", "text": "Light the lamps?", "choices": [
					{"text": "Yes", "next": 1, "set": "lit"}, {"text": "No", "next": 2},
				]},
				{"speaker": "Bo", "text": "Bright, then.", "next": -1},
				{"speaker": "Bo", "text": "Dark, then.", "next": -1},
			]},
		},
	}
	return source


var data := Fixtures.data(dialogue_tables())


func win(campaign: Campaign) -> void:
	var battle := campaign.create_battle()
	for foe in battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	campaign.finish(battle)


func test_conversations_are_read() -> void:
	var talk: DialogueDef.Conversation = data.dialogue.conversations["ann_bo_c"]
	check(talk.is_bond_talk(), "a bond talk")
	equal(talk.rank, 1, "at rank C")
	equal(talk.beats[0].choices[0].bond, 5, "a choice's bond points")
	var fireside: DialogueDef.Conversation = data.dialogue.conversations["fireside"]
	equal(fireside.step, 1, "an interlude from step 1")
	equal(fireside.flags(), ["lit"] as Array[String], "it can set a flag")
	check(data.dialogue.bond_talk("Ann", "Bo", 1) == talk, "found by its pair")
	check(data.dialogue.bond_talk("Ann", "Bo", 2) == null, "but only at its rank")
	equal(data.dialogue.portraits["Ann"].style, "braid", "portraits are read")


func test_a_hearing_follows_the_choices() -> void:
	var hearing := Talk.new(data.dialogue.conversations["fireside"])
	check(not hearing.advance(), "a beat with choices waits for one")
	check(not hearing.choose(5), "only the choices on offer")
	check(hearing.choose(0), "chosen")
	equal(hearing.flags, ["lit"] as Array[String], "the flag is set")
	equal(hearing.beat().text, "Bright, then.", "the talk goes on that way")
	check(hearing.advance() and hearing.is_over(), "and ends")
	var again: Talk = Talk.replay(data.dialogue.conversations["fireside"], [1] as Array[int])
	check(again != null and again.flags.is_empty(), "replaying the other road sets nothing")
	check(Talk.replay(data.dialogue.conversations["fireside"], [] as Array[int]) == null, "an unfinished road does not replay")
	check(Talk.replay(data.dialogue.conversations["fireside"], [0, 0] as Array[int]) == null, "nor does one with choices to spare")


func test_a_written_bond_talk_replaces_the_class_lines() -> void:
	var campaign := Campaign.new(data)
	campaign.bonds.restore("Ann", "Bo", 10, 0)
	var pair: Variant = campaign.bonds.pair("Ann", "Bo")
	var talk := campaign.next_bond_talk(pair)
	equal(talk.id, "ann_bo_c", "the written talk")
	var hearing := Talk.new(talk)
	hearing.choose(0)
	hearing.advance()
	check(campaign.finish_talk(hearing, pair), "heard")
	equal(pair.heard, 1, "the pair moves on")
	equal(pair.points, 15, "closer for the kind word")
	equal(campaign.talks["ann_bo_c"], [0] as Array[int], "the choice is kept")
	campaign.bonds.restore("Ann", "Bo", 20, 1)
	var plain := campaign.next_bond_talk(campaign.bonds.pair("Ann", "Bo"))
	equal(plain.beats.size(), 2, "without a written talk, the classes' two lines")
	equal(plain.beats[0].text, "b", "as bonds.json has them")
	check(plain.beats[1].next == -1 and plain.beats[0].next == 1, "one after the other")


func test_bond_points_never_pass_the_top_rank() -> void:
	var campaign := Campaign.new(data)
	campaign.bonds.restore("Ann", "Bo", 29, 0)
	var pair: Variant = campaign.bonds.pair("Ann", "Bo")
	var hearing: Talk = Talk.replay(campaign.next_bond_talk(pair), [0] as Array[int])
	campaign.finish_talk(hearing, pair)
	equal(pair.points, 30, "capped at rank A's points")


func test_an_interlude_waits_for_its_step_and_condition() -> void:
	var campaign := Campaign.new(data)
	check(campaign.interludes_due().is_empty(), "not before step 1")
	win(campaign)
	check(campaign.interludes_due().is_empty(), "nor before Ann and Bo have a bond")
	campaign.bonds.restore("Ann", "Bo", 10, 0)
	equal(campaign.interludes_due().size(), 1, "then it is due")
	var hearing: Talk = Talk.replay(campaign.interludes_due()[0], [0] as Array[int])
	check(campaign.finish_talk(hearing), "heard")
	check(campaign.interludes_due().is_empty(), "only once")
	check(campaign.flags().has("lit"), "its flag counts like a mission's")
	campaign.choose("right")
	win(campaign)
	equal(campaign.current_mission().id, "bright", "and the branch follows it")


func test_an_unfinished_talk_changes_nothing() -> void:
	var campaign := Campaign.new(data)
	var hearing := Talk.new(data.dialogue.conversations["fireside"])
	check(not campaign.finish_talk(hearing), "refused")
	check(campaign.talks.is_empty(), "nothing kept")


func test_choices_survive_a_save() -> void:
	var campaign := Campaign.new(data)
	win(campaign)
	campaign.bonds.restore("Ann", "Bo", 10, 0)
	campaign.finish_talk(Talk.replay(campaign.interludes_due()[0], [0] as Array[int]))
	var encoded: Variant = JSON.parse_string(JSON.stringify(SaveGame.encode(campaign)))
	var loaded := SaveGame.new(data).decode(encoded)
	equal(loaded.errors, [] as Array[String], "loads")
	check(loaded.campaign.flags().has("lit"), "the flag is back")
	encoded["campaign"]["talks"]["fireside"] = [3]
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "choices that do not fit are refused")
	encoded["campaign"]["talks"] = {"nonsense": []}
	check(not SaveGame.new(data).decode(encoded).errors.is_empty(), "so are unknown conversations")
	encoded["campaign"].erase("talks")
	encoded["version"] = 6
	equal(SaveGame.new(data).decode(encoded).errors, [] as Array[String], "saves from before conversations load")


func test_made_up_portraits_are_steady() -> void:
	var first := Portrait.made_up("Mercenary Joe")
	var again := Portrait.made_up("Mercenary Joe")
	equal(first.skin, again.skin, "the same skin")
	equal(first.style, again.style, "and hair")
	check(DialogueDef.HAIR.has(first.style), "a style the portrait can draw")
	var shown := Portrait.new(null, "Ann")
	check(shown.face != null, "anyone gets a face")
	shown.free()


func test_broken_conversations_are_reported() -> void:
	var cases := {
		"goes round in a circle": func(talks: Dictionary) -> void:
			talks["fireside"]["beats"][1]["next"] = 0,
		"can never be reached": func(talks: Dictionary) -> void:
			talks["ann_bo_c"]["beats"][0]["choices"][0]["next"] = -1,
		"either a bond talk or an interlude": func(talks: Dictionary) -> void:
			talks["fireside"].erase("step"),
		"a single choice is no choice": func(talks: Dictionary) -> void:
			talks["fireside"]["beats"][0]["choices"].pop_back(),
		"'next' must be a beat": func(talks: Dictionary) -> void:
			talks["fireside"]["beats"][2]["next"] = 9,
		"cannot take bond points away": func(talks: Dictionary) -> void:
			talks["ann_bo_c"]["beats"][0]["choices"][1]["bond"] = -3,
		"'Cy' is not a hero of the campaign": func(talks: Dictionary) -> void:
			talks["ann_bo_c"]["bond"]["between"] = ["Ann", "Cy"],
		"the campaign has no step 9": func(talks: Dictionary) -> void:
			talks["fireside"]["step"] = 9,
		"two talks at one rank": func(talks: Dictionary) -> void:
			talks["again"] = talks["ann_bo_c"].duplicate(true),
	}
	for expected: String in cases:
		var source := dialogue_tables()
		cases[expected].call(source["dialogue"]["conversations"])
		var broken := GameData.new()
		check(not broken.load_tables(source), "refused: " + expected)
		check("\n".join(broken.errors).contains(expected), "explains: " + expected)


func test_the_shipped_conversations() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	for hero in ["Aldric", "Brenna", "Corin", "Dessa", "Edric", "Fenn"]:
		check(shipped.dialogue.portraits.has(hero), "%s has a portrait" % hero)
	equal(shipped.dialogue.interludes().size(), 3, "three interludes")
	var bond_talks: Array = shipped.dialogue.conversations.values().filter(func(talk: Variant) -> bool: return talk.is_bond_talk())
	check(bond_talks.size() >= 4, "several written bond talks")
	var flags := shipped.dialogue.all_flags()
	for flag in ["honoured_dead", "scouts_ahead", "watch_sworn"]:
		check(flags.has(flag), "a choice can set %s" % flag)
