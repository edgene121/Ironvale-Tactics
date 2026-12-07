extends RefCounted
## Immutable definitions parsed from the JSON files in res://data.

const Reader := preload("res://scripts/data/data_reader.gd")

const STATS: Array[String] = ["hp", "sp", "attack", "magic", "defense", "resistance", "movement"]
## Ways of moving that terrain sets a cost for.
const MOVE_TYPES: Array[String] = ["foot", "beast", "mounted"]
## Flyers pay one point for any cell and take no cover from the ground.
const FLYING := "flying"
const UNIT_MOVE_TYPES: Array[String] = ["foot", "beast", "mounted", FLYING]
const SCHOOLS: Array[String] = ["physical", "magical"]
const TARGETS: Array[String] = ["enemy", "ally", "self", "cell"]
const AFFECTS: Array[String] = ["enemies", "allies", "all"]
const EFFECTS: Array[String] = [
	"damage", "heal", "restore_sp", "push", "status", "cleanse", "summon", "ignite", "swap",
]
## Decorations the board knows how to draw over a terrain colour.
const PATTERNS: Array[String] = ["", "trees", "mound", "bricks", "waves", "reeds", "cross", "grass", "stakes", "stones", "gate", "planks", "ladder"]
const MODIFIABLE: Array[String] = ["attack", "magic", "defense", "resistance", "movement"]
const BLOCKS: Array[String] = ["move", "skill", "act"]
const SLOTS: Array[String] = ["weapon", "armor", "accessory", "consumable", "material"]
## The slots a character wears something in.
const EQUIPMENT_SLOTS: Array[String] = ["weapon", "armor", "accessory"]


class TerrainDef:
	var symbol: String
	var name: String
	var color: Color
	var pattern: String
	## Movement cost per move type. A move type that is missing cannot enter.
	var costs := {}
	var defense := 0
	## Hit points recovered by a unit that starts its turn here.
	var heal := 0
	## Height above the plain. Striking down from higher ground hits harder.
	var height := 0
	## Ground that catches fire, and what it becomes once burnt out.
	var flammable := false
	var burns_into := ""
	## Damage a structure takes before it breaks, and what it leaves behind.
	## Zero for ground that cannot be broken.
	var durability := 0
	var breaks_into := ""

	func _init(id: String, reader: Reader) -> void:
		symbol = id
		if symbol.length() != 1:
			reader.error("a terrain symbol is a single character")
		name = reader.text("name")
		color = Color.from_string(reader.text("color"), Color.MAGENTA)
		pattern = reader.choice("pattern", PATTERNS, "")
		costs = reader.int_map("cost", MOVE_TYPES, {})
		for move_type: String in costs:
			if costs[move_type] < 1:
				reader.error("movement cost must be at least 1")
		defense = reader.integer("defense", 0)
		heal = reader.integer("heal", 0)
		height = reader.integer("height", 0)
		burns_into = reader.text("burns_into", "")
		flammable = burns_into != ""
		durability = reader.integer("durability", 0)
		breaks_into = reader.text("breaks_into", "")
		if (durability > 0) != (breaks_into != ""):
			reader.error("a structure needs both 'durability' and 'breaks_into'")
		reader.finish()

	## Cost of entering for `move_type`, or 0 when it cannot.
	func cost_for(move_type: String) -> int:
		return 1 if move_type == FLYING else costs.get(move_type, 0)


## Weather over a whole battle.
class WeatherDef:
	var id: String
	var name: String
	var description: String
	## Laid over the map.
	var tint: Color
	## How far a unit sees, in cells. Zero means everything is in view.
	var sight := 0
	## Added to every unit's movement.
	var movement := 0
	## Added to the damage of physical attacks made from beyond arm's reach.
	var ranged_damage := 0
	## Cells a fire spreads each round; zero means nothing catches fire.
	var fire_spread := 1
	## SP regained as a turn begins, or -1 for the usual amount.
	var sp_recovery := -1
	## Damage to a unit that starts its turn on high ground or in the air.
	var lightning := 0

	func _init(weather_id: String, reader: Reader) -> void:
		id = weather_id
		name = reader.text("name")
		description = reader.text("description")
		tint = Color.from_string(reader.text("tint", "00000000"), Color.TRANSPARENT)
		sight = reader.integer("sight", 0)
		movement = reader.integer("movement", 0)
		ranged_damage = reader.integer("ranged_damage", 0)
		fire_spread = reader.integer("fire_spread", 1)
		sp_recovery = reader.integer("sp_recovery", -1)
		lightning = reader.integer("lightning", 0)
		if sp_recovery < -1 or lightning < 0:
			reader.error("'sp_recovery' and 'lightning' cannot be negative")
		if sight < 0 or fire_spread < 0:
			reader.error("'sight' and 'fire_spread' cannot be negative")
		reader.finish()


