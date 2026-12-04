extends "res://tests/case.gd"

const Grid := preload("res://scripts/battle_grid.gd")


func grid(rows: PackedStringArray) -> Grid:
	return Grid.new(rows, Fixtures.data().terrain)


func test_walls_block_movement() -> void:
	check(not grid([".#."]).search(Vector2i.ZERO, 10, "foot").has(Vector2i(2, 0)), "wall blocks the route")


func test_forest_costs_depend_on_move_type() -> void:
	var map := grid([".f."])
	check(not map.search(Vector2i.ZERO, 2, "foot").has(Vector2i(2, 0)), "budget 2 stops in forest")
	check(map.search(Vector2i.ZERO, 2, "beast").has(Vector2i(2, 0)), "beasts run through forest")
	var found := map.search(Vector2i.ZERO, 3, "foot")
	equal(map.path_to(found, Vector2i(2, 0)).size(), 3, "path includes both ends")


func test_search_takes_the_cheaper_detour() -> void:
	var map := grid([".ff.", "...."])
	var found := map.search(Vector2i.ZERO, 10, "foot")
	equal(found[Vector2i(3, 0)]["cost"], 5, "going round the forest costs less than through it")


func test_blocked_cells_cannot_be_entered() -> void:
	var found := grid(["..."]).search(Vector2i.ZERO, 5, "foot", {Vector2i(1, 0): true})
	equal(found.size(), 1, "only the start remains")
