extends RefCounted
## Loads every definition table and reports all problems found in them.

const AchievementDef := preload("res://scripts/data/achievement_def.gd")
const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const Reader := preload("res://scripts/data/data_reader.gd")
const RouteDef := preload("res://scripts/data/route_def.gd")
const BondRules := preload("res://scripts/data/bond_rules.gd")
const CampRules := preload("res://scripts/data/camp_rules.gd")
const DialogueDef := preload("res://scripts/data/dialogue_def.gd")
const ObjectRules := preload("res://scripts/data/object_rules.gd")
const SkirmishRules := preload("res://scripts/data/skirmish_rules.gd")
const TalentRules := preload("res://scripts/data/talent_rules.gd")

const DIRECTORY := "res://data"
## The difficulty a campaign has unless another is chosen.
const DEFAULT_DIFFICULTY := "normal"
const TABLES: Array[String] = [
	"terrain", "weather", "statuses", "skills", "items", "classes", "bonds", "skirmish", "camp",
	"difficulty", "commanders", "objects", "talents", "dialogue", "achievements",
]

## Null when the tables given had none, as in tests that do not need them.
var bond_rules: BondRules
var skirmish_rules: SkirmishRules
var camp_rules: CampRules
var object_rules: ObjectRules
var talent_rules: TalentRules
var dialogue: DialogueDef
## Id -> AchievementDef, in the order listed.
var achievements := {}
var terrain := {}
## Weather id -> WeatherDef.
var weather := {}
## Difficulty id -> DifficultyDef, and commander id -> CommanderDef.
var difficulties := {}
var commanders := {}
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
## The campaign's steps and acts.
var route := RouteDef.new()
## Every mission on the route, in order, the options of a choice side by side.
var mission_order: Array[String] = []
var errors: Array[String] = []


func load_directory(directory := DIRECTORY) -> bool:
	var tables := {}
	for table in TABLES:
		tables[table] = read_json(directory.path_join(table + ".json"), errors)
	var campaign: Variant = read_json(directory.path_join("campaign.json"), errors)
	tables["campaign"] = campaign
	var maps := {}
	if campaign is Dictionary:
		for id in RouteDef.mission_ids(campaign.get("missions")):
			maps[id] = read_json(directory.path_join("missions/%s.json" % id), errors)
	tables["missions"] = maps
	return load_tables(tables)


## `tables` maps a table name to its parsed JSON, so tests can supply their own.
func load_tables(tables: Dictionary) -> bool:
	_parse(tables, "terrain", terrain, Defs.TerrainDef.new)
	_link_terrain()
	_parse(tables, "weather", weather, Defs.WeatherDef.new)
	_parse(tables, "difficulty", difficulties, Defs.DifficultyDef.new)
	if not difficulties.is_empty() and not difficulties.has(DEFAULT_DIFFICULTY):
		errors.append("difficulty: there must be a '%s' difficulty" % DEFAULT_DIFFICULTY)
	_parse(tables, "commanders", commanders, Defs.CommanderDef.new)
	_parse(tables, "statuses", statuses, Defs.StatusDef.new)
	_parse(tables, "skills", skills, Defs.ActionDef.new.bind(statuses))
	_parse(tables, "items", items, Defs.ItemDef.new.bind(statuses))
	_parse(tables, "classes", classes, Defs.ClassDef.new.bind(skills, items))
	_link_promotions()
	_link_summons()
	_link_auras()
	if tables.has("bonds"):
		bond_rules = BondRules.new(Reader.new(tables["bonds"], "bonds", errors), classes)
	if tables.has("skirmish"):
		skirmish_rules = SkirmishRules.new(
			Reader.new(tables["skirmish"], "skirmish", errors), terrain, classes, weather
		)
	if tables.has("camp"):
		camp_rules = CampRules.new(Reader.new(tables["camp"], "camp", errors), items, classes)
	if tables.has("talents"):
		talent_rules = TalentRules.new(Reader.new(tables["talents"], "talents", errors), classes, skills)
		for class_id: String in talent_rules.trees:
			if classes.has(class_id):
				classes[class_id].talents = talent_rules.trees[class_id]
	if tables.has("objects"):
		object_rules = ObjectRules.new(Reader.new(tables["objects"], "objects", errors), statuses, terrain)
	_parse(tables, "missions", missions, MissionDef.new.bind(terrain, classes, items, weather, commanders, object_rules))
	if tables.has("campaign"):
		_read_campaign(Reader.new(tables["campaign"], "campaign", errors))
	if tables.has("dialogue"):
		dialogue = DialogueDef.new(Reader.new(tables["dialogue"], "dialogue", errors), bond_rules)
		_check_dialogue()
	_parse(tables, "achievements", achievements, AchievementDef.new)
	for found: AchievementDef in achievements.values():
		if found.ending != "" and route.ending(found.ending) == null:
			errors.append("achievements.%s: the campaign has no ending '%s'" % [found.id, found.ending])
	return errors.is_empty()


## The achievements in the order listed.
func achievement_list() -> Array[AchievementDef]:
	var result: Array[AchievementDef] = []
	result.assign(achievements.values())
	return result


