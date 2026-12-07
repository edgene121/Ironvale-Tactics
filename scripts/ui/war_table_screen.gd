extends "res://scripts/ui/screen.gd"
## The war table: every mission the company has won, to be fought again for
## experience, bonds and spoils without moving the campaign on.

const Describe := preload("res://scripts/ui/describe.gd")
const Medals := preload("res://scripts/campaign/medals.gd")
const MissionDef := preload("res://scripts/data/mission_def.gd")
const Rehearsal := preload("res://scripts/campaign/rehearsal.gd")

const LIST_WIDTH := 280

## The mission shown on the right, or null.
var chosen: MissionDef
var _list: VBoxContainer
var _page: VBoxContainer


func _ready() -> void:
	var content := UiKit.page(self)
	content.add_child(UiKit.heading("War table"))
	content.add_child(UiKit.paragraph(
		"Fight a won mission again. The company keeps the experience, bonds and spoils, and what chests hold, "
		+ "but earns no reward and the campaign does not move on. Such battles are not saved.",
		UiKit.MUTED, UiKit.SMALL_SIZE
	))
	var columns := UiKit.row(12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = UiKit.column(6)
	_page = UiKit.column(8)
	UiKit.add_all(columns, [UiKit.panel(UiKit.scrolling(_list), LIST_WIDTH), UiKit.panel(UiKit.scrolling(_page))])
	content.add_child(columns)
	var actions := UiKit.row()
	actions.add_child(UiKit.button("Back", go.bind("campaign")))
	content.add_child(actions)
	var won := Rehearsal.missions_won(session.campaign)
	if not won.is_empty():
		chosen = won[-1]
	refresh()


func show_mission(mission: MissionDef) -> void:
	chosen = mission
	refresh()


func refresh() -> void:
	UiKit.clear(_list)
	var won := Rehearsal.missions_won(session.campaign)
	for mission in won:
		var medal: int = session.campaign.medals.get(mission.id, Medals.NONE)
		var shown := mission.name if medal == Medals.NONE else "%s  (%s)" % [mission.name, Medals.NAMES[medal]]
		var pick := UiKit.button(shown, show_mission.bind(mission))
		pick.disabled = mission == chosen
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list.add_child(pick)
	UiKit.clear(_page)
	if chosen == null:
		_page.add_child(UiKit.paragraph("No mission has been won yet.", UiKit.MUTED))
		return
	_page.add_child(UiKit.heading(chosen.name))
	for line in Describe.mission_sheet(chosen):
		_page.add_child(UiKit.paragraph(line))
	var held: int = session.campaign.medals.get(chosen.id, Medals.NONE)
	_page.add_child(UiKit.paragraph("Medal: %s. Par is %d turns; gold needs a victory within par with nobody fallen." % [
		Medals.NAMES[held] if held != Medals.NONE else "none", chosen.par,
	], UiKit.GOOD))
	_page.add_child(UiKit.paragraph("Enemies now: " + Describe.enemy_roster(chosen, session.campaign.flags()), UiKit.ACCENT))
	_page.add_child(UiKit.button("Fight again", fight))


func fight() -> void:
	if chosen != null:
		go("battle", session.plan_rehearsal(chosen).create_battle())
