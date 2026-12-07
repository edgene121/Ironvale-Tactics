extends "res://scripts/ui/screen.gd"
## The base camp: the forge, the training ground and mercenaries for hire.

const Camp := preload("res://scripts/campaign/camp.gd")
const CampRules := preload("res://scripts/data/camp_rules.gd")
const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Describe := preload("res://scripts/ui/describe.gd")

var _gold: Label
var _forge: VBoxContainer
var _training: VBoxContainer
var _hires: VBoxContainer


func _ready() -> void:
	var content := UiKit.page(self)
	var header := UiKit.row(24)
	_gold = UiKit.label("", UiKit.ACCENT)
	UiKit.add_all(header, [UiKit.heading("Base camp"), _gold])
	content.add_child(header)
	var columns := UiKit.row(12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_forge = UiKit.column(10)
	_training = UiKit.column(10)
	_hires = UiKit.column(10)
	UiKit.add_all(columns, [
		UiKit.panel(UiKit.scrolling(_forge)),
		UiKit.panel(UiKit.scrolling(_training)),
		UiKit.panel(UiKit.scrolling(_hires)),
	])
	content.add_child(columns)
	var actions := UiKit.row()
	actions.add_child(UiKit.button("Back", go.bind("campaign")))
	content.add_child(actions)
	refresh()


func forge(recipe: CampRules.Recipe, wearer: Character = null) -> void:
	if Camp.forge(session.campaign, recipe, wearer):
		_changed()
		var whose := "%s's " % wearer.name if wearer != null else ""
		notify("Forge", "The smith hands over %s%s." % [whose, recipe.result.name.to_lower()])


func train(member: Character) -> void:
	var before := member.level
	if not Camp.train(session.campaign, member):
		return
	_changed()
	if member.level > before:
		notify("Training", "%s reaches level %d." % [member.name, member.level])


func hire(offer: CampRules.Mercenary) -> void:
	var recruit := Camp.hire(session.campaign, offer)
	if recruit != null:
		_changed()
		notify("Hired", "%s joins the company at the back of the line." % Describe.character_title(recruit))


func refresh() -> void:
	_gold.text = "Gold %d" % session.campaign.gold
	_show_forge()
	_show_training()
	_show_hires()


func _changed() -> void:
	session.autosave()
	refresh()


func _show_forge() -> void:
	var campaign := session.campaign
	UiKit.clear(_forge)
	_forge.add_child(UiKit.label("Forge", UiKit.ACCENT))
	_forge.add_child(UiKit.paragraph("Materials: " + _materials_held(), UiKit.MUTED, UiKit.SMALL_SIZE))
	for recipe in Camp.recipes(campaign):
		var text := UiKit.column(2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := recipe.result.name
		if recipe.is_upgrade():
			title = "%s from %s" % [recipe.result.name, recipe.from.name]
		UiKit.add_all(text, [
			UiKit.paragraph(title),
			UiKit.paragraph(Describe.recipe_cost(recipe), UiKit.MUTED, UiKit.SMALL_SIZE),
			UiKit.paragraph(Describe.item(recipe.result), UiKit.MUTED, UiKit.SMALL_SIZE),
		])
		var buttons := UiKit.column(4)
		buttons.add_child(_forge_button("Make", recipe, null))
		for wearer in Camp.wearers(campaign, recipe):
			buttons.add_child(_forge_button("%s's" % wearer.name, recipe, wearer))
		var line := UiKit.row()
		UiKit.add_all(line, [text, buttons])
		_forge.add_child(line)


func _forge_button(text: String, recipe: CampRules.Recipe, wearer: Character) -> Button:
	var reason := Camp.why_not_forge(session.campaign, recipe, wearer)
	var button := UiKit.button(text, forge.bind(recipe, wearer), reason)
	button.disabled = reason != ""
	return button


func _materials_held() -> String:
	var held := {}
	for item in session.campaign.inventory.items("material"):
		held[item] = session.campaign.inventory.count(item)
	return Describe.stock(held) if not held.is_empty() else "none yet; fallen foes leave them"


func _show_training() -> void:
	var campaign := session.campaign
	var rules := session.data.camp_rules
	UiKit.clear(_training)
	_training.add_child(UiKit.label("Training ground", UiKit.ACCENT))
	_training.add_child(UiKit.paragraph(
		"%d gold for %d experience, once per hero between missions, up to level %d."
		% [rules.training_cost, rules.training_experience, Camp.training_cap(campaign)],
		UiKit.MUTED, UiKit.SMALL_SIZE
	))
	for member in campaign.roster:
		var reason := Camp.why_not_train(campaign, member)
		var button := UiKit.button("Train", train.bind(member), reason)
		button.disabled = reason != ""
		var text := UiKit.paragraph("%s  (Lv %d, %s)" % [member.name, member.level, Describe.experience(member)])
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var line := UiKit.row()
		UiKit.add_all(line, [text, button])
		_training.add_child(line)
	_show_unlearning()


## Heroes with talents can unlearn them all here and spend the points again.
func _show_unlearning() -> void:
	var campaign := session.campaign
	var rules := session.data.talent_rules
	if rules == null:
		return
	_training.add_child(UiKit.label("Talent master", UiKit.ACCENT))
	_training.add_child(UiKit.paragraph(
		"%d gold to unlearn every talent of a hero and get the points back." % rules.reset_gold,
		UiKit.MUTED, UiKit.SMALL_SIZE
	))
	for member in campaign.roster:
		if member.talent_tree() == null:
			continue
		var reason := ""
		if member.talents.is_empty():
			reason = "No talents learned"
		elif campaign.gold < rules.reset_gold:
			reason = "Not enough gold"
		var button := UiKit.button("Unlearn", unlearn.bind(member), reason)
		button.disabled = reason != ""
		var text := UiKit.paragraph("%s  (%d talents, %d points spent)" % [member.name, member.talents.size(), member.spent_points()])
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var line := UiKit.row()
		UiKit.add_all(line, [text, button])
		_training.add_child(line)


func unlearn(member: Character) -> void:
	var refund := member.spent_points()
	if session.campaign.reset_talents(member):
		_changed()
		notify("Talent master", "%s unlearns everything and gets %d points back." % [member.name, refund])


func _show_hires() -> void:
	var campaign := session.campaign
	UiKit.clear(_hires)
	_hires.add_child(UiKit.label("Mercenaries", UiKit.ACCENT))
	_hires.add_child(UiKit.paragraph(
		"Hired swords join at level %d. The company holds %d of %d."
		% [Camp.hiring_level(campaign), campaign.roster.size(), session.data.camp_rules.roster_limit],
		UiKit.MUTED, UiKit.SMALL_SIZE
	))
	var offers := Camp.offers(campaign)
	if offers.is_empty():
		_hires.add_child(UiKit.paragraph("Nobody is looking for work today.", UiKit.MUTED))
	for offer in offers:
		var text := UiKit.column(2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.add_all(text, [
			UiKit.paragraph("%s, %s" % [offer.name, offer.class_def.name]),
			UiKit.paragraph(offer.class_def.description, UiKit.MUTED, UiKit.SMALL_SIZE),
		])
		var reason := Camp.why_not_hire(campaign, offer)
		var button := UiKit.button("Hire  %d" % offer.cost, hire.bind(offer), reason)
		button.disabled = reason != ""
		var line := UiKit.row()
		UiKit.add_all(line, [text, button])
		_hires.add_child(line)
