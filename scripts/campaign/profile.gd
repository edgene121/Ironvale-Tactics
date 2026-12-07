extends RefCounted
## What belongs to the player rather than to one campaign: achievements
## earned, skirmishes won and their best records, what the codex has found and
## which field notes were given, ever. Kept in a small file beside the saves.

const AchievementDef := preload("res://scripts/data/achievement_def.gd")
const Codex := preload("res://scripts/campaign/codex.gd")
const Hints := preload("res://scripts/campaign/hints.gd")
const Records := preload("res://scripts/skirmish/records.gd")

var path: String
## Achievement id -> when it was earned, in seconds since 1970.
var earned := {}
var skirmish_wins := 0
var codex := Codex.new()
## Best victory on each skirmish.
var records := Records.new()
## Field notes already given.
var hints := Hints.new()


func _init(profile_path: String) -> void:
	path = profile_path
	load_file()


## Reads the file, if there is one. A damaged file starts the profile afresh
## rather than stopping the game.
func load_file() -> void:
	earned.clear()
	skirmish_wins = 0
	codex.clear()
	records.apply_dict({})
	hints.apply_list([])
	if not FileAccess.file_exists(path):
		return
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary:
		push_warning("The profile at %s could not be read and starts afresh" % path)
		return
	var saved: Dictionary = parser.data
	var listed: Variant = saved.get("achievements", {})
	if listed is Dictionary:
		for id: String in listed:
			earned[id] = int(listed[id])
	skirmish_wins = maxi(int(saved.get("skirmish_wins", 0)), 0)
	codex.apply_dict(saved.get("codex", {}))
	records.apply_dict(saved.get("records", {}))
	hints.apply_list(saved.get("hints", []))


func save() -> Error:
	var made := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if made != OK:
		return made
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({
		"achievements": earned, "skirmish_wins": skirmish_wins, "codex": codex.to_dict(), "records": records.to_dict(),
		"hints": hints.to_list(),
	}, "\t"))
	file.close()
	return OK


## What achievements are judged by: the campaign (or null), the battle just
## decided and whether it was won, skirmishes won, maps saved and codex entries
## found.
func context(campaign: RefCounted, record: RefCounted = null, won := false, maps := 0) -> Dictionary:
	return {
		"campaign": campaign, "record": record, "won": won, "skirmish_wins": skirmish_wins, "maps": maps,
		"codex": codex.count(),
	}


## Earns every achievement of `definitions` that `situation` now meets.
## Returns those newly earned, and saves the profile when there are any.
func award(definitions: Array[AchievementDef], situation: Dictionary) -> Array[AchievementDef]:
	var fresh: Array[AchievementDef] = []
	for definition in definitions:
		if not earned.has(definition.id) and definition.is_met(situation):
			earned[definition.id] = int(Time.get_unix_time_from_system())
			fresh.append(definition)
	if not fresh.is_empty():
		save()
	return fresh


func has(achievement_id: String) -> bool:
	return earned.has(achievement_id)
