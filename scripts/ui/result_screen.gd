extends "res://scripts/ui/screen.gd"
## What came of a mission.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const Describe := preload("res://scripts/ui/describe.gd")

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
	if report.victory:
		_describe_victory(summary)
		actions.add_child(UiKit.button("Continue", go.bind("campaign")))
	else:
		UiKit.add_all(summary, [
			UiKit.label("Defeat", UiKit.BAD, UiKit.TITLE_SIZE),
			UiKit.paragraph("The company withdraws to fight another day. Nothing from this battle is kept."),
		])
		UiKit.add_all(actions, [
			UiKit.button("Try again", func() -> void: go("battle", session.campaign.create_battle())),
			UiKit.button("Back to camp", go.bind("campaign")),
		])
	content.add_child(actions)


func _describe_victory(summary: VBoxContainer) -> void:
	var title := "Campaign won!" if session.campaign.is_complete() else "Victory!"
	summary.add_child(UiKit.label(title, UiKit.ACCENT, UiKit.TITLE_SIZE))
	summary.add_child(UiKit.paragraph("%d gold earned" % report.gold, UiKit.GOOD))
	if not report.items.is_empty():
		summary.add_child(UiKit.paragraph("Found: " + Describe.stock(report.items), UiKit.GOOD))
	for recruit in report.recruits:
		summary.add_child(UiKit.paragraph(Describe.character_title(recruit) + " joins the company."))
	for advance in report.advances:
		var text := "%s rose from level %d to %d" % [advance.name, advance.from_level, advance.to_level]
		if not advance.learned.is_empty():
			var names := advance.learned.map(func(skill: Variant) -> String: return skill.name)
			text += " and learned " + ", ".join(PackedStringArray(names))
		summary.add_child(UiKit.paragraph(text + "."))
