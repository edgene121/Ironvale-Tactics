extends RefCounted
## One achievement from data/achievements.json, and how to tell whether it has
## been earned.
##
## Kinds: "hero" (one hero's lifetime `stat` reaches `total`), "company" (the
## company's lifetime `stat`), "battle" (one hero's `stat` in a single won
## battle), "flawless" (a battle won without a hero falling), "missions"
## (missions won in a campaign), "ending" (an ending reached; `ending` empty
## for any), "ironman" (an ironman campaign finished), "promotions",
## "bonds" (pairs at the top rank), "talents" (talents learned across the
## company), "skirmishes" (skirmishes won, ever), "maps" (maps saved) and
## "codex" (codex entries found, ever) and "medals" (gold medals held in a
## campaign).

const Hall := preload("res://scripts/campaign/hall.gd")
const Medals := preload("res://scripts/campaign/medals.gd")
const Reader := preload("res://scripts/data/data_reader.gd")

const KINDS: Array[String] = [
	"hero", "company", "battle", "flawless", "missions", "ending", "ironman", "promotions", "bonds", "talents",
	"skirmishes", "maps", "codex", "medals",
]
## Kinds that need a stat, and kinds that count up to a total.
const WITH_STAT: Array[String] = ["hero", "company", "battle"]
const ONCE: Array[String] = ["flawless", "ending", "ironman"]

var id: String
var name: String
var description: String
var kind: String
var stat := ""
var total := 1
var ending := ""


func _init(achievement_id: String, reader: Reader) -> void:
	id = achievement_id
	name = reader.text("name")
	description = reader.text("description")
	kind = reader.choice("kind", KINDS)
	if WITH_STAT.has(kind):
		stat = reader.choice("stat", Hall.FROM_TALLY + ["mvp", "battles", "victories"])
	if not ONCE.has(kind):
		total = reader.integer("total")
		if total < 1:
			reader.error("'total' must be at least 1")
	if kind == "ending":
		ending = reader.text("ending", "")
	reader.finish()


## How far towards the achievement `context` is, as (reached, needed). See
## Profile.context for what it holds.
func progress(context: Dictionary) -> Vector2i:
	var campaign: RefCounted = context.get("campaign")
	var record: RefCounted = context.get("record")
	var won: bool = context.get("won", false)
	var reached := 0
	match kind:
		"hero":
			reached = campaign.hall.best(stat) if campaign != null else 0
		"company":
			reached = campaign.hall.total(stat) if campaign != null else 0
		"battle":
			if record != null and won:
				for tally: RefCounted in record.standings(0):
					reached = maxi(reached, tally.get(stat))
		"flawless":
			if record != null and won and not record.standings(0).is_empty():
				reached = 1 if record.standings(0).all(func(tally: RefCounted) -> bool: return tally.falls == 0) else 0
		"missions":
			reached = campaign.progress if campaign != null else 0
		"ending":
			if campaign != null and campaign.ending_id != "":
				reached = 1 if ending == "" or ending == campaign.ending_id else 0
		"ironman":
			reached = 1 if campaign != null and campaign.is_ironman() and campaign.is_complete() else 0
		"promotions":
			if campaign != null:
				reached = campaign.roster.filter(func(member: RefCounted) -> bool: return member.is_promoted()).size()
		"bonds":
			if campaign != null and campaign.bonds.rules != null:
				var top: int = campaign.bonds.rules.ranks.size()
				reached = campaign.bonds.pairs().filter(func(pair: RefCounted) -> bool:
					return campaign.bonds.rank(pair.first, pair.second) >= top
				).size()
		"talents":
			if campaign != null:
				for member: RefCounted in campaign.roster:
					reached += member.talents.size()
		"skirmishes":
			reached = context.get("skirmish_wins", 0)
		"maps":
			reached = context.get("maps", 0)
		"codex":
			reached = context.get("codex", 0)
		"medals":
			if campaign != null:
				reached = Medals.count(campaign.medals)
	return Vector2i(mini(reached, total), total)


func is_met(context: Dictionary) -> bool:
	var at := progress(context)
	return at.x >= at.y
