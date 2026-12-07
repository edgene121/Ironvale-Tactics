extends "res://scripts/ui/screen.gd"
## Between battles: the road ahead, the next briefing and the company.

const BondsDialog := preload("res://scripts/ui/bonds_dialog.gd")
const ConversationView := preload("res://scripts/ui/conversation_view.gd")
const Describe := preload("res://scripts/ui/describe.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")

const SIDE_WIDTH := 300


func _ready() -> void:
	var campaign := session.campaign
	var content := UiKit.page(self)
	var header := UiKit.row(24)
	UiKit.add_all(header, [
		UiKit.heading("The campaign"), UiKit.label("Gold %d" % campaign.gold, UiKit.ACCENT),
		UiKit.label(campaign.mode.name if campaign.mode != null else "", UiKit.MUTED),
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
	begin.disabled = campaign.current_mission() == null
	UiKit.add_all(actions, [
		begin,
		UiKit.button("Company and equipment", go.bind("company")),
		UiKit.button("Armoury", go.bind("shop")),
		UiKit.button("Base camp", go.bind("camp")),
		_bonds_button(),
		_talk_button(),
		UiKit.button("Skirmish", go.bind("skirmish", "campaign")),
		_war_table_button(),
		UiKit.button("Hall of heroes", go.bind("hall", "campaign")),
		UiKit.button("Codex", go.bind("codex", "campaign")),
		UiKit.button("Settings", go.bind("settings", "campaign")),
		_by_hand(UiKit.button("Save game", open_save_dialog)),
		_by_hand(UiKit.button("Load game", open_load_dialog)),
		UiKit.button("Main menu", go.bind("title")),
	])
	content.add_child(actions)



## Disabled in an ironman campaign, where only the autosave counts.
func _by_hand(button: Button) -> Button:
	button.disabled = not session.allows_manual_saves()
	if button.disabled:
		button.tooltip_text = "Ironman: the autosave is the only save"
	return button

## The route, act by act. A choice already made shows the mission taken; one
## still to come shows its options.
func _road() -> Control:
	var campaign := session.campaign
	var route := session.data.route
	var list := UiKit.column()
	list.add_child(UiKit.label("Missions", UiKit.ACCENT))
	for i in route.steps.size():
		for act in route.acts:
			if act.start == i:
				list.add_child(UiKit.label(act.name, UiKit.ACCENT, UiKit.SMALL_SIZE))
		var step := route.steps[i]
		var names := step.options.map(func(mission: MissionDef) -> String: return mission.name)
		var title := " or ".join(PackedStringArray(names))
		if step.branch:
			title += " (the road so far decides)"
		if i < campaign.taken.size():
			title = step.option(campaign.taken[i]).name
		elif i == campaign.progress and campaign.current_mission() != null:
			title = campaign.current_mission().name
		var done := i < campaign.progress
		var next := i == campaign.progress
		var mark := "won" if done else ("next" if next else "ahead")
		var color := UiKit.GOOD if done else (UiKit.TEXT if next else UiKit.MUTED)
		list.add_child(UiKit.paragraph("%d. %s (%s)" % [i + 1, title, mark], color))
	return list


func _briefing() -> Control:
	var page := UiKit.column(12)
	var campaign := session.campaign
	var act := campaign.current_act()
	if act != null and act.start == campaign.progress and act.intro != "" and not campaign.is_complete():
		UiKit.add_all(page, [UiKit.heading(act.name), UiKit.paragraph(act.intro, UiKit.MUTED)])
	if campaign.is_complete():
		_show_ending(page)
	elif campaign.needs_choice():
		_show_choice(page)
	else:
		_show_mission(page, campaign.current_mission())
		_show_closed_roads(page)
	return page


## Roads of the current choice that the company cannot take, and why.
func _show_closed_roads(page: VBoxContainer) -> void:
	var campaign := session.campaign
	var step := campaign.current_step()
	if step == null or not step.is_choice() or campaign.taken.size() > campaign.progress:
		return
	var open := step.open_options(campaign)
	for mission in step.options:
		if not open.has(mission):
			var needs := step.condition_of(mission.id).describe(campaign.bonds.rank_name)
			page.add_child(UiKit.paragraph("%s is closed to the company. Needs: %s" % [mission.name, needs], UiKit.MUTED))


## The ending reached, and what became of each hero.
func _show_ending(page: VBoxContainer) -> void:
	var campaign := session.campaign
	var ending := campaign.ending()
	if ending == null:
		UiKit.add_all(page, [
			UiKit.heading("Ironvale is safe"),
			UiKit.paragraph("Every road is open and every foe is beaten. The campaign is complete."),
		])
		return
	UiKit.add_all(page, [UiKit.heading(ending.name), UiKit.paragraph(ending.text)])
	page.add_child(UiKit.label("The company", UiKit.ACCENT))
	for line in Describe.epilogue(campaign):
		page.add_child(UiKit.paragraph(line, UiKit.MUTED))


## Open roads can be taken; closed ones say what would have opened them.
func _show_choice(page: VBoxContainer) -> void:
	var campaign := session.campaign
	var step := campaign.current_step()
	page.add_child(UiKit.heading("A choice"))
	page.add_child(UiKit.paragraph(step.prompt))
	var open := campaign.choices()
	for mission in step.options:
		var option := UiKit.column(4)
		_show_mission(option, mission)
		if open.has(mission):
			option.add_child(UiKit.button("Take this road", choose.bind(mission.id)))
		else:
			var needs := step.condition_of(mission.id).describe(campaign.bonds.rank_name)
			option.add_child(UiKit.paragraph("Closed to the company. Needs: " + needs, UiKit.BAD))
		page.add_child(UiKit.panel(option))


## Settles a choice of missions. It cannot be taken back, so it is saved at once.
func choose(mission_id: String) -> void:
	if session.campaign.choose(mission_id):
		session.autosave()
		go("campaign")


func _show_mission(page: VBoxContainer, mission: MissionDef) -> void:
	UiKit.add_all(page, [
		UiKit.heading(mission.name),
		UiKit.paragraph(mission.briefing),
		UiKit.paragraph("Objective: " + mission.objective.describe(), UiKit.ACCENT),
		UiKit.paragraph("Enemies sighted: " + Describe.enemy_roster(mission, session.campaign.flags())),
	])
	if mission.weather != null:
		page.add_child(UiKit.paragraph(Describe.weather(mission.weather)))
	if mission.commander != null:
		page.add_child(UiKit.paragraph(Describe.commander(mission.commander)))
	if not mission.waves.is_empty():
		page.add_child(UiKit.paragraph("Scouts warn that more are on the way.", UiKit.BAD))
	var reward := "Reward: %d gold" % mission.reward_gold
	if not mission.reward_items.is_empty():
		reward += ", " + Describe.stock(mission.reward_items)
	for recruit in mission.recruits:
		reward += ", %s joins" % recruit.name
	page.add_child(UiKit.paragraph(reward, UiKit.GOOD))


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


## Missions already won can be fought again from the war table.
func _war_table_button() -> Button:
	var result := UiKit.button("War table", go.bind("war_table"), "Fight a won mission again")
	result.disabled = session.campaign.progress == 0
	return result


## Opens the first interlude waiting to be heard.
func _talk_button() -> Button:
	var waiting := session.campaign.interludes_due().size()
	var result := UiKit.button("Camp talk (%d)" % waiting if waiting > 0 else "Camp talk", open_interlude)
	result.disabled = waiting == 0
	return result


## Sits the company down for the next interlude. Its choices are saved once
## it is over.
func open_interlude() -> void:
	var due := session.campaign.interludes_due()
	if due.is_empty():
		return
	var dialog := Modal.new("Camp talk")
	var view := ConversationView.new(due[0], session.data.dialogue.portraits)
	view.finished.connect(func(hearing: ConversationView.Talk) -> void:
		session.campaign.finish_talk(hearing)
		session.autosave()
		go("campaign")
	)
	dialog.body.add_child(view)
	dialog.add_button("Later", dialog.close)
	open(dialog)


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
