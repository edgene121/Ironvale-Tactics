extends RefCounted
## Turns rules and definitions into text for the player. Everything is derived
## from the data, so descriptions cannot drift from behaviour.

const Actions := preload("res://scripts/actions.gd")
const BattleLog := preload("res://scripts/battle_log.gd")
const CampRules := preload("res://scripts/data/camp_rules.gd")
const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const MapObject := preload("res://scripts/map_object.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Unit := preload("res://scripts/unit.gd")

const STAT_NAMES := {
	"hp": "HP", "sp": "SP", "attack": "Attack", "magic": "Magic",
	"defense": "Defense", "resistance": "Resist", "movement": "Move",
}


## "Attack +3, Move -1"
static func modifiers(changes: Dictionary) -> String:
	var parts: Array[String] = []
	for stat in Defs.STATS:
		if changes.get(stat, 0) != 0:
			parts.append("%s %+d" % [STAT_NAMES[stat], changes[stat]])
	return ", ".join(parts)


## What a talent gives and needs: "Attack +2. Needs Zeal."
static func talent(entry: RefCounted) -> String:
	var parts: Array[String] = []
	if not entry.modifiers.is_empty():
		parts.append(modifiers(entry.modifiers) + ".")
	if entry.skill != null:
		parts.append("Teaches %s (%d SP): %s" % [entry.skill.name, entry.skill.cost, entry.skill.description])
	if not entry.requires.is_empty():
		parts.append("Needs %s." % " and ".join(PackedStringArray(entry.requires.map(
			func(talent_id: String) -> String: return talent_id.capitalize()
		))))
	return " ".join(parts)


static func span(low: int, high: int) -> String:
	return str(low) if low == high else "%d-%d" % [low, high]


static func effect(entry: Defs.EffectDef) -> String:
	match entry.kind:
		"damage":
			var parts: Array[String] = []
			if entry.power > 0:
				parts.append("%d%% %s" % [entry.power, "attack" if entry.school == "physical" else "magic"])
			if entry.bonus > 0:
				parts.append(str(entry.bonus))
			var text := "%s damage (%s)" % [entry.school.capitalize(), " + ".join(parts)]
			if entry.wounded_power > 0:
				text += ", %d%% below half health" % entry.wounded_power
			if entry.drain > 0:
				text += ", drains %d%%" % entry.drain
			text += versus(entry.versus)
			return text
		"heal":
			if entry.power == 0:
				return "Restores %d HP" % entry.bonus
			var extra := " + %d" % entry.bonus if entry.bonus > 0 else ""
			return "Heals %d%% of magic%s" % [entry.power, extra]
		"restore_sp":
			return "Restores %d SP" % entry.bonus
		"push":
			return "Pushes back %d" % entry.distance
		"status":
			return "%s for %d turn(s): %s" % [entry.status.name, entry.duration, entry.status.description]
		"cleanse":
			return "Cures ailments"
		"swap":
			return "Trades places with the target"
		"summon":
			return "Calls up a %s (at most %d at once)" % [entry.summoned.name.to_lower() if entry.summoned else entry.summon_id, entry.limit]
	return entry.kind


## A multi-line account of an action, with the range `actor` would have, or
## "weapon range" with no actor.
static func action(entry: Defs.ActionDef, actor: Unit) -> String:
	var lines: Array[String] = [entry.name]
	if entry.description != "":
		lines.append(entry.description)
	var facts: Array[String] = []
	if entry.target == "self":
		facts.append("Centred on the user")
	elif actor == null and entry.uses_weapon_range:
		facts.append("Weapon range")
	else:
		var reach := Actions.range_of(actor, entry)
		facts.append("Range " + span(reach.x, reach.y))
	if entry.radius > 0:
		var who: String = {"enemies": "foes", "allies": "allies", "all": "everyone"}[entry.affects]
		facts.append("radius %d, hits %s" % [entry.radius, who])
	if entry.cost > 0:
		facts.append("%d SP" % entry.cost)
	lines.append(", ".join(facts))
	for part in entry.effects:
		lines.append(effect(part))
	return "\n".join(lines)


static func item(entry: Defs.ItemDef) -> String:
	var facts: Array[String] = []
	if entry.attack != null:
		var kind: String = entry.attack.effects[0].school
		facts.append("%s %s, range %s" % [kind.capitalize(), entry.type, span(entry.attack.min_range, entry.attack.max_range)])
		var against := versus(entry.attack.effects[0].versus)
		if against != "":
			facts.append(against.trim_prefix(", "))
		for part in entry.attack.effects.slice(1):
			facts.append("inflicts " + part.status.name.to_lower())
	elif entry.type != "":
		facts.append(entry.type.capitalize() + " armour")
	elif entry.slot == "accessory":
		facts.append("Accessory")
	elif entry.slot == "material":
		facts.append("Material")
	if not entry.modifiers.is_empty():
		facts.append(modifiers(entry.modifiers))
	if entry.use != null:
		return entry.description
	return "%s. %s" % [", ".join(facts), entry.description]



## ", 150% against mounted" for a damage effect's special targets, or "".
static func versus(against: Dictionary) -> String:
	var parts: Array[String] = []
	for move_type: String in against:
		parts.append("%d%% against %s" % [against[move_type], move_type])
	return "" if parts.is_empty() else ", " + ", ".join(parts)


## How a unit gets about: "Mounted on a warhorse (+2 Move)", "Flying" or "".
static func movement(unit: Unit) -> String:
	var ride := unit.mount()
	if ride != null:
		return "Riding a %s (%s)" % [ride.name.to_lower(), modifiers(ride.modifiers)]
	if unit.is_flying():
		return "Flying: any ground costs 1, no cover"
	if unit.can_ride():
		return "On foot"
	return ""


## "40 gold, 2 iron ore, 1 hardwood"
static func recipe_cost(recipe: CampRules.Recipe) -> String:
	var parts: Array[String] = []
	if recipe.gold > 0:
		parts.append("%d gold" % recipe.gold)
	for material: Defs.ItemDef in recipe.materials:
		parts.append("%d %s" % [recipe.materials[material], material.name.to_lower()])
	return ", ".join(parts)


## "Brenna: 42 damage, 3 kills" for a unit's part in a battle.
static func tally(entry: BattleLog.Tally) -> String:
	var parts: Array[String] = []
	if entry.damage_dealt > 0:
		parts.append("%d damage" % entry.damage_dealt)
	if entry.healing > 0:
		parts.append("%d healed" % entry.healing)
	if entry.kills > 0:
		parts.append("%d %s" % [entry.kills, "kill" if entry.kills == 1 else "kills"])
	if entry.statuses > 0:
		parts.append("%d %s" % [entry.statuses, "status" if entry.statuses == 1 else "statuses"])
	return "%s: %s" % [entry.name, ", ".join(parts) if not parts.is_empty() else "held the line"]

## What wearing `candidate` would change for this character.
static func equip_difference(character: Character, candidate: Defs.ItemDef) -> String:
	var changed: Character = character.clone()
	changed.equipment[candidate.slot] = candidate
	var difference := {}
	for stat in Defs.STATS:
		difference[stat] = changed.stat(stat) - character.stat(stat)
	var text := modifiers(difference)
	if candidate.attack != null:
		var old := character.weapon().attack
		var new := candidate.attack
		if old.min_range != new.min_range or old.max_range != new.max_range:
			text += ("; " if text != "" else "") + "range " + span(new.min_range, new.max_range)
	return text if text != "" else "no stat change"


static func outcome(result: Actions.Outcome) -> String:
	var parts: Array[String] = []
	if result.damage > 0:
		var end := ""
		if result.kills:
			end = " - falls!" if result.unit.phases.is_empty() else " - rises again!"
		parts.append("%d damage%s" % [result.damage, end])
	if result.drained > 0:
		parts.append("drains %d" % result.drained)
	if result.heal > 0:
		parts.append("heals %d" % result.heal)
	if result.sp > 0:
		parts.append("+%d SP" % result.sp)
	if result.swapper != null:
		parts.append("trades places")
	elif result.pushed:
		parts.append("pushed")
	for status in result.cleansed:
		parts.append("cures " + status.name.to_lower())
	for entry in result.inflicted:
		parts.append(entry.status.name.to_lower())
	return "%s: %s" % [result.unit.name, ", ".join(parts) if not parts.is_empty() else "no effect"]



static func weather(sky: Defs.WeatherDef) -> String:
	return "Weather: %s. %s" % [sky.name, sky.description]


static func commander(mood: Defs.CommanderDef) -> String:
	return "Enemy commander: %s. %s" % [mood.name, mood.description]


## "Palisade: 9 damage, breaks!" for an attack on an empty structure.
static func structure_hit(grid: Grid, cell: Vector2i, damage: int) -> String:
	var left := grid.structure_left(cell)
	var end := " - breaks!" if damage >= left else " (%d left)" % (left - damage)
	return "%s: %d damage%s" % [grid.terrain_at(cell).name, damage, end]


static func character_title(character: Character) -> String:
	var title := "%s, level %d" % [character.name, character.level]
	# Unnamed enemies are already called after their class.
	if character.name.begins_with(character.class_def.name):
		return title
	return title + " " + character.class_def.name


static func experience(character: Character) -> String:
	if character.level >= Character.MAX_LEVEL:
		return "XP: mastered"
	return "XP %d/%d" % [character.xp, Character.XP_PER_LEVEL]


## A line for each hero at the close of the campaign: who they became and
## who they grew closest to.
static func epilogue(campaign: SaveGame.Campaign) -> Array[String]:
	var lines: Array[String] = []
	for member in campaign.roster:
		var closest := ""
		var best := 0
		for other in campaign.roster:
			var rank := campaign.bonds.rank(member.name, other.name) if other != member else 0
			if rank > best:
				best = rank
				closest = other.name
		var title := "%s, level %d %s" % [member.name, member.level, member.class_def.name]
		if closest == "":
			lines.append("%s: rode on alone when the company parted." % title)
		else:
			lines.append("%s: stayed close to %s ever after (bond %s)." % [title, closest, campaign.bonds.rank_name(best)])
	return lines


## "Raider x3, Marksman x1", leaving out foes the campaign flags keep away.
static func enemy_roster(mission: MissionDef, flags: Dictionary = {}) -> String:
	var totals := {}
	for spawn in mission.enemies:
		if not spawn.appears(flags):
			continue
		var name := spawn.character.class_def.name
		totals[name] = totals.get(name, 0) + 1
	var parts: Array[String] = []
	for name: String in totals:
		parts.append("%s x%d" % [name, totals[name]])
	return ", ".join(parts)


## What an object on the map is and does, as the side that sees it knows it.
static func map_object(object: MapObject, terrain: Dictionary) -> String:
	match object.kind:
		"lever":
			var ground: Defs.TerrainDef = terrain.get(object.symbol)
			var into: String = ground.name.to_lower() if ground != null else object.symbol
			var state := "pulled; pull again to change the ground back" if object.pulled else "turns %d cells into %s" % [object.cells.size(), into]
			return "Lever: %s. Work it from beside it." % state
		"chest":
			if object.opened:
				return "Chest: empty."
			return "Chest: %s. Open it from beside it; a foe who does carries it off." % MapObject.contents(object.items, object.gold)
		"trap":
			return "Trap (sprung)." if object.sprung else "Trap: springs on the first foe of its maker to stop here."
		"ballista":
			if object.shots <= 0:
				return "Ballista: out of bolts."
			return "Ballista: %d bolts left. Anyone on foot standing here can loose one." % object.shots
		"ladder":
			if object.toppled:
				return "Ladder (pushed down)."
			return "Siege ladder: climbable. The other side can push it down from beside it."
	return ""



static func stock(counts: Dictionary) -> String:
	var parts: Array[String] = []
	for entry: Defs.ItemDef in counts:
		parts.append("%s x%d" % [entry.name, counts[entry]])
	return ", ".join(parts)


static func save(loaded: SaveGame.Loaded) -> String:
	if not loaded.errors.is_empty():
		return "Unreadable: " + loaded.errors[0]
	var campaign := loaded.campaign
	var where := "Campaign complete"
	if not campaign.is_complete():
		var mission := campaign.current_mission()
		var title := mission.name if mission != null else "a choice of roads"
		where = "Mission %d: %s" % [campaign.progress + 1, title]
	if loaded.battle != null:
		where += " (turn %d)" % loaded.battle.turn
	var bias: int = Time.get_time_zone_from_system()["bias"]
	@warning_ignore("integer_division")
	var local := loaded.saved_at / 1000 + bias * 60
	return "%s\n%d gold - saved %s" % [where, campaign.gold, Time.get_datetime_string_from_unix_time(local, true)]


## What taking up the advanced class `into` would mean for `character`.
static func promotion(character: Character, into: Defs.ClassDef) -> Array[String]:
	var lines: Array[String] = [into.description]
	if not into.bonus.is_empty():
		lines.append("At once: " + modifiers(into.bonus))
	var growth: Array[String] = []
	for stat in Defs.STATS:
		if into.growth.get(stat, 0) > 0:
			growth.append("%s %s" % [STAT_NAMES[stat], _hundredths(into.growth[stat])])
	lines.append("Growth per level: " + ", ".join(growth))
	for entry in into.learnset:
		var skill: Defs.ActionDef = entry["skill"]
		var when := "" if entry["level"] <= character.level else " at level %d" % entry["level"]
		lines.append("Learns %s%s: %s" % [skill.name, when, skill.description])
	if into.mount != null:
		var ride := into.mount
		lines.append("Rides a %s: %s, and may dismount in battle." % [ride.name.to_lower(), modifiers(ride.modifiers)])
	var gear := "Weapons: %s. Armour: %s." % [", ".join(into.weapons), ", ".join(into.armour)]
	var kit: Array[String] = []
	for slot: String in into.equipment:
		kit.append(into.equipment[slot].name)
	if not kit.is_empty():
		gear += " Receives " + ", ".join(kit) + "."
	lines.append(gear)
	return lines


## "2.5" for 250 hundredths.
static func _hundredths(value: int) -> String:
	return str(value / 100.0).trim_suffix(".0")


## "Paladin or Sentinel at level 6", or "" when the class has no promotions.
static func promotion_paths(character: Character) -> String:
	if character.is_promoted() or character.class_def.promotions.is_empty():
		return ""
	var names := character.class_def.promotions.map(func(option: Variant) -> String: return option.name)
	return "Promotion: %s at level %d" % [" or ".join(PackedStringArray(names)), Character.PROMOTION_LEVEL]


## A codex page for a class: where it comes from, stats, growth, how it moves,
## what it fights with and the skills it learns.
static func class_sheet(entry: Defs.ClassDef) -> Array[String]:
	var lines: Array[String] = [entry.description]
	if entry.base_class != null:
		lines.append("Advanced class of the %s: %s" % [entry.base_class.name.to_lower(), modifiers(entry.bonus)])
	else:
		var stats: Array[String] = []
		for stat in Defs.STATS:
			stats.append("%s %d" % [STAT_NAMES[stat], entry.base.get(stat, 0)])
		lines.append("At level 1: " + ", ".join(stats))
	var growth: Array[String] = []
	for stat in Defs.STATS:
		if entry.growth.get(stat, 0) > 0:
			growth.append("%s %s" % [STAT_NAMES[stat], _hundredths(entry.growth[stat])])
	if not growth.is_empty():
		lines.append("Growth per level: " + ", ".join(growth))
	var moves := "Flies over any ground" if entry.move_type == Defs.FLYING else "Moves on %s" % entry.move_type
	if entry.mount != null:
		moves += "; rides a %s (%s)" % [entry.mount.name.to_lower(), modifiers(entry.mount.modifiers)]
	lines.append(moves)
	if entry.aura != null:
		lines.append("Rallies allies within %d cells at the start of its side's turn: %s" % [entry.aura_radius, entry.aura.description])
	if not entry.weapons.is_empty():
		lines.append("Weapons: %s. Armour: %s." % [", ".join(entry.weapons), ", ".join(entry.armour) if not entry.armour.is_empty() else "none"])
	for learned in entry.learnset:
		var skill: Defs.ActionDef = learned["skill"]
		lines.append("Level %d: %s (%d SP)" % [learned["level"], skill.name, skill.cost])
	if not entry.promotions.is_empty():
		var names := entry.promotions.map(func(option: Variant) -> String: return option.name)
		lines.append("Advances to %s at level %d" % [" or ".join(PackedStringArray(names)), Character.PROMOTION_LEVEL])
	return lines


## A codex page for a condition.
static func status_sheet(entry: Defs.StatusDef) -> Array[String]:
	var lines: Array[String] = [entry.description]
	lines.append("%s, lasts %d turn(s), shown as %s" % ["An ailment" if entry.harmful else "A blessing", entry.duration, entry.badge])
	if not entry.modifiers.is_empty():
		lines.append(modifiers(entry.modifiers))
	if entry.hp_per_turn < 0:
		lines.append("%d damage at the start of each of the bearer's turns" % -entry.hp_per_turn)
	elif entry.hp_per_turn > 0:
		lines.append("Restores %d HP at the start of each of the bearer's turns" % entry.hp_per_turn)
	if entry.blocks.has("act"):
		lines.append("The bearer cannot act")
	else:
		for blocked in entry.blocks:
			lines.append("The bearer cannot %s" % {"move": "move", "skill": "use skills"}[blocked])
	return lines


## A codex page for ground: what it costs each way of moving, and what it does.
static func terrain_sheet(entry: Defs.TerrainDef, terrain: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var costs: Array[String] = []
	for move_type in Defs.MOVE_TYPES:
		var cost := entry.cost_for(move_type)
		costs.append("%s %s" % [move_type, str(cost) if cost > 0 else "closed"])
	lines.append("Movement: " + ", ".join(costs) + ", flying 1")
	if entry.defense != 0:
		lines.append("Cover: %+d defense" % entry.defense)
	if entry.height > 0:
		lines.append("High ground: striking down from it hits harder")
	if entry.heal > 0:
		lines.append("Restores %d HP to a unit that starts its turn here" % entry.heal)
	if entry.flammable:
		lines.append("Burns, and leaves %s" % _terrain_name(entry.burns_into, terrain))
	if entry.durability > 0:
		lines.append("Breaks after %d damage into %s" % [entry.durability, _terrain_name(entry.breaks_into, terrain)])
	return lines


static func _terrain_name(symbol: String, terrain: Dictionary) -> String:
	return terrain[symbol].name.to_lower() if terrain.has(symbol) else symbol


## A codex page for a mission: its briefing, goal, foes, sky and reward.
static func mission_sheet(mission: MissionDef) -> Array[String]:
	var lines: Array[String] = [mission.briefing, "Objective: " + mission.objective.describe()]
	lines.append("Enemies: " + enemy_roster(mission))
	if not mission.waves.is_empty():
		lines.append("Reinforcements arrive during the battle.")
	if mission.weather != null:
		lines.append(weather(mission.weather))
	if mission.commander != null:
		lines.append(commander(mission.commander))
	var map := "%d by %d" % [mission.rows[0].length(), mission.rows.size()]
	lines.append("The field is %s, with room for %d heroes." % [map, mission.deployment.size()])
	if mission.reward_gold > 0:
		lines.append("Reward: %d gold" % mission.reward_gold)
	return lines


## How each kind of foe goes about the battle.
const BEHAVIOR_NAMES := {
	"aggressive": "hunts the company", "guard": "waits until approached", "hold": "never leaves its post",
}


## A line on a foe for the list of foes in sight: who it is, its health and
## conditions, how it behaves and how many heroes it could strike next turn.
static func foe(unit: Unit, in_reach: int) -> String:
	var parts: Array[String] = ["%d/%d HP" % [unit.hp, unit.max_hp]]
	for condition in unit.conditions:
		parts.append(condition.status.name.to_lower())
	var manner: String = BEHAVIOR_NAMES.get(unit.behavior, unit.behavior)
	if unit.behavior == "guard" and unit.alerted:
		manner = "roused"
	parts.append(manner)
	if unit.is_leader:
		parts.append("the leader")
	parts.append("can reach %d hero%s" % [in_reach, "" if in_reach == 1 else "es"])
	return "%s: %s" % [character_title(unit.character), ", ".join(parts)]