## Every hero who could ever join the company, by name.
func hero_names() -> Dictionary:
	var names := {}
	for member in starting_party:
		names[member.name] = true
	for mission in route.all_missions():
		for recruit in mission.recruits:
			names[recruit.name] = true
	if camp_rules != null:
		for hire in camp_rules.mercenaries:
			names[hire.name] = true
	return names


## Bond talks must be between heroes who could meet, and interludes must
## belong to a step of the campaign.
func _check_dialogue() -> void:
	var names := hero_names()
	for talk: DialogueDef.Conversation in dialogue.conversations.values():
		for hero in talk.pair:
			if not names.has(hero):
				errors.append("dialogue.%s: '%s' is not a hero of the campaign" % [talk.id, hero])
		if talk.step >= route.steps.size():
			errors.append("dialogue.%s: the campaign has no step %d" % [talk.id, talk.step])
		for other: DialogueDef.Conversation in dialogue.conversations.values():
			if other != talk and other.is_bond_talk() and other.rank == talk.rank and talk.pair.has(other.pair[0]) and talk.pair.has(other.pair[1]):
				errors.append("dialogue.%s: %s and %s have two talks at one rank" % [talk.id, talk.pair[0], talk.pair[1]])
				break



## The usual difficulty, or null when the data has none.
func default_difficulty() -> Defs.DifficultyDef:
	return difficulties.get(DEFAULT_DIFFICULTY)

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
	route.read(reader, missions, bond_rules)
	for mission in route.all_missions():
		mission_order.append(mission.id)
	reader.finish()
	if errors.is_empty():
		_check_company(reader)


## Names identify heroes, and every mission needs room for the whole company,
## supposing it took on the recruits of every earlier option of every choice.
func _check_company(reader: Reader) -> void:
	var names := {}
	var company := starting_party.duplicate()
	for step in route.steps:
		var joining: Array[Character] = []
		for mission in step.options:
			if mission.deployment.size() < company.size():
				reader.error("mission '%s' has no room for %d heroes" % [mission.id, company.size()])
			joining.append_array(mission.recruits)
		company.append_array(joining)
	for member: Character in company:
		if names.has(member.name):
			reader.error("two heroes are called '%s'" % member.name)
		names[member.name] = true
		var voice := member.class_def.root().id
		if bond_rules != null and not bond_rules.talks.has(voice):
			reader.error("bonds have no talks for a %s like %s" % [voice, member.name])
	if camp_rules == null:
		return
	for hire in camp_rules.mercenaries:
		if names.has(hire.name):
			reader.error("the mercenary %s shares a hero's name" % hire.name)
		if bond_rules != null and hire.class_def != null and not bond_rules.talks.has(hire.class_def.id):
			reader.error("bonds have no talks for a %s like %s" % [hire.class_def.id, hire.name])


## Burnt and broken ground must turn into terrain that exists.
func _link_terrain() -> void:
	for ground: Defs.TerrainDef in terrain.values():
		for next in [ground.burns_into, ground.breaks_into]:
			if next != "" and not terrain.has(next):
				errors.append("terrain.%s: unknown terrain '%s'" % [ground.symbol, next])


## Points each class with an aura at the condition it spreads.
func _link_auras() -> void:
	for definition: Defs.ClassDef in classes.values():
		if definition.aura_id == "":
			continue
		definition.aura = statuses.get(definition.aura_id)
		if definition.aura == null:
			errors.append("classes.%s: unknown aura status '%s'" % [definition.id, definition.aura_id])


## Points each summoning at the class it calls up.
func _link_summons() -> void:
	var actions: Array[Defs.ActionDef] = []
	actions.assign(skills.values())
	for item: Defs.ItemDef in items.values():
		if item.use != null:
			actions.append(item.use)
	for action in actions:
		var effect := action.summon_effect()
		if effect == null:
			continue
		effect.summoned = classes.get(effect.summon_id)
		if effect.summoned == null:
			errors.append("%s: cannot summon unknown class '%s'" % [action.id, effect.summon_id])


## Connects each advanced class to the class it is promoted from. A promotion
## keeps every weapon family, so nobody is left holding a weapon they cannot use.
func _link_promotions() -> void:
	for definition: Defs.ClassDef in classes.values():
		if definition.advances_from == "":
			continue
		var where := "classes.%s" % definition.id
		var origin: Defs.ClassDef = classes.get(definition.advances_from)
		if origin == null:
			errors.append("%s: unknown class '%s' to advance from" % [where, definition.advances_from])
			continue
		if origin.advances_from != "":
			errors.append("%s: '%s' is itself an advanced class" % [where, origin.id])
			continue
		definition.base_class = origin
		origin.add_promotion(definition)
		for family in origin.weapons:
			if not definition.weapons.has(family):
				errors.append("%s: must keep the %s's '%s' weapons" % [where, origin.name, family])


## Builds one definition per entry of a table keyed by id.
func _parse(tables: Dictionary, table: String, into: Dictionary, create: Callable) -> void:
	var source: Variant = tables.get(table, {})
	if not source is Dictionary:
		errors.append("%s: expected an object" % table)
		return
	for id: String in source:
		into[id] = create.call(id, Reader.new(source[id], "%s.%s" % [table, id], errors))
