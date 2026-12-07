extends "res://tests/case.gd"
## The battle record: replays, the turn log and the tallies behind the report.

const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const BattleLog := preload("res://scripts/battle_log.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const Replay := preload("res://scripts/replay.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAYER := Unit.Team.PLAYER
const ENEMY := Unit.Team.ENEMY


func skirmish() -> Battle:
	return Fixtures.battle(["........", "..f.....", "........"], [
		["fighter", PLAYER, Vector2i(0, 0)], ["caster", PLAYER, Vector2i(0, 1)],
		["fighter", ENEMY, Vector2i(7, 0)], ["shooter", ENEMY, Vector2i(7, 2)],
	])


## The computer plays both sides until someone wins or time runs out.
func play_out(battle: Battle) -> void:
	for _turn in 30:
		if battle.is_over():
			return
		EnemyAI.take_turn(battle)
		battle.end_turn()


## Where every unit is and how it fares.
func state(battle: Battle) -> Array:
	var result := []
	for unit in battle.units:
		result.append([unit.name, unit.cell, unit.hp, unit.sp, unit.has_acted])
	return result


func test_a_battle_replays_to_the_same_end() -> void:
	var battle := skirmish()
	play_out(battle)
	check(battle.is_over(), "the battle was decided")
	var replay := Replay.new(battle.record)
	check(state(replay.battle) != state(battle), "the replay starts at the beginning")
	while not replay.is_finished():
		check(replay.step(), "order %d is accepted" % replay.next)
	check(not replay.broken, "nothing refused")
	equal(state(replay.battle), state(battle), "the same end")
	equal(replay.battle.winner(), battle.winner(), "the same winner")
	equal(replay.battle.turn, battle.turn, "on the same turn")


func test_taking_a_move_back_is_replayed() -> void:
	var battle := skirmish()
	var hero := battle.units[0]
	battle.move(hero, Vector2i(2, 0))
	battle.undo_move(hero)
	battle.move(hero, Vector2i(1, 1))
	battle.wait(hero)
	var kinds := battle.record.commands.map(func(command: Variant) -> String: return command.kind)
	equal(kinds, ["move", "undo", "move", "wait"], "every order is kept")
	var replay := Replay.new(battle.record)
	while replay.step():
		pass
	equal(replay.battle.units[0].cell, Vector2i(1, 1), "ends where it ended")
	equal(battle.unit_tally(hero).distance, 2, "only the move that stood is walked")


func test_the_starting_state_is_kept_apart() -> void:
	var battle := skirmish()
	battle.move(battle.units[0], Vector2i(1, 0))
	var start: Battle = battle.record.start
	equal(start.units[0].cell, Vector2i(0, 0), "the start is before the first order")
	battle.units[2].hp = 1
	equal(start.units[2].hp, start.units[2].max_hp, "later harm does not reach it")
	check(start.units[0].character != battle.units[0].character, "characters are copies")


func test_a_record_that_breaks_the_rules_stops() -> void:
	var battle := skirmish()
	battle.move(battle.units[0], Vector2i(1, 0))
	battle.record.add_command(BattleLog.Command.new("move", 0, Vector2i(7, 2)))
	var replay := Replay.new(battle.record)
	check(replay.step(), "the real move")
	check(not replay.step(), "a move onto a foe is refused")
	check(replay.broken and replay.is_finished(), "and the replay stops there")


func test_summoned_units_and_their_masters_are_copied() -> void:
	var battle := skirmish()
	var thrall := Unit.new(battle.units[3].character.clone(), ENEMY, Vector2i(6, 1))
	thrall.summoner = battle.units[3]
	battle.add_unit(thrall)
	var copy: Battle = battle.snapshot()
	check(copy.units[4].summoner == copy.units[3], "linked to the copied master")


func test_the_tally_follows_the_fighting() -> void:
	var battle := Fixtures.battle(["...."], [
		["fighter", PLAYER, Vector2i(0, 0)], ["caster", PLAYER, Vector2i(2, 0)],
		["fighter", ENEMY, Vector2i(1, 0)],
	])
	var hero := battle.units[0]
	var healer := battle.units[1]
	var foe := battle.units[2]
	foe.hp = 5
	hero.hp = 4
	check(battle.attack(hero, foe), "struck")
	var mend: Variant = healer.skills().filter(func(skill: Variant) -> bool: return skill.id == "mend")[0]
	check(battle.use(healer, mend, hero.cell), "mended")
	var struck := battle.unit_tally(hero)
	equal(struck.damage_dealt, 4, "four damage")
	equal(battle.unit_tally(foe).damage_taken, 4, "taken by the foe")
	equal(battle.unit_tally(healer).healing, 6, "healed up to full")
	battle.end_turn()
	battle.end_turn()
	battle.attack(hero, foe)
	equal(struck.damage_dealt, 5, "the last point, not the overkill")
	equal(struck.kills, 1, "a kill")
	equal(battle.unit_tally(foe).falls, 1, "a fall")
	equal(battle.record.most_valuable(PLAYER).name, hero.name, "the fighter is the most valuable")


func test_harm_without_an_attacker_counts_against_the_victim() -> void:
	var data := Fixtures.data()
	var battle := Fixtures.battle(["...."], [["fighter", PLAYER, Vector2i(0, 0)], ["fighter", ENEMY, Vector2i(3, 0)]], data)
	var foe := battle.units[1]
	foe.add_condition(data.statuses["poison"], 3, false)
	foe.hp = 2
	battle.end_turn()
	equal(battle.unit_tally(foe).damage_taken, 2, "poison takes what is left")
	equal(battle.unit_tally(foe).falls, 1, "and the foe falls")
	check(battle.record.most_valuable(PLAYER) == null, "nobody earned it")


func test_the_turn_log_keeps_what_was_said() -> void:
	var battle := skirmish()
	battle.units[2].cell = Vector2i(1, 0)
	battle.attack(battle.units[0], battle.units[2])
	battle.end_turn()
	battle.end_turn()
	battle.message.emit("A horn sounds")
	equal(battle.record.turns(), [1, 2] as Array[int], "two turns")
	var last := battle.record.lines[-1]
	equal([last.turn, last.team, last.text], [2, PLAYER, "A horn sounds"], "with the turn and side")


func test_standings_rank_by_score() -> void:
	var record := BattleLog.new()
	record.tally(0, "Ann", PLAYER).damage_dealt = 10
	record.tally(1, "Bo", PLAYER).kills = 1
	record.tally(2, "Cy", ENEMY).damage_dealt = 3
	var names := record.standings(PLAYER).map(func(entry: Variant) -> String: return entry.name)
	equal(names, ["Bo", "Ann"], "a kill outweighs ten damage")
	equal(record.most_valuable(ENEMY).name, "Cy", "the enemy has its own")


func test_a_battle_is_rewound_to_an_earlier_order() -> void:
	var battle := Fixtures.duel(PackedStringArray(["......."]), Vector2i(6, 0))
	var hero := battle.units[0]
	battle.move(hero, Vector2i(1, 0))
	battle.wait(hero)
	var mark := battle.record.commands.size()
	var hp_then := battle.units[1].hp
	battle.end_turn()
	battle.end_turn()
	battle.move(hero, Vector2i(2, 0))
	var again := Replay.rewind(battle.record, mark)
	check(again != null and again != battle, "a fresh battle")
	equal(again.units[0].cell, Vector2i(1, 0), "where the hero stood then")
	equal(again.units[1].hp, hp_then, "the foe as it was")
	equal(again.turn, 1, "the same turn")
	equal(again.record.commands.size(), mark, "with the orders up to there")
	check(again.units[0].has_acted, "and who had acted")
	check(Replay.rewind(BattleLog.new(), 0) == null, "nothing to rewind without orders")


func test_the_flow_of_damage_is_kept_round_by_round() -> void:
	var battle := Fixtures.duel(PackedStringArray(["...."]), Vector2i(1, 0))
	var hero := battle.units[0]
	var foe := battle.units[1]
	battle.attack(hero, foe)
	var dealt := foe.max_hp - foe.hp
	battle.end_turn()
	battle.attack(foe, hero)
	var taken := hero.max_hp - hero.hp
	battle.end_turn()
	equal(battle.record.rounds.size(), 1, "one round closed")
	equal(battle.record.flow(), [Vector2i(dealt, taken), Vector2i.ZERO] as Array[Vector2i], "the round, then the one under way")
	battle.wait(hero)
	equal(battle.record.damage_totals(), Vector2i(dealt, taken), "totals so far")


func test_the_flow_chart_scales_its_bars() -> void:
	var FlowChart := preload("res://scripts/ui/flow_chart.gd")
	var chart := FlowChart.new([Vector2i(10, 5), Vector2i(0, 20)] as Array[Vector2i], 3)
	chart.size = Vector2(216, 156)
	equal(chart.peak(), 20, "the largest figure")
	var rising := chart.bar_rect(0, 0)
	var falling := chart.bar_rect(1, 1)
	check(is_equal_approx(rising.size.y, 35.0), "half the height for half the peak")
	check(is_equal_approx(falling.size.y, 70.0), "the full half for the peak")
	check(rising.end.y <= falling.position.y, "the heroes above the line, the foes below")
	equal(chart.bar_rect(1, 0).size.y, 0.0, "nothing dealt, no bar")
	chart.free()


func test_the_turn_log_is_narrowed_by_side_and_words() -> void:
	var TurnLogDialog := preload("res://scripts/ui/turn_log_dialog.gd")
	var record := BattleLog.new()
	record.add_line(1, PLAYER, "Aldric hits Raider for 5")
	record.add_line(1, ENEMY, "Raider hits Aldric for 3")
	record.add_line(2, ENEMY, "Shaman heals Raider")
	var dialog := TurnLogDialog.new(record)
	var shown := func() -> int:
		return record.lines.filter(func(line: Variant) -> bool: return dialog.shows(line)).size()
	equal(shown.call(), 3, "everything at first")
	dialog.show_side(ENEMY)
	equal(shown.call(), 2, "the enemy's moves")
	dialog.search = "heals"
	equal(shown.call(), 1, "and only the healing")
	dialog.show_side(-1)
	dialog.search = "ALDRIC"
	equal(shown.call(), 2, "case does not matter")
	dialog.search = "dragon"
	dialog.show_side(-1)
	var text := dialog.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	check(text.has("Nothing matches."), "said when nothing is left")
	dialog.free()
