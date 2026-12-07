extends "res://tests/case.gd"
## Skirmish maps drawn in the editor: painting, the checks before a map can be
## used, sharing as text, the library of saved maps, and fighting on one.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const CustomMap := preload("res://scripts/skirmish/custom_map.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const MapLibrary := preload("res://scripts/skirmish/map_library.gd")
const Skirmish := preload("res://scripts/skirmish/skirmish.gd")
const Unit := preload("res://scripts/unit.gd")

const DIRECTORY := "user://test_maps"

var data: GameData = _shipped()


static func _shipped() -> GameData:
	var result := GameData.new()
	result.load_directory()
	return result


func clean_up() -> void:
	if DirAccess.dir_exists_absolute(DIRECTORY):
		for file in DirAccess.get_files_at(DIRECTORY):
			DirAccess.remove_absolute(DIRECTORY.path_join(file))
		DirAccess.remove_absolute(DIRECTORY)


## A 12 by 8 field: heroes on the left, foes on the right, a wall down the
## middle with a gap, and a chest.
func ready_map() -> CustomMap:
	var map: CustomMap = CustomMap.blank(12, 8, ".")
	map.name = "Gap"
	for y in 8:
		if y != 3:
			map.paint_terrain(Vector2i(6, y), "#")
	for y in range(2, 6):
		map.paint_zone(Vector2i(0, y), 0)
		map.paint_zone(Vector2i(1, y), 0)
		map.paint_zone(Vector2i(11, y), 1)
	map.place_object(Vector2i(4, 4), "chest")
	return map


func test_painting_terrain_zones_and_objects() -> void:
	var map: CustomMap = CustomMap.blank(10, 7, ".")
	equal(map.size(), Vector2i(10, 7), "the size")
	map.paint_terrain(Vector2i(2, 3), "f")
	equal(map.terrain_at(Vector2i(2, 3)), "f", "terrain is painted")
	map.paint_zone(Vector2i(0, 0), 0)
	map.paint_zone(Vector2i(0, 0), 1)
	check(map.player_zone.is_empty() and map.enemy_zone == ([Vector2i(0, 0)] as Array[Vector2i]), "a cell belongs to one zone")
	map.place_object(Vector2i(4, 4), "trap")
	map.place_object(Vector2i(4, 4), "chest")
	equal(map.objects.size(), 1, "one object to a cell")
	equal(map.object_at(Vector2i(4, 4))["gold"], CustomMap.CHEST_GOLD, "a chest comes with gold")
	map.place_object(Vector2i(5, 5), "lever")
	equal(map.objects.size(), 1, "levers are left to mission files")
	map.erase(Vector2i(4, 4))
	map.erase(Vector2i(0, 0))
	check(map.objects.is_empty() and map.enemy_zone.is_empty(), "the eraser clears both")
	map.paint_terrain(Vector2i(20, 20), "f")
	equal(map.size(), Vector2i(10, 7), "painting off the map does nothing")


func test_a_ready_map_has_no_problems() -> void:
	equal(ready_map().problems(data.terrain), [] as Array[String], "ready")


func test_problems_say_what_is_missing() -> void:
	var map: CustomMap = CustomMap.blank(12, 8, ".")
	map.name = ""
	var problems := "\n".join(map.problems(data.terrain))
	check(problems.contains("needs a name"), "a name")
	check(problems.contains("where the heroes start"), "the heroes' zone")
	check(problems.contains("where the foes start"), "the foes' zone")
	equal(CustomMap.blank(4, 4, ".").problems(data.terrain).size(), 1, "too small is the only thing said")


func test_every_starting_cell_must_be_reachable() -> void:
	var map := ready_map()
	map.paint_terrain(Vector2i(6, 3), "#")
	var problems := map.problems(data.terrain)
	equal(problems.size(), 4, "each foe cell is cut off")
	check(problems[0].contains("cannot be reached on foot"), "and the problem is said")
	map.paint_terrain(Vector2i(6, 3), "w")
	map.paint_terrain(Vector2i(6, 4), "=")
	equal(map.problems(data.terrain), [] as Array[String], "a bridge elsewhere opens it again")
	map.paint_terrain(Vector2i(11, 2), "w")
	check("\n".join(map.problems(data.terrain)).contains("Nobody can stand at (11, 2)"), "zones need ground to stand on")


func test_objects_are_held_to_mission_rules() -> void:
	var map := ready_map()
	map.place_object(Vector2i(3, 3), "ladder")
	check("\n".join(map.problems(data.terrain)).contains("must stand against a wall"), "ladders need a wall")
	map.erase(Vector2i(3, 3))
	map.place_object(Vector2i(6, 5), "ladder")
	equal(map.problems(data.terrain), [] as Array[String], "against one it is fine")
	map.place_object(Vector2i(0, 2), "trap")
	check("\n".join(map.problems(data.terrain)).contains("stands in a starting zone"), "nothing in a starting zone")


func test_resizing_drops_what_falls_outside() -> void:
	var map := ready_map()
	map.resize(9, 8, ".")
	equal(map.size(), Vector2i(9, 8), "narrower")
	check(map.enemy_zone.is_empty(), "the foes' zone was cut off")
	map.resize(14, 10, "f")
	equal(map.terrain_at(Vector2i(13, 9)), "f", "new ground is laid")
	equal(map.terrain_at(Vector2i(6, 0)), "#", "old ground is kept")


