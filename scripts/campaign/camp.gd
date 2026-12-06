extends RefCounted
## The base camp between missions: the forge turns materials and gold into
## equipment, the training ground buys experience for heroes who fell behind,
## and mercenaries can be hired. Every rule works on a campaign, which holds
## what the camp has to remember, so it is saved along with it.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const CampRules := preload("res://scripts/data/camp_rules.gd")
const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")


## Recipes the smith knows by now, in the order the data lists them.
static func recipes(campaign: Campaign) -> Array[CampRules.Recipe]:
	var result: Array[CampRules.Recipe] = []
	var rules := campaign.data.camp_rules
	if rules == null:
		return result
	for entry in rules.recipes:
		if entry.unlocks_at <= campaign.progress:
			result.append(entry)
	return result


## Why `recipe` cannot be made now, or "" when it can. An upgrade takes the
## item from `wearer` when given, otherwise from the stores.
static func why_not_forge(campaign: Campaign, recipe: CampRules.Recipe, wearer: Character = null) -> String:
	if not recipes(campaign).has(recipe):
		return "The smith does not know how yet"
	if recipe.is_upgrade():
		if wearer != null:
			if wearer.equipment.get(recipe.from.slot) != recipe.from:
				return "%s is not wearing a %s" % [wearer.name, recipe.from.name.to_lower()]
			if not wearer.class_def.can_equip(recipe.result):
				return "%s cannot use a %s" % [wearer.name, recipe.result.name.to_lower()]
		elif campaign.inventory.count(recipe.from) == 0:
			return "No %s in the stores" % recipe.from.name.to_lower()
	if campaign.gold < recipe.gold:
		return "Not enough gold"
	for material: Defs.ItemDef in recipe.materials:
		if campaign.inventory.count(material) < recipe.materials[material]:
			return "Not enough %s" % material.name.to_lower()
	return ""


## Makes `recipe`. The result goes where the reworked item was: on `wearer`, or
## into the stores.
static func forge(campaign: Campaign, recipe: CampRules.Recipe, wearer: Character = null) -> bool:
	if why_not_forge(campaign, recipe, wearer) != "":
		return false
	campaign.gold -= recipe.gold
	for material: Defs.ItemDef in recipe.materials:
		for i in recipe.materials[material]:
			campaign.inventory.remove(material)
	if wearer != null and recipe.is_upgrade():
		wearer.equipment[recipe.from.slot] = recipe.result
		return true
	if recipe.is_upgrade():
		campaign.inventory.remove(recipe.from)
	campaign.inventory.add(recipe.result)
	return true


## Heroes wearing the item `recipe` reworks, who could have it upgraded in place.
static func wearers(campaign: Campaign, recipe: CampRules.Recipe) -> Array[Character]:
	var result: Array[Character] = []
	if not recipe.is_upgrade():
		return result
	for member in campaign.roster:
		if member.equipment.get(recipe.from.slot) == recipe.from:
			result.append(member)
	return result


## The highest level training can bring a hero to.
static func training_cap(campaign: Campaign) -> int:
	var best := 1
	for member in campaign.roster:
		best = maxi(best, member.level)
	return maxi(best - campaign.data.camp_rules.training_gap, 1)


## Why `member` cannot train now, or "" when they can.
static func why_not_train(campaign: Campaign, member: Character) -> String:
	var rules := campaign.data.camp_rules
	if rules == null:
		return "There is no training ground"
	if campaign.trained.has(member.name):
		return "%s has trained since the last mission" % member.name
	if member.level >= training_cap(campaign) or member.level >= Character.MAX_LEVEL:
		return "%s is already as good as training makes anyone" % member.name
	if campaign.gold < rules.training_cost:
		return "Not enough gold"
	return ""


## A session on the training ground: once per hero between missions, and
## never beyond the cap.
static func train(campaign: Campaign, member: Character) -> bool:
	if why_not_train(campaign, member) != "":
		return false
	var rules := campaign.data.camp_rules
	campaign.gold -= rules.training_cost
	campaign.trained.append(member.name)
	var cap := training_cap(campaign)
	member.gain_experience(rules.training_experience)
	if member.level > cap:
		# Training stops at the cap; whatever went past it is not learned.
		member.level = cap
		member.xp = Character.XP_PER_LEVEL - 1
	return true


## Mercenaries in camp now: arrived, not yet hired.
static func offers(campaign: Campaign) -> Array[CampRules.Mercenary]:
	var result: Array[CampRules.Mercenary] = []
	var rules := campaign.data.camp_rules
	if rules == null:
		return result
	for hire in rules.mercenaries:
		if hire.arrives_at <= campaign.progress and not campaign.hired.has(hire.name):
			result.append(hire)
	return result


## The level a mercenary joins at: the company's average, rounded down.
static func hiring_level(campaign: Campaign) -> int:
	var total := 0
	for member in campaign.roster:
		total += member.level
	@warning_ignore("integer_division")
	return clampi(total / maxi(campaign.roster.size(), 1), 1, Character.MAX_LEVEL)


static func why_not_hire(campaign: Campaign, hire: CampRules.Mercenary) -> String:
	if not offers(campaign).has(hire):
		return "%s is not in camp" % hire.name
	if campaign.roster.size() >= campaign.data.camp_rules.roster_limit:
		return "The company is full"
	if campaign.gold < hire.cost:
		return "Not enough gold"
	return ""


## Adds the mercenary to the end of the roster, at the hiring level.
static func hire(campaign: Campaign, hire: CampRules.Mercenary) -> Character:
	if why_not_hire(campaign, hire) != "":
		return null
	campaign.gold -= hire.cost
	campaign.hired.append(hire.name)
	var recruit := Character.new(hire.name, hire.class_def, hiring_level(campaign))
	campaign.roster.append(recruit)
	return recruit
