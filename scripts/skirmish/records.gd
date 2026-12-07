extends RefCounted
## The best victory on each skirmish: fewest turns, then fewest heroes fallen.
## A skirmish is known by its seed and difficulty, and by the map when it was
## drawn in the editor, so the same key always means the same fight. Kept in
## the profile, with a seed of the day that everyone gets on the same date.

## A record: the turn the battle was won on, heroes who fell, and when.
const FIELDS: Array[String] = ["turns", "falls", "when"]
## How many records the list shows, best first.
const SHOWN := 10

## Key -> {"turns", "falls", "when"}.
var best := {}


## "harbour|42|hard" for a drawn map, "|42|hard" for generated ground.
static func key_for(map_name: String, seed_text: String, difficulty_id: String) -> String:
	return "%s|%s|%s" % [map_name, seed_text.strip_edges(), difficulty_id]


## The seed everyone gets on `date` (a Time date dictionary).
static func daily_seed(date: Dictionary) -> String:
	return "day-%04d-%02d-%02d" % [date["year"], date["month"], date["day"]]


static func today() -> String:
	return daily_seed(Time.get_date_dict_from_system())


## Whether `a` beats `b`: fewer turns, or as few turns and fewer falls.
static func beats(a: Dictionary, b: Dictionary) -> bool:
	return a["turns"] < b["turns"] or (a["turns"] == b["turns"] and a["falls"] < b["falls"])


## Records a victory. Returns whether it is the new best for `key`.
func submit(key: String, turns: int, falls: int, when := 0) -> bool:
	var entry := {"turns": turns, "falls": falls, "when": when}
	if best.has(key) and not beats(entry, best[key]):
		return false
	best[key] = entry
	return true


func record(key: String) -> Dictionary:
	return best.get(key, {})


## "Won on turn 5, with 1 fallen" for a record, or "" for none.
static func describe(entry: Dictionary) -> String:
	if entry.is_empty():
		return ""
	var fallen := "no hero fallen" if entry["falls"] == 0 else "%d fallen" % entry["falls"]
	return "Won on turn %d, %s" % [entry["turns"], fallen]


## Who the key is: "Seed 42, hard" or "Harbour, seed 42, hard".
static func title(key: String) -> String:
	var parts := key.split("|")
	if parts.size() != 3:
		return key
	var text := "Seed %s, %s" % [parts[1], parts[2]]
	return text if parts[0] == "" else "%s, %s" % [parts[0], text.to_lower()]


## Keys by their records, best first.
func ranked() -> Array[String]:
	var keys: Array[String] = []
	keys.assign(best.keys())
	keys.sort_custom(func(a: String, b: String) -> bool:
		return beats(best[a], best[b]) or (not beats(best[b], best[a]) and a < b)
	)
	return keys.slice(0, SHOWN)


func to_dict() -> Dictionary:
	return best.duplicate(true)


## Takes the records of `saved` that have whole, sensible figures.
func apply_dict(saved: Variant) -> void:
	best.clear()
	if not saved is Dictionary:
		return
	for key: Variant in saved:
		var entry: Variant = saved[key]
		if not key is String or not entry is Dictionary:
			continue
		if not FIELDS.all(func(field: String) -> bool: return entry.has(field) and (entry[field] is float or entry[field] is int)):
			continue
		if entry["turns"] < 1 or entry["falls"] < 0:
			continue
		best[key] = {"turns": int(entry["turns"]), "falls": int(entry["falls"]), "when": int(entry["when"])}
