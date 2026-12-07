extends "res://scripts/ui/screen.gd"
## What came of a mission.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const Describe := preload("res://scripts/ui/describe.gd")
const Rehearsal := preload("res://scripts/campaign/rehearsal.gd")
const FlowChart := preload("res://scripts/ui/flow_chart.gd")
const Medals := preload("res://scripts/campaign/medals.gd")
const Records := preload("res://scripts/skirmish/records.gd")
const Unit := preload("res://scripts/unit.gd")

const REPORT_COLUMNS := ["", "Damage", "Taken", "Healing", "Kills", "Falls"]

var report: Campaign.Report


func _init(game_session: Session, mission_report: Campaign.Report) -> void:
	super(game_session)
	report = mission_report


func _ready() -> void:
	var content := UiKit.page(self)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	var summary := UiKit.column(10)
	var frame := UiKit.panel(summary, 620)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(frame)
	var actions := UiKit.row()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	if report.skirmish:
		_describe_skirmish(summary, actions)
	elif report.victory:
		_describe_victory(summary)
		actions.add_child(UiKit.button("Continue", go.bind("campaign")))
	else:
		UiKit.add_all(summary, [
			UiKit.label("Defeat", UiKit.BAD, UiKit.TITLE_SIZE),
			UiKit.paragraph(
				"The company withdraws to fight another day. Nothing from this battle is kept"
				+ (" but its losses." if not report.fallen.is_empty() else ".")
			),
		])
		UiKit.add_all(actions, [
			UiKit.button("Try again", func() -> void: go("battle", session.campaign.create_battle())),
			UiKit.button("Back to camp", go.bind("campaign")),
		])
	for hero_name in report.fallen:
		summary.add_child(UiKit.paragraph("%s has fallen and will not return." % hero_name, UiKit.BAD))
	if session.campaign != null and session.campaign.is_lost():
		summary.add_child(UiKit.paragraph("The company is no more. The campaign is over.", UiKit.BAD))
		UiKit.clear(actions)
		actions.add_child(UiKit.button("Main menu", func() -> void:
			session.campaign = null
			go("title")
		))
	if report.medal != Medals.NONE:
		var better := ", better than before" if report.better_medal else ""
		summary.add_child(UiKit.paragraph(report.medal_note + better, UiKit.ACCENT))
	for earned: Variant in report.achievements:
		summary.add_child(UiKit.paragraph("Achievement: %s - %s" % [earned.name, earned.description], UiKit.ACCENT))
	if report.record != null:
		_describe_battle(summary)
		if report.record.start != null:
			actions.add_child(UiKit.button("Watch replay", go.bind("replay", report)))
	content.add_child(actions)


func _describe_victory(summary: VBoxContainer) -> void:
	var title := "Victory!"
	if not report.skirmish and session.campaign.is_complete():
		var ending := session.campaign.ending()
		title = "Campaign won: %s" % ending.name if ending != null else "Campaign won!"
	summary.add_child(UiKit.label(title, UiKit.ACCENT, UiKit.TITLE_SIZE))
	summary.add_child(UiKit.paragraph("%d gold earned" % report.gold, UiKit.GOOD))
	if not report.items.is_empty():
		summary.add_child(UiKit.paragraph("Found: " + Describe.stock(report.items), UiKit.GOOD))
	_describe_spoils(summary)
	for recruit in report.recruits:
		summary.add_child(UiKit.paragraph(Describe.character_title(recruit) + " joins the company."))
	for advance in report.advances:
		var text := "%s rose from level %d to %d" % [advance.name, advance.from_level, advance.to_level]
		if not advance.learned.is_empty():
			var names := advance.learned.map(func(skill: Variant) -> String: return skill.name)
			text += " and learned " + ", ".join(PackedStringArray(names))
		summary.add_child(UiKit.paragraph(text + "."))
	for hero_name: String in report.talent_points:
		var points: int = report.talent_points[hero_name]
		summary.add_child(UiKit.paragraph("%s earns %d talent %s." % [hero_name, points, "point" if points == 1 else "points"], UiKit.GOOD))
	_describe_growth(summary)



