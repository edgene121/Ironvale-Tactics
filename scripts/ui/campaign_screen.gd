extends "res://scripts/ui/screen.gd"
## Between battles: the road ahead, the next briefing and the company.

const BondsDialog := preload("res://scripts/ui/bonds_dialog.gd")
const Describe := preload("res://scripts/ui/describe.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")

const SIDE_WIDTH := 300


func _ready() -> void:
	var campaign := session.campaign
	var content := UiKit.page(self)
	var header := UiKit.row(24)
	UiKit.add_all(header, [
		UiKit.heading("The campaign"), UiKit.label("Gold %d" % campaign.gold, UiKit.ACCENT),
	])
	content.add_child(header)

	var columns := UiKit.row(12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UiKit.add_all(columns, [
		UiKit.panel(_road(), SIDE_WIDTH),
		UiKit.panel(UiKit.scrolling(_briefing())),
		UiKit.panel(UiKit.scrolling(_company()), SIDE_WIDTH),
	])
	content.add_child(columns)

	var actions := UiKit.row()
	var begin := UiKit.button("Begin mission", func() -> void: go("battle", campaign.create_battle()))
	begin.disabled = campaign.is_complete()
	UiKit.add_all(actions, [
		begin,
		UiKit.button("Company and equipment", go.bind("company")),
		UiKit.button("Armoury", go.bind("shop")),
		_bonds_button(),
		UiKit.button("Skirmish", go.bind("skirmish", "campaign")),
		UiKit.button("Save game", open_save_dialog),
		UiKit.button("Load game", open_load_dialog),
		UiKit.button("Main menu", go.bind("title")),
	])
	content.add_child(actions)


func _road() -> Control:
	var list := UiKit.column()
	list.add_child(UiKit.label("Missions", UiKit.ACCENT))
	for i in session.data.mission_order.size():
		var mission: MissionDef = session.data.missions[session.data.mission_order[i]]
		var done := i < session.campaign.progress
		var next := i == session.campaign.progress
		var mark := "won" if done else ("next" if next else "ahead")
		var color := UiKit.GOOD if done else (UiKit.TEXT if next else UiKit.MUTED)
		list.add_child(UiKit.paragraph("%d. %s (%s)" % [i + 1, mission.name, mark], color))
	return list


func _briefing() -> Control:
	var page := UiKit.column(12)
	var mission := session.campaign.current_mission()
	if mission == null:
		UiKit.add_all(page, [
			UiKit.heading("Ironvale is yours again"),
			UiKit.paragraph("Gorrak has fallen and the road is open. The campaign is complete."),
		])
		return page
	UiKit.add_all(page, [
		UiKit.heading(mission.name),
		UiKit.paragraph(mission.briefing),
		UiKit.paragraph("Objective: " + mission.objective.describe(), UiKit.ACCENT),
		UiKit.paragraph("Enemies sighted: " + Describe.enemy_roster(mission)),
	])
	if not mission.waves.is_empty():
		page.add_child(UiKit.paragraph("Scouts warn that more are on the way.", UiKit.BAD))
	var reward := "Reward: %d gold" % mission.reward_gold
	if not mission.reward_items.is_empty():
		reward += ", " + Describe.stock(mission.reward_items)
	page.add_child(UiKit.paragraph(reward, UiKit.GOOD))
	return page


func _company() -> Control:
	var list := UiKit.column()
	list.add_child(UiKit.label("Company", UiKit.ACCENT))
	for member in session.campaign.roster:
		list.add_child(UiKit.paragraph(Describe.character_title(member)))
		if member.can_promote():
			list.add_child(UiKit.paragraph("Ready for promotion", UiKit.GOOD, UiKit.SMALL_SIZE))
		list.add_child(UiKit.paragraph(
			"HP %d  SP %d  %s" % [member.stat("hp"), member.stat("sp"), member.weapon().name],
			UiKit.MUTED, UiKit.SMALL_SIZE
		))
	return list


func _bonds_button() -> Button:
	var waiting := session.campaign.bonds.pending(_names()).size()
	var text := "Bonds (%d new)" % waiting if waiting > 0 else "Bonds"
	var result := UiKit.button(text, open_bonds)
	result.disabled = session.campaign.bonds.rules == null
	return result


func open_bonds() -> void:
	var dialog := BondsDialog.new(session.campaign)
	dialog.heard.connect(func() -> void: session.autosave())
	# The button counts unheard talks, so the screen is rebuilt on the way out.
	dialog.closed.connect(go.bind("campaign"))
	open(dialog)


func _names() -> Array[String]:
	var names: Array[String] = []
	for member in session.campaign.roster:
		names.append(member.name)
	return names
