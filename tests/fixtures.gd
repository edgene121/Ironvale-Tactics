extends RefCounted
## Small, fixed definitions so that rule tests do not depend on game balance.

const Battle := preload("res://scripts/battle.gd")
const Character := preload("res://scripts/character.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Unit := preload("res://scripts/unit.gd")


static func tables() -> Dictionary:
	return {
		"terrain": {
			".": {"name": "Plain", "color": "000000", "cost": {"foot": 1, "beast": 1}},
			"f": {"name": "Forest", "color": "000000", "cost": {"foot": 2, "beast": 1}, "defense": 2},
			"#": {"name": "Wall", "color": "000000"},
		},
		"statuses": {
			"poison": status({"duration": 2, "harmful": true, "hp_per_turn": -3}),
			"regen": status({"duration": 2, "hp_per_turn": 2}),
			"guard": status({"duration": 1, "modifiers": {"defense": 3}}),
			"stun": status({"duration": 1, "harmful": true, "blocks": ["act"]}),
			"root": status({"duration": 1, "harmful": true, "blocks": ["move"]}),
			"silence": status({"duration": 1, "harmful": true, "blocks": ["skill"]}),
			"slow": status({"duration": 2, "harmful": true, "modifiers": {"movement": -2}}),
		},
		"skills": {
			"strike": skill("enemy", "weapon", [damage(150)]),
			"venom": skill("enemy", "weapon", [damage(50), inflict("poison")]),
			"daze": skill("enemy", "weapon", [inflict("stun")]),
			"brace": {"name": "Brace", "target": "self", "effects": [inflict("guard")]},
			"purge": skill("ally", [0, 2], [{"type": "cleanse"}]),
			"bolt": skill("enemy", [1, 3], [damage(100, "magical")], {"cost": 3}),
			"execute": skill("enemy", "weapon", [damage(100, "physical", {"wounded_power": 200})]),
			"shove": skill("enemy", [1, 1], [damage(50), {"type": "push", "distance": 2}]),
			"blast": skill("cell", [1, 4], [damage(100)], {"radius": 1}),
			"storm": skill("cell", [1, 4], [damage(100)], {"radius": 1, "affects": "all"}),
			"mend": skill("ally", [0, 2], [{"type": "heal", "power": 100, "bonus": 1}]),
			"spin": {"name": "Spin", "target": "self", "radius": 1, "affects": "enemies", "effects": [damage(100)]},
		},
		"items": {
			"blade": weapon([1, 1]),
			"bow": weapon([2, 3]),
		},
		"classes": {
			"fighter": unit_class({"skills": {"strike": 1, "execute": 1, "shove": 1, "spin": 1, "blast": 3, "venom": 1, "daze": 1, "brace": 1}}),
			"shooter": unit_class({"skills": {"storm": 1}}, "bow"),
			"caster": unit_class({"skills": {"bolt": 1, "mend": 1, "purge": 1}}),
			"hound": unit_class({"move_type": "beast"}),
		},
	}


## A physical weapon without any stat bonus, so class stats are the whole story.
static func weapon(reach: Array, extra := {}) -> Dictionary:
	var entry := {
		"name": "Test", "description": "", "slot": "weapon", "type": "any",
		"range": reach, "school": "physical",
	}
	entry.merge(extra, true)
	return entry


## A class table entry: hp 10, attack 6, defense 2, movement 3 unless overridden.
static func unit_class(overrides: Dictionary, held := "blade") -> Dictionary:
	var entry := {
		"name": "Test", "glyph": "T", "description": "",
		"weapons": ["any"], "equipment": {"weapon": held},
		"base": {"hp": 10, "sp": 10, "attack": 6, "magic": 5, "defense": 2, "resistance": 1, "movement": 3},
	}
	entry.merge(overrides, true)
	return entry


static func skill(target: String, reach: Variant, effects: Array, extra := {}) -> Dictionary:
	var entry := {"name": "Test", "target": target, "range": reach, "effects": effects}
	entry.merge(extra, true)
	return entry


static func damage(power: int, school := "physical", extra := {}) -> Dictionary:
	var entry := {"type": "damage", "school": school, "power": power}
	entry.merge(extra, true)
	return entry


static func status(overrides: Dictionary) -> Dictionary:
	var entry := {"name": "Test", "badge": "T", "color": "000000", "description": "", "duration": 1, "harmful": false}
	entry.merge(overrides, true)
	return entry


static func inflict(status_id: String) -> Dictionary:
	return {"type": "status", "status": status_id}


static func data(source := tables()) -> GameData:
	var result := GameData.new()
	var loaded := result.load_tables(source)
	assert(loaded, "\n".join(result.errors))
	return result


## `units` holds [class id, team, cell] entries. Units are named after their index.
static func battle(rows: PackedStringArray, units: Array, definitions: GameData = null) -> Battle:
	if definitions == null:
		definitions = data()
	var result := Battle.new(Grid.new(rows, definitions.terrain))
	for entry: Array in units:
		var who := Character.new("Unit %d" % result.units.size(), definitions.classes[entry[0]])
		result.add_unit(Unit.new(who, entry[1], entry[2]))
	return result


## Two fighters, the player's at the origin.
static func duel(rows: PackedStringArray, enemy_cell: Vector2i) -> Battle:
	return battle(rows, [["fighter", Unit.Team.PLAYER, Vector2i.ZERO], ["fighter", Unit.Team.ENEMY, enemy_cell]])
