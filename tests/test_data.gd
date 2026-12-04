extends "res://tests/case.gd"

const GameData := preload("res://scripts/data/game_data.gd")


func test_shipped_data_is_valid() -> void:
	var data := GameData.new()
	check(data.load_directory(), "res://data loads:\n" + "\n".join(data.errors))


func test_problems_are_reported_with_their_location() -> void:
	var source := Fixtures.tables()
	source["classes"]["broken"] = Fixtures.unit_class(
		{"move_type": "swim", "base": {"hp": 1.5}, "rnage": [1, 1]}
	)
	var data := GameData.new()
	check(not data.load_tables(source), "bad definitions are rejected")
	var report := "\n".join(data.errors)
	check(report.contains("classes.broken: 'move_type' must be one of"), "names an unknown choice")
	check(report.contains("'base.hp' must be a whole number"), "rejects fractions")
	check(report.contains("base stats need 'attack'"), "lists missing stats")
	check(report.contains("unknown field 'rnage'"), "catches misspelled fields")


func test_stats_grow_with_level() -> void:
	var source := Fixtures.tables()
	source["classes"]["fighter"]["growth"] = {"hp": 250}
	var fighter: Variant = Fixtures.data(source).classes["fighter"]
	equal(fighter.stat_at("hp", 1), 10, "level one is the base")
	equal(fighter.stat_at("hp", 4), 17, "growth accumulates in hundredths")
	equal(fighter.stat_at("attack", 4), 6, "stats without growth stay put")