func _describe_spoils(summary: VBoxContainer) -> void:
	if not report.materials.is_empty():
		summary.add_child(UiKit.paragraph("Spoils for the forge: " + Describe.stock(report.materials), UiKit.GOOD))

## Bonds that deepened and heroes who can now be promoted.
func _describe_growth(summary: VBoxContainer) -> void:
	var bonds: Variant = session.campaign.bonds if not report.skirmish else session.skirmish.company.bonds
	for milestone in report.milestones:
		summary.add_child(UiKit.paragraph(
			"%s and %s reached bond rank %s and have something to say in camp."
			% [milestone.first, milestone.second, bonds.rank_name(milestone.rank)], UiKit.GOOD
		))
	for hero in report.promotable:
		summary.add_child(UiKit.paragraph("%s can be promoted from the company screen." % hero, UiKit.GOOD))


func _describe_skirmish(summary: VBoxContainer, actions: HBoxContainer) -> void:
	var plan: Variant = session.skirmish
	# A mission fought again from the war table, rather than a skirmish.
	var again: bool = plan is Rehearsal
	if report.victory:
		var title := "%s won again!" % plan.mission.name if again else "Skirmish won!"
		summary.add_child(UiKit.label(title, UiKit.ACCENT, UiKit.TITLE_SIZE))
		if report.new_best:
			summary.add_child(UiKit.paragraph("A new best for this skirmish: %s." % Records.describe(
				session.profile.records.record(plan.record_key())
			), UiKit.GOOD))
		if plan.practice:
			summary.add_child(UiKit.paragraph("A practice fight: nothing is kept.", UiKit.MUTED))
		else:
			summary.add_child(UiKit.paragraph("%d gold earned" % report.gold, UiKit.GOOD))
			_describe_spoils(summary)
			for advance in report.advances:
				summary.add_child(UiKit.paragraph(
					"%s rose from level %d to %d." % [advance.name, advance.from_level, advance.to_level]
				))
			_describe_growth(summary)
	else:
		UiKit.add_all(summary, [
			UiKit.label("Defeat", UiKit.BAD, UiKit.TITLE_SIZE),
			UiKit.paragraph("The company falls back. Nothing from this %s is kept." % ("battle" if again else "skirmish")),
		])
	var back := "campaign" if session.campaign != null and not plan.practice else "title"
	UiKit.add_all(actions, [
		UiKit.button("Fight again", func() -> void: go("battle", plan.create_battle())),
		UiKit.button("War table", go.bind("war_table")) if again else UiKit.button("New skirmish", go.bind("skirmish", back)),
		UiKit.button("Back to camp" if back == "campaign" else "Main menu", go.bind(back)),
	])


## The battle report: the most valuable hero and foe, and what each hero did.
func _describe_battle(summary: VBoxContainer) -> void:
	var record := report.record
	var heroes := record.standings(Unit.Team.PLAYER)
	if heroes.is_empty():
		return
	summary.add_child(HSeparator.new())
	summary.add_child(UiKit.label("Battle report", UiKit.ACCENT))
	var flow := record.flow()
	if flow.any(func(entry: Vector2i) -> bool: return entry != Vector2i.ZERO):
		var first: int = record.start.turn if record.start != null else 1
		summary.add_child(FlowChart.new(flow, first, session.settings.team_colors()))
	var best := record.most_valuable(Unit.Team.PLAYER)
	if best != null:
		summary.add_child(UiKit.paragraph("Most valuable: " + Describe.tally(best), UiKit.GOOD))
	var foe := record.most_valuable(Unit.Team.ENEMY)
	if foe != null:
		summary.add_child(UiKit.paragraph("Fiercest foe: " + Describe.tally(foe), UiKit.BAD))
	var table := GridContainer.new()
	table.columns = REPORT_COLUMNS.size()
	table.add_theme_constant_override("h_separation", 18)
	for heading: String in REPORT_COLUMNS:
		table.add_child(UiKit.label(heading, UiKit.MUTED, UiKit.SMALL_SIZE))
	for hero in heroes:
		for value: Variant in [hero.name, hero.damage_dealt, hero.damage_taken, hero.healing, hero.kills, hero.falls]:
			table.add_child(UiKit.label(str(value), UiKit.TEXT, UiKit.SMALL_SIZE))
	summary.add_child(table)
