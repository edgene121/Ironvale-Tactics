extends RefCounted
## The hall of heroes: what each hero of the company has done over every
## battle they fought, won or lost, skirmishes included. Heroes lost for good
## keep their place in it.

const BattleLog := preload("res://scripts/battle_log.gd")

## Lifetime figures kept for every hero, in the order the hall shows them.
const STATS: Array[String] = [
	"battles", "victories", "kills", "damage_dealt", "damage_taken", "healing", "statuses", "falls", "distance", "mvp",
]
const STAT_NAMES := {
	"battles": "Battles", "victories": "Victories", "kills": "Foes felled", "damage_dealt": "Damage dealt",
	"damage_taken": "Damage taken", "healing": "Healing", "statuses": "Conditions", "falls": "Times fallen",
	"distance": "Cells marched", "mvp": "Most valuable",
}
## The tally fields that add straight into a stat of the same name.
const FROM_TALLY: Array[String] = ["kills", "damage_dealt", "damage_taken", "healing", "statuses", "falls", "distance"]

## Hero name -> {stat: amount}, in the order heroes first fought.
var records := {}


## Adds a decided battle: every hero in `heroes` fought it, whether or not
## they did anything, and the most valuable hero of a victory is noted.
func add_battle(record: BattleLog, won: bool, hero_team: int, heroes: Array[String]) -> void:
	var tallies := {}
	for tally: BattleLog.Tally in record.standings(hero_team):
		tallies[tally.name] = tally
	var best: BattleLog.Tally = record.most_valuable(hero_team) if won else null
	for hero in heroes:
		var entry := _entry(hero)
		entry["battles"] += 1
		if won:
			entry["victories"] += 1
		var tally: BattleLog.Tally = tallies.get(hero)
		if tally == null:
			continue
		for stat in FROM_TALLY:
			entry[stat] += tally.get(stat)
		if tally == best:
			entry["mvp"] += 1


func stat(hero: String, stat_name: String) -> int:
	return records.get(hero, {}).get(stat_name, 0)


## The company's total of `stat_name`.
func total(stat_name: String) -> int:
	var sum := 0
	for hero: String in records:
		sum += stat(hero, stat_name)
	return sum


## The highest of `stat_name` any one hero has.
func best(stat_name: String) -> int:
	var top := 0
	for hero: String in records:
		top = maxi(top, stat(hero, stat_name))
	return top


## The hero with the highest `stat_name`, or "" in an empty hall.
func leader(stat_name: String) -> String:
	var found := ""
	for hero: String in records:
		if found == "" or stat(hero, stat_name) > stat(found, stat_name):
			found = hero
	return found



func _entry(hero: String) -> Dictionary:
	if not records.has(hero):
		var fresh := {}
		for stat_name in STATS:
			fresh[stat_name] = 0
		records[hero] = fresh
	return records[hero]


## Fills an entry for `hero` as saved. The caller checks the names.
func restore(hero: String, saved: Dictionary) -> void:
	var entry := _entry(hero)
	for stat_name in STATS:
		entry[stat_name] = maxi(int(saved.get(stat_name, 0)), 0)
