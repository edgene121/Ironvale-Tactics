extends RefCounted
## A skirmish map drawn by the player: terrain, objects and where each side
## starts. It is checked before use (every starting cell must be reachable on
## foot from the heroes' zone), kept as JSON in user://maps and shared as a
## line of text.

const Grid := preload("res://scripts/battle_grid.gd")
const MapGenerator := preload("res://scripts/skirmish/map_generator.gd")
const MapObject := preload("res://scripts/map_object.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const Reader := preload("res://scripts/data/data_reader.gd")
const ShareText := preload("res://scripts/share_text.gd")

## Shared text starts with this, so other text is not mistaken for a map.
const PREFIX := "ironvale-map:"
const MIN_SIZE := Vector2i(8, 6)
const NAME_LENGTH := 32
## The foes need room for a leader and a squad around a goal.
const MIN_ENEMY_ZONE := 3
## Objects the editor can place. Levers need cells to change, which a brush
## cannot give them, so they are left to mission files.
const KINDS: Array[String] = ["chest", "trap", "ballista", "ladder"]
## Gold in a chest placed with the editor.
const CHEST_GOLD := 60
const TEAMS: Array[String] = ["player", "enemy"]

var name := "New map"
var rows := PackedStringArray()
var player_zone: Array[Vector2i] = []
var enemy_zone: Array[Vector2i] = []
## Mission "objects" entries, as data/missions files write them.
var objects: Array[Dictionary] = []


## A map of `ground` with no zones or objects.
static func blank(width: int, height: int, ground: String) -> RefCounted:
	var map: RefCounted = new()
	for y in height:
		map.rows.append(ground.repeat(width))
	return map


func size() -> Vector2i:
	return Vector2i(rows[0].length() if not rows.is_empty() else 0, rows.size())


func contains(cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, size()).has_point(cell)


func terrain_at(cell: Vector2i) -> String:
	return rows[cell.y][cell.x]


func paint_terrain(cell: Vector2i, symbol: String) -> void:
	if not contains(cell):
		return
	var row := rows[cell.y]
	row[cell.x] = symbol
	rows[cell.y] = row


## Paints `symbol` over `cell` and every cell joined to it, side by side, that
## had the same ground. Returns how many cells changed.
func fill_terrain(cell: Vector2i, symbol: String) -> int:
	if not contains(cell) or terrain_at(cell) == symbol:
		return 0
	var before := terrain_at(cell)
	var waiting: Array[Vector2i] = [cell]
	var changed := 0
	while not waiting.is_empty():
		var next: Vector2i = waiting.pop_back()
		if not contains(next) or terrain_at(next) != before:
			continue
		paint_terrain(next, symbol)
		changed += 1
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			waiting.append(next + step)
	return changed


## Makes the right half of the map the left half seen in a mirror: ground and
## objects are copied across, and the heroes' zone on the left becomes the
## foes' zone on the right. A middle column is kept as it is.
func mirror() -> void:
	var width := size().x
	@warning_ignore("integer_division")
	var half := width / 2
	for y in rows.size():
		var row := rows[y]
		for x in half:
			row[width - 1 - x] = row[x]
		rows[y] = row
	var reflect := func(cell: Vector2i) -> Vector2i: return Vector2i(width - 1 - cell.x, cell.y)
	var left_half := func(cell: Vector2i) -> bool: return cell.x < half
	var kept_left: Array[Dictionary] = []
	for entry in objects:
		if left_half.call(Vector2i(entry["at"][0], entry["at"][1])):
			kept_left.append(entry)
	objects = kept_left.duplicate(true)
	for entry in kept_left:
		var copy: Dictionary = entry.duplicate(true)
		var at: Vector2i = reflect.call(Vector2i(entry["at"][0], entry["at"][1]))
		copy["at"] = [at.x, at.y]
		if copy.has("team"):
			copy["team"] = TEAMS[1 - TEAMS.find(copy["team"])]
		objects.append(copy)
	var heroes: Array[Vector2i] = []
	heroes.assign(player_zone.filter(left_half))
	player_zone = heroes
	enemy_zone.assign(heroes.map(reflect))


## Adds `cell` to the zone of `team` (0 heroes, 1 foes), taking it out of the
## other zone.
func paint_zone(cell: Vector2i, team: int) -> void:
	if not contains(cell):
		return
	var mine := player_zone if team == 0 else enemy_zone
	var theirs := enemy_zone if team == 0 else player_zone
	theirs.erase(cell)
	if not mine.has(cell):
		mine.append(cell)


## Puts an object of `kind` on `cell`, replacing whatever object was there.
func place_object(cell: Vector2i, kind: String) -> void:
	if not contains(cell) or not KINDS.has(kind):
		return
	remove_object(cell)
	var entry := {"type": kind, "at": [cell.x, cell.y]}
	match kind:
		"chest":
			entry["gold"] = CHEST_GOLD
		"trap":
			entry["team"] = "enemy"
		"ladder":
			entry["team"] = "player"
	objects.append(entry)


func object_at(cell: Vector2i) -> Dictionary:
	for entry in objects:
		if Vector2i(entry["at"][0], entry["at"][1]) == cell:
			return entry
	return {}


func remove_object(cell: Vector2i) -> void:
	var found := object_at(cell)
	if not found.is_empty():
		objects.erase(found)


## Clears the object and any zone on `cell`, leaving the ground.
func erase(cell: Vector2i) -> void:
	remove_object(cell)
	player_zone.erase(cell)
	enemy_zone.erase(cell)


## Crops or extends the map to `width` by `height`, filling new ground with
## `ground`. Zones and objects that fall outside are dropped.
func resize(width: int, height: int, ground: String) -> void:
	var resized := PackedStringArray()
	for y in height:
		var row := rows[y] if y < rows.size() else ""
		row = row.substr(0, width)
		resized.append(row + ground.repeat(width - row.length()))
	rows = resized
	var inside := func(cell: Vector2i) -> bool: return contains(cell)
	player_zone = player_zone.filter(inside)
	enemy_zone = enemy_zone.filter(inside)
	objects = objects.filter(func(entry: Dictionary) -> bool: return contains(Vector2i(entry["at"][0], entry["at"][1])))


## What stops the map from being fought on, in words. Empty when it is ready.
func problems(terrain: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var extent := size()
	if extent.x < MIN_SIZE.x or extent.y < MIN_SIZE.y or extent.x > MissionDef.MAX_SIZE.x or extent.y > MissionDef.MAX_SIZE.y:
		found.append("Maps are %d by %d to %d by %d." % [MIN_SIZE.x, MIN_SIZE.y, MissionDef.MAX_SIZE.x, MissionDef.MAX_SIZE.y])
		return found
	for row in rows:
		for symbol in row:
			if not terrain.has(symbol):
				found.append("Unknown terrain '%s'." % symbol)
				return found
	if name.strip_edges() == "" or name.length() > NAME_LENGTH:
		found.append("The map needs a name of up to %d letters." % NAME_LENGTH)
	if player_zone.is_empty():
		found.append("Mark where the heroes start.")
	if enemy_zone.size() < MIN_ENEMY_ZONE:
		found.append("Mark at least %d cells where the foes start." % MIN_ENEMY_ZONE)
	for cell in player_zone + enemy_zone:
		if terrain[terrain_at(cell)].cost_for("foot") == 0:
			found.append("Nobody can stand at %s, in a starting zone." % cell)
	if found.is_empty():
		var reach := Grid.new(rows, terrain).search(player_zone[0], 1 << 20, "foot")
		for cell in player_zone + enemy_zone:
			if not reach.has(cell):
				found.append("%s cannot be reached on foot from the heroes' zone." % cell)
	for entry in objects:
		var cell := Vector2i(entry["at"][0], entry["at"][1])
		if player_zone.has(cell) or enemy_zone.has(cell):
			found.append("The %s at %s stands in a starting zone." % [entry["type"], cell])
	# Objects are held to the rules of a mission's.
	for problem in MissionDef.object_problems(rows, player_zone, object_templates(), terrain):
		found.append(problem[0].to_upper() + problem.substr(1) + ".")
	return found


## The ground as a skirmish uses it, with both zones.
func to_layout(terrain: Dictionary) -> MapGenerator.Layout:
	var layout := MapGenerator.Layout.new()
	layout.size = size()
	layout.rows = rows.duplicate()
	layout.player_zone = player_zone.duplicate()
	layout.enemy_zone = enemy_zone.duplicate()
	layout.player_anchor = player_zone[0]
	layout.enemy_anchor = enemy_zone[0]
	layout.reachable = Grid.new(rows, terrain).search(layout.player_anchor, 1 << 20, "foot")
	return layout


func to_dict() -> Dictionary:
	var zones := {}
	for i in TEAMS.size():
		zones[TEAMS[i]] = (player_zone if i == 0 else enemy_zone).map(func(cell: Vector2i) -> Array: return [cell.x, cell.y])
	return {"name": name, "map": Array(rows), "zones": zones, "objects": objects.duplicate(true)}


## A map read from `source`, or null when it is not one; `errors` says why.
static func from_dict(source: Variant, errors: Array[String]) -> RefCounted:
	var reader := Reader.new(source, "map", errors)
	var map: RefCounted = new()
	map.name = reader.text("name").left(NAME_LENGTH)
	map.rows = PackedStringArray(reader.strings("map"))
	var zones := reader.child("zones") as Reader
	map.player_zone = zones.cells("player", [])
	map.enemy_zone = zones.cells("enemy", [])
	zones.finish()
	for entry: Reader in reader.children("objects", []):
		var kind := entry.choice("type", KINDS)
		var cell := entry.cell("at")
		var team := entry.choice("team", TEAMS, "")
		var gold := entry.integer("gold", 0)
		var shots := entry.integer("shots", 0)
		entry.finish()
		if not KINDS.has(kind):
			continue
		map.place_object(cell, kind)
		var placed: Dictionary = map.object_at(cell)
		if team != "":
			placed["team"] = team
		if gold > 0:
			placed["gold"] = gold
		if shots > 0:
			placed["shots"] = shots
	reader.finish()
	if map.rows.is_empty() or Array(map.rows).any(func(row: String) -> bool: return row.length() != map.rows[0].length()):
		errors.append("map: the rows must all be the same length")
	return map if errors.is_empty() else null


func to_text() -> String:
	return ShareText.encode(PREFIX, to_dict())


## A map from shared text, or null; `errors` says why.
static func from_text(text: String, errors: Array[String]) -> RefCounted:
	var source: Variant = ShareText.decode(text, PREFIX, "map", errors)
	return from_dict(source, errors) if source != null else null


## Battle objects for showing the map, built from its entries.
func object_templates() -> Array[MapObject]:
	var result: Array[MapObject] = []
	for entry in objects:
		var placed := MapObject.new()
		placed.kind = entry["type"]
		placed.cell = Vector2i(entry["at"][0], entry["at"][1])
		placed.team = TEAMS.find(entry.get("team", "enemy"))
		placed.gold = entry.get("gold", 0)
		placed.shots = entry.get("shots", 3)
		result.append(placed)
	return result
