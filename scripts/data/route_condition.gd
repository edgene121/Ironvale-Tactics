extends RefCounted
## When a mission of the campaign is open to the company, or an ending is
## reached: flags set by earlier missions, missions taken, bonds grown and
## heroes still in the company. Every part given must hold; an empty
## condition always holds.
##
## Written as {"flags": [..], "unless": [..], "took": [..],
## "bonds": {"rank": "B", "pairs": 2}, "bond": {"between": [a, b], "rank": "A"},
## "heroes": 6}.

const BondRules := preload("res://scripts/data/bond_rules.gd")
const Reader := preload("res://scripts/data/data_reader.gd")

## Flags that must all be set, and flags none of which may be.
var flags: Array[String] = []
var unless: Array[String] = []
## Missions that must have been won on the way.
var took: Array[String] = []
## At least `bond_pairs` pairs of heroes at `bond_rank` or above.
var bond_rank := 0
var bond_pairs := 0
## Two heroes who must share a bond of at least `pair_rank`.
var pair: Array[String] = []
var pair_rank := 0
## The company must still count this many heroes.
var heroes := 0


## An empty condition when `reader` is null.
func _init(reader: Reader = null, bond_rules: BondRules = null) -> void:
	if reader == null:
		return
	flags = reader.strings("flags", [])
	unless = reader.strings("unless", [])
	took = reader.strings("took", [])
	heroes = reader.integer("heroes", 0)
	if heroes < 0:
		reader.error("'heroes' cannot be negative")
	if reader.has("bonds"):
		var bonds := reader.child("bonds") as Reader
		bond_rank = _rank(bonds, bond_rules)
		bond_pairs = bonds.integer("pairs", 1)
		if bond_pairs < 1:
			bonds.error("'pairs' must be at least 1")
		bonds.finish()
	if reader.has("bond"):
		var bond := reader.child("bond") as Reader
		pair = bond.strings("between")
		pair_rank = _rank(bond, bond_rules)
		if pair.size() != 2 or pair[0] == pair[1]:
			bond.error("'between' must name two heroes")
		bond.finish()
	reader.finish()


func is_empty() -> bool:
	return flags.is_empty() and unless.is_empty() and took.is_empty() and bond_pairs == 0 and pair.is_empty() and heroes == 0


## Whether the condition holds for `campaign`, which offers flags(), taken,
## bonds and roster as a Campaign does.
func holds(campaign: RefCounted) -> bool:
	var set_flags: Dictionary = campaign.flags()
	if flags.any(func(flag: String) -> bool: return not set_flags.has(flag)):
		return false
	if unless.any(func(flag: String) -> bool: return set_flags.has(flag)):
		return false
	var won: Array[String] = campaign.taken.slice(0, campaign.progress)
	if took.any(func(id: String) -> bool: return not won.has(id)):
		return false
	if campaign.roster.size() < heroes:
		return false
	if bond_pairs > 0 and _pairs_at(campaign, bond_rank) < bond_pairs:
		return false
	if not pair.is_empty() and campaign.bonds.rank(pair[0], pair[1]) < pair_rank:
		return false
	return true


## What has to happen, in words, for the briefing. `rank_name` turns a rank
## number into its letter.
func describe(rank_name: Callable) -> String:
	var parts: Array[String] = []
	for flag in flags:
		parts.append(flag.replace("_", " "))
	for flag in unless:
		parts.append("not " + flag.replace("_", " "))
	if not took.is_empty():
		parts.append("having fought at " + ", ".join(took))
	if bond_pairs > 0:
		parts.append("%d %s at bond rank %s or better" % [bond_pairs, "pair" if bond_pairs == 1 else "pairs", rank_name.call(bond_rank)])
	if not pair.is_empty():
		parts.append("%s and %s at bond rank %s" % [pair[0], pair[1], rank_name.call(pair_rank)])
	if heroes > 0:
		parts.append("at least %d heroes" % heroes)
	return "; ".join(parts)


## Mission ids and hero names the condition names, to be checked once the
## whole campaign is read.
func missions_named() -> Array[String]:
	return took


func heroes_named() -> Array[String]:
	return pair


static func _pairs_at(campaign: RefCounted, rank: int) -> int:
	var count := 0
	var names := {}
	for member: RefCounted in campaign.roster:
		names[member.name] = true
	for bond: RefCounted in campaign.bonds.pairs():
		if names.has(bond.first) and names.has(bond.second) and campaign.bonds.rank(bond.first, bond.second) >= rank:
			count += 1
	return count


static func _rank(reader: Reader, bond_rules: BondRules) -> int:
	if bond_rules == null:
		reader.error("bond conditions need the rules in data/bonds.json")
		return 0
	var names: Array[String] = []
	for rank in bond_rules.ranks:
		names.append(rank.name)
	return names.find(reader.choice("rank", names)) + 1
