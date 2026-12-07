extends RefCounted
## What the player has come across, ever: campaign missions fought, classes
## fought beside or against, skills and the conditions they cause, equipment
## owned, ground stood on and weather fought in. The codex screen shows these
## and keeps the rest hidden.
## Kept in the profile, across campaigns.

const Defs := preload("res://scripts/data/defs.gd")

const CATEGORIES: Array[String] = ["missions", "classes", "skills", "statuses", "items", "terrain", "weather"]
const CATEGORY_NAMES := {
	"missions": "Missions", "classes": "Classes", "skills": "Skills", "statuses": "Conditions",
	"items": "Equipment", "terrain": "Ground", "weather": "Weather",
}

## Class id -> foes of that class struck down, ever; summoned ones do not count.
var felled := {}
## Category -> {id: true}.
var seen := {}


func _init() -> void:
	clear()


func clear() -> void:
	felled.clear()
	seen.clear()
	for category in CATEGORIES:
		seen[category] = {}


## Marks one entry as found. Returns whether it is new.
func note(category: String, id: String) -> bool:
	if not seen.has(category) or id == "" or seen[category].has(id):
		return false
	seen[category][id] = true
	return true


func has(category: String, id: String) -> bool:
	return seen.has(category) and seen[category].has(id)


func count(category := "") -> int:
	if category != "":
		return seen.get(category, {}).size()
	var total := 0
	for each: String in seen:
		total += seen[each].size()
	return total


## Every definition of `category` in `data`, by name, found or not.
static func entries(data: RefCounted, category: String) -> Array:
	var table: Dictionary
	match category:
		"missions": table = data.missions
		"classes": table = data.classes
		"skills": table = data.skills
		"statuses": table = data.statuses
		"items": table = data.items
		"terrain": table = data.terrain
		"weather": table = data.weather
	var result := table.values()
	result.sort_custom(func(a: Variant, b: Variant) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return result


## The id `entry` is filed under; terrain is keyed by its map symbol.
static func id_of(category: String, entry: Variant) -> String:
	return entry.symbol if category == "terrain" else entry.id


static func size_of(data: RefCounted, category := "") -> int:
	if category != "":
		return entries(data, category).size()
	var total := 0
	for each in CATEGORIES:
		total += entries(data, each).size()
	return total


## Notes a class, the skills it learns and the conditions they cause.
func note_class(class_def: Defs.ClassDef) -> int:
	var found := 1 if note("classes", class_def.id) else 0
	for entry: Dictionary in class_def.full_learnset():
		found += note_action(entry["skill"])
	return found


func note_action(action: Defs.ActionDef) -> int:
	var found := 1 if note("skills", action.id) else 0
	for effect in action.effects:
		if effect.status != null and note("statuses", effect.status.id):
			found += 1
	return found


func note_item(item: Defs.ItemDef) -> int:
	var found := 1 if note("items", item.id) else 0
	for action: Defs.ActionDef in [item.attack, item.use]:
		if action == null:
			continue
		for effect in action.effects:
			if effect.status != null and note("statuses", effect.status.id):
				found += 1
	return found


## Notes the mission, everyone who fought, the ground of the whole map and the
## weather. Returns how many entries were new.
func note_battle(battle: RefCounted) -> int:
	var found := 1 if note("missions", battle.mission_id) else 0
	for unit in battle.units:
		if unit.team != 0 and not unit.is_alive() and unit.summoner == null:
			var class_id: String = unit.character.class_def.id
			felled[class_id] = felled.get(class_id, 0) + 1
		found += note_class(unit.character.class_def)
		for condition: Variant in unit.conditions:
			if note("statuses", condition.status.id):
				found += 1
	for y in battle.grid.height:
		for x in battle.grid.width:
			if note("terrain", battle.grid.terrain_at(Vector2i(x, y)).symbol):
				found += 1
	if battle.field != null and battle.field.weather != null and note("weather", battle.field.weather.id):
		found += 1
	return found


## Notes the company's classes, everything it carries and the stores.
func note_company(campaign: RefCounted) -> int:
	var found := 0
	for member: Variant in campaign.roster:
		found += note_class(member.class_def)
		for slot: String in member.equipment:
			found += note_item(member.equipment[slot])
	for item in campaign.inventory.items():
		found += note_item(item)
	return found


func to_dict() -> Dictionary:
	var result := {}
	for category: String in seen:
		var ids: Array = seen[category].keys()
		ids.sort()
		result[category] = ids
	result["felled"] = felled.duplicate()
	return result


## Takes the ids of `saved` that are lists of strings, and the counts of foes
## felled that are whole and above zero, ignoring the rest.
func apply_dict(saved: Variant) -> void:
	clear()
	if not saved is Dictionary:
		return
	var counts: Variant = saved.get("felled", {})
	if counts is Dictionary:
		for class_id: Variant in counts:
			var count: Variant = counts[class_id]
			if class_id is String and (count is int or count is float) and count > 0:
				felled[class_id] = int(count)
	for category: Variant in saved:
		var ids: Variant = saved[category]
		if not seen.has(category) or not ids is Array:
			continue
		for id: Variant in ids:
			if id is String:
				note(category, id)
