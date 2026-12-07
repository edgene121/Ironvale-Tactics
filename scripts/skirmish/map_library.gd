extends RefCounted
## The maps drawn in the editor, one JSON file each in a folder of the
## player's data. A map is filed under its name, so saving under a name in use
## replaces that map.

const CustomMap := preload("res://scripts/skirmish/custom_map.gd")

const DEFAULT_DIRECTORY := "user://maps"

var directory: String


func _init(map_directory := DEFAULT_DIRECTORY) -> void:
	directory = map_directory


## The file a map called `map_name` is kept in.
func path_for(map_name: String) -> String:
	var slug := ""
	for character in map_name.strip_edges().to_lower():
		slug += character if character.is_valid_identifier() or character.is_valid_int() else "_"
	return directory.path_join("%s.json" % slug)


func save(map: CustomMap) -> Error:
	var made := DirAccess.make_dir_recursive_absolute(directory)
	if made != OK:
		return made
	var file := FileAccess.open(path_for(map.name), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(map.to_dict(), "\t"))
	var failed := file.get_error()
	file.close()
	return failed


## Every map that can be read, by name. Damaged files are left out.
func maps() -> Array[CustomMap]:
	var result: Array[CustomMap] = []
	if not DirAccess.dir_exists_absolute(directory):
		return result
	for file_name in DirAccess.get_files_at(directory):
		if not file_name.ends_with(".json"):
			continue
		var map := read(directory.path_join(file_name))
		if map != null:
			result.append(map)
	result.sort_custom(func(a: CustomMap, b: CustomMap) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return result


func read(path: String) -> CustomMap:
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return null
	var errors: Array[String] = []
	return CustomMap.from_dict(parser.data, errors)


func remove(map_name: String) -> void:
	if FileAccess.file_exists(path_for(map_name)):
		DirAccess.remove_absolute(path_for(map_name))