## How hard a campaign is, chosen when it begins.
class DifficultyDef:
	var id: String
	var name: String
	var description: String
	## Added to the level of every enemy.
	var enemy_level := 0
	## Mission gold and victory experience, in percent.
	var gold := 100
	var experience := 100
	## Heroes who fall are gone for good.
	var permadeath := false
	## Permadeath, and no saving by hand, loading or restarting a battle: the
	## autosave is the only record of the campaign.
	var ironman := false
	## The heroes may see what the enemy would do if the turn ended now.
	var foresight := false

	func _init(difficulty_id: String, reader: Reader) -> void:
		id = difficulty_id
		name = reader.text("name")
		description = reader.text("description")
		enemy_level = reader.integer("enemy_level", 0)
		gold = reader.integer("gold", 100)
		experience = reader.integer("experience", 100)
		permadeath = reader.boolean("permadeath")
		ironman = reader.boolean("ironman")
		foresight = reader.boolean("foresight")
		if gold < 0 or experience < 0:
			reader.error("'gold' and 'experience' cannot be negative")
		if ironman and not permadeath:
			reader.error("ironman includes permadeath")
		reader.finish()


## The temperament of the enemy's commander, which weighs how its units fight.
## Percentages scale the AI's usual weights.
class CommanderDef:
	var id: String
	var name: String
	var description: String
	## Worth of damage dealt, and of felling a foe.
	var damage := 100
	var kills := 100
	## Worth of hurting foes already wounded, on top of the damage.
	var wounded := 0
	## Fear of being hurt where a unit ends its turn, and love of cover.
	var caution := 100
	var cover := 100
	## Units wait until a foe comes within this many cells, or 0 to advance.
	var holds := 0
	## Units below this percentage of health fall back unless they can kill.
	var retreat_below := 0

	func _init(commander_id: String, reader: Reader) -> void:
		id = commander_id
		name = reader.text("name")
		description = reader.text("description")
		damage = reader.integer("damage", 100)
		kills = reader.integer("kills", 100)
		wounded = reader.integer("wounded", 0)
		caution = reader.integer("caution", 100)
		cover = reader.integer("cover", 100)
		holds = reader.integer("holds", 0)
		retreat_below = reader.integer("retreat_below", 0)
		for value in [damage, kills, wounded, caution, cover, holds, retreat_below]:
			if value < 0:
				reader.error("commander weights cannot be negative")
				break
		reader.finish()


## A condition that lasts a number of its bearer's turns.
class StatusDef:
	var id: String
	var name: String
	## Two or three letters shown on the unit.
	var badge: String
	var color: Color
	var description: String
	var duration: int
	var harmful: bool
	var modifiers := {}
	## Applied at the start of each of the bearer's turns; negative values hurt.
	var hp_per_turn := 0
	## Any of "move", "skill" and "act". Blocking "act" blocks the other two.
	var blocks: Array[String] = []

	func _init(status_id: String, reader: Reader) -> void:
		id = status_id
		name = reader.text("name")
		badge = reader.text("badge")
		color = Color.from_string(reader.text("color"), Color.MAGENTA)
		description = reader.text("description")
		duration = reader.integer("duration")
		if duration < 1:
			reader.error("'duration' must be at least 1")
		harmful = reader.boolean("harmful")
		modifiers = reader.int_map("modifiers", MODIFIABLE, {})
		hp_per_turn = reader.integer("hp_per_turn", 0)
		blocks = reader.strings("blocks", [])
		for entry in blocks:
			if not BLOCKS.has(entry):
				reader.error("cannot block '%s'" % entry)
		reader.finish()


