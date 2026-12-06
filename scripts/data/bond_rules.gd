extends RefCounted
## How support bonds between heroes grow and what they give, parsed from
## data/bonds.json.

const Reader := preload("res://scripts/data/data_reader.gd")


## One step up in a bond.
class Rank:
	var name: String
	## Bond points needed to reach it.
	var points: int
	## Added to the damage a hero deals while the partner stands beside them.
	var damage := 0
	## Taken off the damage a hero receives while the partner stands beside them.
	var guard := 0


var ranks: Array[Rank] = []
## Points a pair earns when one of them acts usefully beside the other.
var side_by_side := 0
## Extra points when that action fells a foe.
var shared_kill := 0
## Points for healing, curing or strengthening the partner, from any distance.
var aid := 0
## Starting class id -> {"open": Array[String], "reply": Array[String]}, one line
## per rank. "{name}" stands for the other hero.
var talks := {}


func _init(reader: Reader, classes: Dictionary) -> void:
	for entry: Reader in reader.children("ranks"):
		var rank := Rank.new()
		rank.name = entry.text("name")
		rank.points = entry.integer("points")
		rank.damage = entry.integer("damage", 0)
		rank.guard = entry.integer("guard", 0)
		if rank.points < 1 or (not ranks.is_empty() and rank.points <= ranks[-1].points):
			entry.error("each rank needs more points than the one before")
		if rank.damage < 0 or rank.guard < 0:
			entry.error("bonuses cannot be negative")
		entry.finish()
		ranks.append(rank)
	if ranks.is_empty():
		reader.error("at least one rank is needed")
	var earning := reader.child("points") as Reader
	side_by_side = earning.integer("side_by_side")
	shared_kill = earning.integer("shared_kill", 0)
	aid = earning.integer("aid", 0)
	earning.finish()
	var lines := reader.keyed_children("talks", {})
	for class_id: String in lines:
		var entry: Reader = lines[class_id]
		var definition: Variant = classes.get(class_id)
		if definition == null or definition.advances_from != "":
			entry.error("talks belong to a starting class")
		var voice := {"open": entry.strings("open"), "reply": entry.strings("reply")}
		for part: String in voice:
			if voice[part].size() != ranks.size():
				entry.error("'%s' needs one line per rank" % part)
		entry.finish()
		talks[class_id] = voice
	reader.finish()


## The highest rank reached with `points`, counting from 1, or 0 for none.
func rank_for(points: int) -> int:
	var reached := 0
	for i in ranks.size():
		if points >= ranks[i].points:
			reached = i + 1
	return reached


## Points beyond the top rank serve no purpose.
func most_points() -> int:
	return ranks[-1].points if not ranks.is_empty() else 0


func rank_name(rank: int) -> String:
	return ranks[rank - 1].name if rank >= 1 and rank <= ranks.size() else "-"


func damage_bonus(rank: int) -> int:
	return ranks[rank - 1].damage if rank >= 1 and rank <= ranks.size() else 0


func guard_bonus(rank: int) -> int:
	return ranks[rank - 1].guard if rank >= 1 and rank <= ranks.size() else 0


## What one hero of `class_id` says at `rank`, as "open" or "reply".
func line(class_id: String, part: String, rank: int) -> String:
	var voice: Dictionary = talks.get(class_id, {})
	var said: Array = voice.get(part, [])
	return said[rank - 1] if rank >= 1 and rank <= said.size() else "..."
