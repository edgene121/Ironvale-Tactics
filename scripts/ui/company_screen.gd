extends "res://scripts/ui/screen.gd"
## Each hero's stats, skills and equipment.

const Character := preload("res://scripts/character.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Describe := preload("res://scripts/ui/describe.gd")
const TalentDialog := preload("res://scripts/ui/talent_dialog.gd")

const LIST_WIDTH := 230
const SLOT_NAMES := {"weapon": "Weapon", "armor": "Armour", "accessory": "Accessory"}

var selected := 0
var _members: VBoxContainer
var _details: VBoxContainer
var _stores: VBoxContainer


func _ready() -> void:
	var content := UiKit.page(self)
	content.add_child(UiKit.heading("Company and equipment"))
	var columns := UiKit.row(12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_members = UiKit.column()
	_details = UiKit.column()
	_stores = UiKit.column()
	UiKit.add_all(columns, [
		UiKit.panel(_members, LIST_WIDTH),
		UiKit.panel(UiKit.scrolling(_details)),
		UiKit.panel(UiKit.scrolling(_stores)),
	])
	content.add_child(columns)
	var actions := UiKit.row()
	UiKit.add_all(actions, [
		UiKit.button("Best kit", outfit, "The best of the stores for this hero, slot by slot"),
		UiKit.button("Outfit all", outfit_all, "The best of the stores for everyone, in line order"),
		UiKit.button("Back", go.bind("campaign")),
	])
	content.add_child(actions)
	refresh()


func select(index: int) -> void:
	selected = index
	refresh()


func outfit() -> void:
	_report_outfit(session.campaign.outfit(_hero()))


func outfit_all() -> void:
	_report_outfit(session.campaign.outfit_company())


func _report_outfit(changed: int) -> void:
	_changed()
	if changed == 0:
		notify("Best kit", "Nothing in the stores is better than what is worn.")


func equip(item: Defs.ItemDef) -> void:
	if session.campaign.equip(_hero(), item):
		_changed()


func unequip(slot: String) -> void:
	if session.campaign.unequip(_hero(), slot):
		_changed()


func refresh() -> void:
	UiKit.clear(_members)
	var roster := session.campaign.roster
	var fielded := _fielded()
	for i in roster.size():
		if i == fielded:
			_members.add_child(UiKit.label("In reserve", UiKit.MUTED, UiKit.SMALL_SIZE))
		var entry := UiKit.button("%s  (Lv %d)" % [roster[i].name, roster[i].level], select.bind(i))
		entry.disabled = i == selected
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var line := UiKit.row(4)
		line.add_child(entry)
		if i == selected and roster.size() > 1:
			var up := UiKit.button("Up", move.bind(-1), "Earlier in the line: the first heroes take the field")
			up.disabled = i == 0
			var down := UiKit.button("Down", move.bind(1))
			down.disabled = i == roster.size() - 1
			UiKit.add_all(line, [up, down])
		_members.add_child(line)
	_show_details(_hero())
	_show_stores(_hero())
	if _hero().can_promote():
		_show_promotions(_hero())



## Moves the selected hero up or down the line, keeping it selected.
func move(offset: int) -> void:
	if session.campaign.reorder(_hero(), offset):
		selected += offset
		_changed()


## How many heroes at the front of the line the next mission takes.
func _fielded() -> int:
	var mission := session.campaign.current_mission()
	return mission.deployment.size() if mission != null else session.campaign.roster.size()

## Turns the selected hero into `into`, once the player has confirmed.
func promote(into: Defs.ClassDef) -> void:
	var hero := _hero()
	if session.campaign.promote(hero, into):
		_changed()
		notify("Promotion", "%s is now a %s." % [hero.name, into.name])


## The selected hero's talent tree. Learning is saved as it happens.
func open_talents() -> void:
	var dialog := TalentDialog.new(_hero())
	dialog.learned.connect(func() -> void: session.autosave())
	dialog.closed.connect(refresh)
	open(dialog)


func _hero() -> Character:
	return session.campaign.roster[selected]


func _changed() -> void:
	session.autosave()
	refresh()


func _show_details(hero: Character) -> void:
	UiKit.clear(_details)
	UiKit.add_all(_details, [
		UiKit.heading(Describe.character_title(hero)),
		UiKit.paragraph(hero.class_def.description, UiKit.MUTED, UiKit.SMALL_SIZE),
		UiKit.label(Describe.experience(hero)),
	])
	var paths := Describe.promotion_paths(hero)
	if paths != "":
		_details.add_child(UiKit.paragraph(paths, UiKit.GOOD if hero.can_promote() else UiKit.MUTED, UiKit.SMALL_SIZE))
	if hero.talent_tree() != null:
		var spare := " (%d to spend)" % hero.talent_points if hero.talent_points > 0 else ""
		_details.add_child(UiKit.button("Talents" + spare, open_talents))
	var stats := GridContainer.new()
	stats.columns = 4
	stats.add_theme_constant_override("h_separation", 20)
	for stat in Defs.STATS:
		stats.add_child(UiKit.label(Describe.STAT_NAMES[stat], UiKit.MUTED))
		stats.add_child(UiKit.label(str(hero.stat(stat))))
	_details.add_child(stats)

	_details.add_child(UiKit.label("Equipped", UiKit.ACCENT))
	for slot in Defs.EQUIPMENT_SLOTS:
		var worn: Defs.ItemDef = hero.equipment.get(slot)
		var line := UiKit.row()
		var text := "%s: %s" % [SLOT_NAMES[slot], worn.name if worn else "nothing"]
		var name_label := UiKit.paragraph(text)
		if worn:
			name_label.tooltip_text = Describe.item(worn)
			name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		line.add_child(name_label)
		if worn and slot != "weapon":
			line.add_child(UiKit.button("Remove", unequip.bind(slot)))
		_details.add_child(line)

	_details.add_child(UiKit.label("Skills", UiKit.ACCENT))
	for entry in hero.class_def.full_learnset():
		var skill: Defs.ActionDef = entry["skill"]
		var known: bool = entry["level"] <= hero.level
		var when := "" if known else "  (level %d)" % entry["level"]
		var cost := "%d SP" % skill.cost
		_details.add_child(UiKit.paragraph(
			"%s, %s%s - %s" % [skill.name, cost, when, skill.description],
			UiKit.TEXT if known else UiKit.MUTED, UiKit.SMALL_SIZE
		))
	for talent in hero.learned_talents():
		if talent.skill != null:
			_details.add_child(UiKit.paragraph(
				"%s, %d SP (talent) - %s" % [talent.skill.name, talent.skill.cost, talent.skill.description],
				UiKit.TEXT, UiKit.SMALL_SIZE
			))
	_show_bonds(hero)


func _show_stores(hero: Character) -> void:
	UiKit.clear(_stores)
	_stores.add_child(UiKit.label("Stores that %s can wear" % hero.name, UiKit.ACCENT))
	var usable := session.campaign.inventory.items().filter(
		func(item: Defs.ItemDef) -> bool: return hero.class_def.can_equip(item)
	)
	if usable.is_empty():
		_stores.add_child(UiKit.paragraph("Nothing suitable. Visit the armoury.", UiKit.MUTED))
	for item: Defs.ItemDef in usable:
		var line := UiKit.row()
		var text := UiKit.column(2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.add_all(text, [
			UiKit.paragraph("%s x%d" % [item.name, session.campaign.inventory.count(item)]),
			UiKit.paragraph(Describe.item(item), UiKit.MUTED, UiKit.SMALL_SIZE),
			UiKit.paragraph("Change: " + Describe.equip_difference(hero, item), UiKit.GOOD, UiKit.SMALL_SIZE),
		])
		UiKit.add_all(line, [text, UiKit.button("Equip", equip.bind(item))])
		_stores.add_child(line)


## The two paths open to a hero who has reached the promotion level. They are
## shown in place of the stores, which can wait.
func _show_promotions(hero: Character) -> void:
	UiKit.clear(_stores)
	_stores.add_child(UiKit.label("%s may be promoted" % hero.name, UiKit.GOOD))
	_stores.add_child(UiKit.paragraph(
		"The choice is final. Stats and skills learned so far are kept.", UiKit.MUTED, UiKit.SMALL_SIZE
	))
	for option in hero.class_def.promotions:
		var choose := func() -> void:
			confirm(
				"Promotion", "Make %s a %s? This cannot be undone." % [hero.name, option.name],
				"Promote", promote.bind(option)
			)
		var lines := Describe.promotion(hero, option)
		var text := UiKit.column(2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_child(UiKit.label(option.name, UiKit.ACCENT))
		for line in lines:
			text.add_child(UiKit.paragraph(line, UiKit.TEXT, UiKit.SMALL_SIZE))
		var entry := UiKit.row()
		UiKit.add_all(entry, [text, UiKit.button("Become " + option.name, choose)])
		_stores.add_child(entry)


func _show_bonds(hero: Character) -> void:
	var bonds := session.campaign.bonds
	var lines: Array[String] = []
	for pair in bonds.pairs():
		if pair.has(hero.name):
			var rank := bonds.rank(pair.first, pair.second)
			lines.append("%s: rank %s (%d points)" % [pair.partner_of(hero.name), bonds.rank_name(rank), pair.points])
	if not lines.is_empty():
		_details.add_child(UiKit.label("Bonds", UiKit.ACCENT))
		for line in lines:
			_details.add_child(UiKit.paragraph(line, UiKit.TEXT, UiKit.SMALL_SIZE))