## One consequence of an action on each unit it reaches.
class EffectDef:
	var kind: String
	## "physical" damage scales with attack and is reduced by defense and terrain.
	## "magical" damage scales with magic and is reduced by resistance.
	var school := ""
	## Percentage of the actor's scaling stat. Healing always scales with magic.
	var power := 0
	## Replaces `power` against targets below half health, when above zero.
	var wounded_power := 0
	## Flat amount added on top.
	var bonus := 0
	var distance := 0
	var status: StatusDef
	var duration := 0
	## Percentage of the damage dealt that the actor recovers as health.
	var drain := 0
	## The class a "summon" effect calls up, linked once classes are read.
	var summon_id := ""
	var summoned: ClassDef
	## Most summoned units one summoner may have on the field at once.
	var limit := 0
	## Move type -> percentage of the usual power against targets that move that
	## way, as for lances against riders and arrows against flyers.
	var versus := {}

	func _init(reader: Reader, statuses: Dictionary) -> void:
		kind = reader.choice("type", EFFECTS)
		match kind:
			"damage":
				school = reader.choice("school", SCHOOLS)
				power = reader.integer("power", 0)
				wounded_power = reader.integer("wounded_power", 0)
				bonus = reader.integer("bonus", 0)
				drain = reader.integer("drain", 0)
				versus = reader.int_map("versus", UNIT_MOVE_TYPES, {})
				if drain < 0:
					reader.error("'drain' cannot be negative")
			"heal":
				power = reader.integer("power", 0)
				bonus = reader.integer("bonus", 0)
			"restore_sp":
				bonus = reader.integer("bonus")
			"push":
				distance = reader.integer("distance")
			"status":
				var status_id := reader.choice("status", statuses.keys())
				status = statuses.get(status_id)
				duration = reader.integer("duration", status.duration if status else 1)
			"summon":
				summon_id = reader.text("class")
				limit = reader.integer("limit", 2)
				if limit < 1:
					reader.error("'limit' must be at least 1")
		reader.finish()


## Something a unit does with its action: a basic attack, a skill or an item.
class ActionDef:
	var id: String
	## "attack", "skill" or "item". Silence only stops skills.
	var kind := "skill"
	var name: String
	var description: String
	var cost := 0
	var target: String
	## When set, the range is that of the actor's basic attack.
	var uses_weapon_range := false
	var min_range := 0
	var max_range := 0
	## Manhattan radius of the area around the chosen cell.
	var radius := 0
	var affects: String
	var effects: Array[EffectDef] = []

	func _init(action_id: String, reader: Reader, statuses: Dictionary, default_name: Variant = null) -> void:
		id = action_id
		name = reader.text("name", default_name)
		description = reader.text("description", "")
		cost = reader.integer("cost", 0)
		target = reader.choice("target", TARGETS)
		if target != "self":
			_read_range(reader)
		radius = reader.integer("radius", 0)
		var natural := {"ally": "allies", "self": "allies"}
		affects = reader.choice("affects", AFFECTS, natural.get(target, "enemies"))
		for entry: Reader in reader.children("effects"):
			effects.append(EffectDef.new(entry, statuses))
		if effects.is_empty():
			reader.error("an action needs at least one effect")
		var moves_target := func(effect: EffectDef) -> bool: return effect.kind == "push" or effect.kind == "swap"
		if (radius > 0 or target == "cell" or target == "self") and effects.any(moves_target):
			reader.error("only actions aimed at one unit can push or swap")
		if summon_effect() != null and (effects.size() > 1 or target != "cell" or radius > 0):
			reader.error("a summoning targets one cell and does nothing else")
		reader.finish()

	## The "summon" effect of a summoning, or null.
	func summon_effect() -> EffectDef:
		for effect in effects:
			if effect.kind == "summon":
				return effect
		return null

	func _read_range(reader: Reader) -> void:
		if reader.has("range") and reader.is_text("range"):
			uses_weapon_range = reader.choice("range", ["weapon"]) == "weapon"
			return
		var reach := reader.cell("range")
		min_range = reach.x
		max_range = reach.y
		if min_range < 0 or max_range < min_range:
			reader.error("'range' must be \"weapon\" or [min, max] with 0 <= min <= max")