func test_maps_are_shared_as_text() -> void:
	var map := ready_map()
	map.place_object(Vector2i(6, 5), "ladder")
	var text := map.to_text()
	check(text.begins_with(CustomMap.PREFIX), "marked as a map")
	check(not text.contains("\n"), "a single line")
	var errors: Array[String] = []
	var again: CustomMap = CustomMap.from_text(text, errors)
	equal(errors, [] as Array[String], "read back")
	equal(again.rows, map.rows, "the same ground")
	equal(again.player_zone, map.player_zone, "the same zones")
	equal(again.objects, map.objects, "the same objects")
	check(CustomMap.from_text("hello", errors) == null and not errors.is_empty(), "other text is refused")
	errors.clear()
	check(CustomMap.from_text(CustomMap.PREFIX + "%%%", errors) == null, "and damaged text")


func test_the_library_keeps_maps_by_name() -> void:
	var library := MapLibrary.new(DIRECTORY)
	check(library.maps().is_empty(), "empty at first")
	var map := ready_map()
	equal(library.save(map), OK, "saved")
	map.paint_terrain(Vector2i(2, 0), "f")
	library.save(map)
	var other := ready_map()
	other.name = "Another field"
	library.save(other)
	var kept := library.maps()
	equal(kept.size(), 2, "saving under a name in use replaces that map")
	equal(kept[0].name, "Another field", "listed by name")
	equal(kept[1].terrain_at(Vector2i(2, 0)), "f", "the newer version")
	library.remove("Gap")
	equal(library.maps().size(), 1, "removed")


func test_a_skirmish_on_a_drawn_map() -> void:
	var map := ready_map()
	var company := Campaign.new(data)
	var plan := Skirmish.new(data, "drawn", data.skirmish_rules.difficulty("normal"), company, false, map)
	equal(plan.errors, [] as Array[String], "the mission reads cleanly")
	equal(plan.mission.rows, map.rows, "fought on the drawn ground")
	for cell in plan.mission.deployment:
		check(map.player_zone.has(cell), "heroes start in their zone at %s" % cell)
	for spawn in plan.mission.enemies:
		check(map.enemy_zone.has(spawn.cell), "foes start in theirs at %s" % spawn.cell)
	equal(plan.mission.objects.size(), 1, "with the drawn chest")
	check(plan.mission.name.begins_with("Gap"), "named after the map")
	var battle := plan.create_battle()
	check(battle.objects.size() == 1 and battle.living(Unit.Team.ENEMY).size() >= 1, "the battle is set up")


func test_a_small_zone_fields_fewer_heroes() -> void:
	var map := ready_map()
	map.player_zone = [Vector2i(0, 3), Vector2i(1, 3)] as Array[Vector2i]
	var company := Campaign.new(data)
	var plan := Skirmish.new(data, "few", data.skirmish_rules.difficulty("normal"), company, false, map)
	equal(plan.party_size(), 2, "two cells, two heroes")
	equal(plan.mission.deployment.size(), 2, "both placed")


func test_filling_paints_a_whole_patch() -> void:
	var map := ready_map()
	map.paint_terrain(Vector2i(2, 0), "f")
	map.paint_terrain(Vector2i(3, 0), "f")
	map.paint_terrain(Vector2i(2, 1), "f")
	equal(map.fill_terrain(Vector2i(2, 0), "~"), 3, "the joined forest")
	equal(map.terrain_at(Vector2i(2, 1)), "~", "all of it")
	equal(map.terrain_at(Vector2i(4, 0)), ".", "and nothing else")
	equal(map.fill_terrain(Vector2i(2, 0), "~"), 0, "the same ground changes nothing")
	var open := map.fill_terrain(Vector2i(0, 0), "h")
	equal(open, 12 * 8 - 7 - 3, "the open ground on both sides of the gap")
	equal(map.terrain_at(Vector2i(6, 3)), "h", "through the gap")
	equal(map.fill_terrain(Vector2i(-1, 0), "h"), 0, "nothing off the map")


func test_mirroring_makes_a_fair_map() -> void:
	var map := ready_map()
	map.paint_terrain(Vector2i(2, 1), "f")
	map.place_object(Vector2i(3, 2), "trap")
	map.place_object(Vector2i(9, 6), "ballista")
	map.mirror()
	equal(map.terrain_at(Vector2i(9, 1)), "f", "ground copied across")
	equal(map.terrain_at(Vector2i(6, 3)), ".", "a middle column is the right half's own")
	check(map.object_at(Vector2i(9, 6)).is_empty(), "what stood on the right is replaced")
	equal(map.object_at(Vector2i(7, 4))["type"], "chest", "the chest mirrored")
	equal(map.object_at(Vector2i(8, 2))["team"], "player", "a mirrored trap is laid against the other side")
	equal(map.object_at(Vector2i(3, 2))["team"], "enemy", "the original kept")
	equal(map.enemy_zone.size(), map.player_zone.size(), "as many starting cells each")
	check(map.enemy_zone.has(Vector2i(10, 2)) and map.enemy_zone.has(Vector2i(11, 5)), "opposite the heroes")
	equal(map.problems(data.terrain), [] as Array[String], "and still ready")


func test_edits_are_undone_and_redone() -> void:
	var EditHistory := preload("res://scripts/skirmish/edit_history.gd")
	var history := EditHistory.new()
	check(not history.can_undo() and history.undo("now") == null, "nothing to undo")
	history.record("a")
	history.record("b")
	equal(history.undo("c"), "b", "the last change taken back")
	check(history.can_redo(), "and can be redone")
	equal(history.redo("b"), "c", "redone")
	history.undo("c")
	history.record("d")
	check(not history.can_redo(), "a new change forgets what was taken back")
	for i in EditHistory.LIMIT + 5:
		history.record(i)
	var undone := 0
	while history.can_undo():
		history.undo(null)
		undone += 1
	equal(undone, EditHistory.LIMIT, "only so many are kept")
