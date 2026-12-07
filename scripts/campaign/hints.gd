extends RefCounted
## Field notes: a short word on each thing a battle brings that the player may
## not have met before, given once and then remembered in the profile.

const Defs := preload("res://scripts/data/defs.gd")
const Unit := preload("res://scripts/unit.gd")

## Every note, in the order they are given.
const NOTES := {
	"reach": "Reach the marked cell with any hero before the turn limit runs out. Beating every foe also wins.",
	"survive": "Hold out until the last turn. Foes keep coming; nobody has to fall.",
	"defeat_leader": "Strike down the enemy leader, marked with a gold ring, and the rest give up.",
	"reinforcements": "More foes will arrive during the battle. Keep something in reserve.",
	"fog": "Fog: nobody sees further than a few cells, and hidden foes cannot be targeted.",
	"weather": "The weather changes this battle. Its effects are listed in the briefing and the codex.",
	"lightning": "Lightning strikes anyone who starts a turn on high ground or in the air.",
	"fire": "Long grass and palisades burn. Fire skills set them alight, and fire spreads every round.",
	"structure": "Palisades and gates can be attacked like a unit until they break.",
	"height": "Striking down from a hill adds damage.",
	"lever": "A lever changes ground elsewhere. Pull it (E) from beside it.",
	"chest": "Open a chest (E) from beside it for gold and items before a foe carries it off.",
	"trap": "Traps are hidden until a hero stands beside one; stopping on one hurts and roots.",
	"ballista": "Anyone on foot standing on a ballista can loose its bolts instead of acting.",
	"ladder": "A ladder makes a wall climbable for the side that set it, until it is pushed down.",
	"flyers": "Flyers cross any ground and take no cover from it. Bows hit them for half again.",
	"riders": "Riders are quick in the open but slow in woods, and lances hit them for half again.",
	"summoner": "Necromancers raise skeletons, which crumble when their master falls.",
	"aura": "A standard bearer rallies the foes around it each turn. Strike it first or draw them apart.",
}

## Note id -> true, for those already given.
var seen := {}


## The notes `battle` calls for, in order, whether seen or not.
static func relevant(battle: RefCounted) -> Array[String]:
	var found := {}
	var kind: String = battle.objective.kind
	if NOTES.has(kind):
		found[kind] = true
	if not battle.waves.is_empty():
		found["reinforcements"] = true
	var sky: Defs.WeatherDef = battle.field.weather
	if sky != null:
		found["weather"] = true
		if sky.sight > 0:
			found["fog"] = true
		if sky.lightning > 0:
			found["lightning"] = true
	var grid: RefCounted = battle.grid
	for y in grid.height:
		for x in grid.width:
			var ground: Defs.TerrainDef = grid.terrain_at(Vector2i(x, y))
			if ground.flammable:
				found["fire"] = true
			if ground.durability > 0:
				found["structure"] = true
			if ground.height > 0:
				found["height"] = true
	for object: Variant in battle.objects:
		found[object.kind] = true
	for unit: Unit in battle.units:
		if unit.team != Unit.Team.ENEMY:
			continue
		var class_def := unit.character.class_def
		if unit.is_flying():
			found["flyers"] = true
		if class_def.mount != null:
			found["riders"] = true
		if class_def.aura != null:
			found["aura"] = true
		if unit.skills().any(func(action: Defs.ActionDef) -> bool: return action.summon_effect() != null):
			found["summoner"] = true
	var result: Array[String] = []
	for id: String in NOTES:
		if found.has(id):
			result.append(id)
	return result


## The notes of `battle` not given yet.
func fresh(battle: RefCounted) -> Array[String]:
	var result: Array[String] = []
	for id in relevant(battle):
		if not seen.has(id):
			result.append(id)
	return result


func mark(id: String) -> void:
	if NOTES.has(id):
		seen[id] = true


func to_list() -> Array:
	var ids := seen.keys()
	ids.sort()
	return ids


func apply_list(saved: Variant) -> void:
	seen.clear()
	if saved is Array:
		for id: Variant in saved:
			if id is String:
				mark(id)