## Something that can be carried: worn as equipment, or used up in battle.
class ItemDef:
	var id: String
	var name: String
	var description: String
	var slot: String
	## Weapon or armour family, which classes are trained in.
	var type := ""
	## Shop price. Items without one are neither sold nor bought.
	var price := 0
	var modifiers := {}
	## The basic attack made with this weapon.
	var attack: ActionDef
	## What using this consumable does.
	var use: ActionDef

	func _init(item_id: String, reader: Reader, statuses: Dictionary) -> void:
		id = item_id
		name = reader.text("name")
		description = reader.text("description")
		slot = reader.choice("slot", SLOTS)
		price = reader.integer("price", 0)
		match slot:
			"weapon":
				type = reader.text("type")
				attack = _read_attack(reader, statuses)
			"armor":
				type = reader.text("type")
			"consumable":
				use = ActionDef.new(id, reader.child("use") as Reader, statuses, name)
				use.kind = "item"
		if slot != "consumable" and slot != "material":
			modifiers = reader.int_map("modifiers", STATS, {})
		reader.finish()

	## A weapon's attack is an ordinary action, so it shares all the rules.
	func _read_attack(reader: Reader, statuses: Dictionary) -> ActionDef:
		var reach := reader.cell("range")
		if reach.x < 1 or reach.y < reach.x:
			reader.error("a weapon's range must be [min, max] with 1 <= min <= max")
		var effects := [{
			"type": "damage", "school": reader.choice("school", SCHOOLS), "power": 100,
			"versus": reader.int_map("versus", UNIT_MOVE_TYPES, {}),
		}]
		var on_hit := reader.choice("on_hit", [""] + statuses.keys(), "")
		if on_hit != "":
			effects.append({"type": "status", "status": on_hit})
		var source := {"name": "Attack", "target": "enemy", "range": [reach.x, reach.y], "effects": effects}
		var unused: Array[String] = []
		var action := ActionDef.new("attack", Reader.new(source, "attack", unused), statuses)
		action.kind = "attack"
		return action


## A horse or other beast a class rides. A unit starts the battle mounted and
## may get down, and back up, at the cost of its action.
class MountDef:
	var name: String
	var move_type: String
	## Stat changes while mounted.
	var modifiers := {}

	func _init(reader: Reader) -> void:
		name = reader.text("name")
		move_type = reader.choice("move_type", UNIT_MOVE_TYPES)
		modifiers = reader.int_map("modifiers", MODIFIABLE, {})
		reader.finish()



