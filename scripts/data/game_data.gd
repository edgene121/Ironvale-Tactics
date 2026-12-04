extends RefCounted
## Loads every definition table and reports all problems found in them.

const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const Reader := preload("res://scripts/data/data_reader.gd")

const DIRECTORY := "res://data"
const TABLES: Array[String] = ["terrain", "statuses", "skills", "items", "classes"]

var terrain := {}
var statuses := {}
var skills := {}
var items := {}
var classes := {}
var missions := {}
## The company a new campaign begins with.
var starting_party: Array[Character] = []
var starting_gold := 0
## Item -> how many the company starts with.
var starting_items := {}
## Item -> missions that must be won before the shop stocks it.
var shop := {}
var mission_order: Array[String] = []
var errors: Array[String] = []


func load_directory(directory := DIRECTORY) -> bool:
	var tables := {}
	for table in TABLES:
		tables[table] = read_json(directory.path_join(table + ".json"), errors)
	var campaign: Variant = read_json(directory.path_join("campaign.json"), errors)
	tables["campaign"] = campaign
	var maps := {}
	if campaign is Dictionary and campaign.get("missions") is Array:
		for id: Variant in campaign["missions"]:
			maps[str(id)] = read_json(directory.path_join("missions/%s.json" % id), errors)
	tables["missions"] = maps
	return load_tables(tables)


## `tables` maps a table name to its parsed JSON, so tests can supply their own.
func load_tables(tables: Dictionary) -> bool:
	_parse(tables, "terrain", terrain, Defs.TerrainDef.new)
	_parse(tables, "statuses", statuses, Defs.StatusDef.new)
	_parse(tables, "skills", skills, Defs.ActionDef.new.bind(statuses))
	_parse(tables, "items", items, Defs.ItemDef.new.bind(statuses))
	_parse(tables, "classes", classes, Defs.ClassDef.new.bind(skills, items))
	_parse(tables, "missions", missions, MissionDef.new.bind(terrain, classes, items))
	if tables.has("campaign"):
		_read_campaign(Reader.new(tables["campaign"], "campaign", errors))
	return errors.is_empty()


static func read_json(path: String, problems: Array[String]) -> Variant:
	if not FileAccess.file_exists(path):
		problems.append("%s: file not found" % path)
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		problems.append("%s: line %d: %s" % [path, parser.get_error_line(), parser.get_error_message()])
		return {}
	return parser.data


func _read_campaign(reader: Reader) -> void:
	for entry: Reader in reader.children("party"):
		starting_party.append(MissionDef.read_character(entry, classes, items))
		entry.finish()
	starting_gold = reader.integer("gold", 0)
	starting_items = MissionDef.read_stock(reader, "inventory", items)
	var stock := reader.int_map("shop", items.keys(), {})
	for id: String in stock:
		if items[id].price <= 0:
			reader.error("'%s' has no price, so the shop cannot sell it" % id)
		shop[items[id]] = stock[id]
	for id in reader.strings("missions"):
		if missions.has(id):
			mission_order.append(id)
		else:
			reader.error("unknown mission '%s'" % id)
	reader.finish()
	if errors.is_empty():
		_check_company(reader)


## Names identify heroes, and every mission needs room for the whole company.
func _check_company(reader: Reader) -> void:
	var names := {}
	var company := starting_party.duplicate()
	for id in mission_order:
		var mission: MissionDef = missions[id]
		if mission.deployment.size() < company.size():
			reader.error("mission '%s' has no room for %d heroes" % [id, company.size()])
		company.append_array(mission.recruits)
	for member: Character in company:
		if names.has(member.name):
			reader.error("two heroes are called '%s'" % member.name)
		names[member.name] = true


## Builds one definition per entry of a table keyed by id.
func _parse(tables: Dictionary, table: String, into: Dictionary, create: Callable) -> void:
	var source: Variant = tables.get(table, {})
	if not source is Dictionary:
		errors.append("%s: expected an object" % table)
		return
	for id: String in source:
		into[id] = create.call(id, Reader.new(source[id], "%s.%s" % [table, id], errors))
