extends RefCounted
## Support bonds of a company: points every pair of heroes has earned by fighting
## side by side, and which of their talks they have had in camp. Heroes are known
## by name, which is unique within a company.

const BondRules := preload("res://scripts/data/bond_rules.gd")
const Character := preload("res://scripts/character.gd")


class Pair:
	var first: String
	var second: String
	var points := 0
	## The highest rank whose talk has been heard.
	var heard := 0

	func _init(a: String, b: String) -> void:
		first = a
		second = b

	func has(hero: String) -> bool:
		return first == hero or second == hero

	func partner_of(hero: String) -> String:
		return second if hero == first else first


## A pair reaching a new rank.
class Milestone:
	var first: String
	var second: String
	var rank: int


## Null when the game has no bond rules, in which case bonds never grow.
var rules: BondRules
## Key from `key_of` -> Pair, in the order pairs first earned points.
var _pairs := {}


func _init(bond_rules: BondRules) -> void:
	rules = bond_rules


static func key_of(a: String, b: String) -> String:
	return "%s\n%s" % ([a, b] if a < b else [b, a])


func pair(a: String, b: String) -> Pair:
	return _pairs.get(key_of(a, b))


func pairs() -> Array[Pair]:
	var result: Array[Pair] = []
	result.assign(_pairs.values())
	return result


func points(a: String, b: String) -> int:
	var found := pair(a, b)
	return found.points if found != null else 0


func rank(a: String, b: String) -> int:
	return rules.rank_for(points(a, b)) if rules != null else 0


func rank_name(value: int) -> String:
	return rules.rank_name(value) if rules != null else "-"


## Adds points to a pair. Returns the new rank when one was reached, else 0.
func add(a: String, b: String, amount: int) -> int:
	if rules == null or amount <= 0 or a == b:
		return 0
	var found := pair(a, b)
	if found == null:
		found = Pair.new(mini_name(a, b), maxi_name(a, b))
		_pairs[key_of(a, b)] = found
	var before := rules.rank_for(found.points)
	found.points = mini(found.points + amount, rules.most_points())
	var after := rules.rank_for(found.points)
	return after if after > before else 0


## Restores a pair as saved. The caller checks the values.
func restore(a: String, b: String, earned: int, heard: int) -> void:
	var found := Pair.new(mini_name(a, b), maxi_name(a, b))
	found.points = earned
	found.heard = heard
	_pairs[key_of(a, b)] = found


## Pairs within `names` with a talk not yet heard.
func pending(names: Array[String]) -> Array[Pair]:
	var result: Array[Pair] = []
	if rules == null:
		return result
	for found: Pair in _pairs.values():
		if names.has(found.first) and names.has(found.second) and rules.rank_for(found.points) > found.heard:
			result.append(found)
	return result


## The next unheard talk of a pair, as lines of "Name: words". Empty when there
## is none. Hearing it moves the pair on to the following one.
func hear(a: Character, b: Character) -> Array[String]:
	var found := pair(a.name, b.name)
	var lines: Array[String] = []
	if found == null or rules.rank_for(found.points) <= found.heard:
		return lines
	found.heard += 1
	return conversation(a, b, found.heard)


## The talk two heroes have on reaching `level`. They take turns to open it.
func conversation(a: Character, b: Character, level: int) -> Array[String]:
	var first: Character = a if a.name < b.name else b
	var second: Character = b if first == a else a
	var opener: Character = first if level % 2 == 1 else second
	var other: Character = second if opener == first else first
	var opening := rules.line(opener.class_def.root().id, "open", level)
	var reply := rules.line(other.class_def.root().id, "reply", level)
	var lines: Array[String] = [
		"%s: %s" % [opener.name, opening.format({"name": other.name})],
		"%s: %s" % [other.name, reply.format({"name": opener.name})],
	]
	return lines


## Pairs whose rank is higher here than in `earlier`.
func milestones_since(earlier: RefCounted) -> Array[Milestone]:
	var result: Array[Milestone] = []
	for found: Pair in _pairs.values():
		var now := rank(found.first, found.second)
		if now > earlier.rank(found.first, found.second):
			var milestone := Milestone.new()
			milestone.first = found.first
			milestone.second = found.second
			milestone.rank = now
			result.append(milestone)
	return result


## Forgets every pair that includes `hero`, as when a hero is lost for good.
func forget(hero: String) -> void:
	for key: String in _pairs.keys():
		if _pairs[key].has(hero):
			_pairs.erase(key)


func clone() -> RefCounted:
	var copy: RefCounted = get_script().new(rules)
	for found: Pair in _pairs.values():
		copy.restore(found.first, found.second, found.points, found.heard)
	return copy


static func mini_name(a: String, b: String) -> String:
	return a if a < b else b


static func maxi_name(a: String, b: String) -> String:
	return b if a < b else a