class ClassDef:
	var id: String
	var name: String
	var glyph: String
	var description: String
	var move_type: String
	var base := {}
	## Gain per level, in hundredths of a point.
	var growth := {}
	## Skills in the order learned, as {"skill": ActionDef, "level": int}.
	var learnset: Array[Dictionary] = []
	## Weapon and armour families this class can use.
	var weapons: Array[String] = []
	var armour: Array[String] = []
	## Slot -> ItemDef worn unless a character says otherwise. For an advanced
	## class, the kit handed over on promotion.
	var equipment := {}
	## How much opponents want this class gone, in percent.
	var priority := 100
	## How strongly a computer-controlled unit avoids danger, in percent.
	var caution := 50
	## The id of the class this one is promoted from, or "" for a starting class.
	var advances_from := ""
	## Linked once every class is read: the class promoted from.
	var base_class: ClassDef
	## Stats gained at once on promotion.
	var bonus := {}
	## Advanced classes a character of this class may become. Held weakly, as
	## each of them holds this class as its `base_class`; the class table keeps
	## them alive.
	var promotions: Array[ClassDef]:
		get:
			var result: Array[ClassDef] = []
			for link in _promotions:
				var option: ClassDef = link.get_ref()
				if option != null:
					result.append(option)
			return result
	var _promotions: Array[WeakRef] = []
	## The animal a unit of this class rides into battle, or null.
	var mount: MountDef
	## The talent tree of an advanced class (a TalentRules.TalentTree), linked once
	## data/talents.json is read; null otherwise.
	var talents: RefCounted
	## A condition the unit renews on allies within `aura_radius` cells at the
	## start of each of its side's turns, linked once statuses are read.
	var aura_id := ""
	var aura_radius := 0
	var aura: StatusDef

	func _init(class_id: String, reader: Reader, skills: Dictionary, items: Dictionary) -> void:
		id = class_id
		name = reader.text("name")
		glyph = reader.text("glyph")
		description = reader.text("description")
		move_type = reader.choice("move_type", UNIT_MOVE_TYPES, "foot")
		if reader.has("mount"):
			mount = MountDef.new(reader.child("mount") as Reader)
		advances_from = reader.text("advances_from", "")
		if advances_from == "":
			base = reader.int_map("base", STATS)
			for stat: String in STATS:
				if not base.has(stat):
					reader.error("base stats need '%s'" % stat)
		else:
			bonus = reader.int_map("bonus", STATS, {})
		growth = reader.int_map("growth", STATS, {})
		var levels := reader.int_map("skills", skills.keys(), {})
		for skill_id: String in levels:
			learnset.append({"skill": skills[skill_id], "level": levels[skill_id]})
		weapons = reader.strings("weapons")
		armour = reader.strings("armour", [])
		var kit: Variant = {} if advances_from != "" else null
		equipment = read_equipment(reader.child("equipment", kit) as Reader, items)
		if advances_from == "" and not equipment.has("weapon"):
			reader.error("every class needs a weapon")
		priority = reader.integer("priority", 100)
		caution = reader.integer("caution", 50)
		if reader.has("aura"):
			var banner := reader.child("aura") as Reader
			aura_id = banner.text("status")
			aura_radius = banner.integer("radius", 1)
			if aura_radius < 1:
				banner.error("an aura reaches at least 1 cell")
			banner.finish()
		reader.finish()

	func can_equip(item: ItemDef) -> bool:
		match item.slot:
			"weapon":
				return weapons.has(item.type)
			"armor":
				return armour.has(item.type)
		return item.slot == "accessory"

	## Reads {slot: item id}, checking that this class can wear each item.
	func read_equipment(reader: Reader, items: Dictionary) -> Dictionary:
		var result := {}
		for slot in EQUIPMENT_SLOTS:
			if not reader.has(slot):
				continue
			var item: ItemDef = items.get(reader.choice(slot, items.keys()))
			if item == null:
				continue
			if item.slot != slot or not can_equip(item):
				reader.error("a %s cannot use '%s' as %s" % [name, item.id, slot])
			result[slot] = item
		reader.finish()
		return result

	## Records `option` as one of the classes this one is promoted into.
	func add_promotion(option: ClassDef) -> void:
		_promotions.append(weakref(option))

	## How a unit of this class moves when it takes the field.
	func starting_move_type() -> String:
		return mount.move_type if mount != null else move_type

	## The class a character of this class started out as.
	func root() -> ClassDef:
		return base_class if base_class != null else self

	## Skills of the starting class followed by those of this one.
	func full_learnset() -> Array[Dictionary]:
		var result: Array[Dictionary] = []
		if base_class != null:
			result.append_array(base_class.learnset)
		result.append_array(learnset)
		return result

	## What a character created directly in this class wears.
	func starting_kit() -> Dictionary:
		var kit := base_class.equipment.duplicate() if base_class != null else {}
		kit.merge(equipment, true)
		return kit

	## A stat at `level`. An advanced class grows from the level of promotion,
	## on top of everything the starting class gave until then.
	func stat_at(stat: String, level: int, promoted_at := 0) -> int:
		if base_class == null:
			@warning_ignore("integer_division")
			return base.get(stat, 0) + growth.get(stat, 0) * (level - 1) / 100
		var since := clampi(promoted_at, 1, level)
		@warning_ignore("integer_division")
		var gained: int = growth.get(stat, 0) * (level - since) / 100
		return base_class.stat_at(stat, since) + bonus.get(stat, 0) + gained
