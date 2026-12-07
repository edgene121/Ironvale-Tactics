extends "res://scripts/ui/screen.gd"
## The hall of heroes: every hero's lifetime figures in the open campaign, and
## the achievements earned across all of them.

const Hall := preload("res://scripts/campaign/hall.gd")
const Medals := preload("res://scripts/campaign/medals.gd")
const Rehearsal := preload("res://scripts/campaign/rehearsal.gd")

const STAT_WIDTH := 86
## Kinds of foe listed under those struck down.
const FOES_SHOWN := 8

## The screen to go back to.
var return_to: String


func _init(game_session: Session, back_to: Variant = null) -> void:
	super(game_session)
	return_to = back_to if back_to is String else "title"


func _ready() -> void:
	# Promotions, talents and bonds since the last battle may have earned some.
	var fresh := session.check_achievements()
	var content := UiKit.page(self)
	var header := UiKit.row(24)
	var earned := session.profile.earned.size()
	UiKit.add_all(header, [
		UiKit.heading("Hall of heroes"),
		UiKit.label("%d of %d achievements" % [earned, session.data.achievements.size()], UiKit.ACCENT),
	])
	content.add_child(header)
	var columns := UiKit.row(12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UiKit.add_all(columns, [UiKit.panel(UiKit.scrolling(_heroes())), UiKit.panel(UiKit.scrolling(_achievements()), 380)])
	content.add_child(columns)
	var actions := UiKit.row()
	actions.add_child(UiKit.button("Back", go.bind(return_to)))
	content.add_child(actions)
	if not fresh.is_empty():
		notify("Achievements", "\n".join(fresh.map(func(found: Variant) -> String: return found.name)))


## One row per hero, best first by foes felled, with the leader of each
## figure marked.
func _heroes() -> Control:
	var list := UiKit.column(10)
	var campaign := session.campaign
	if campaign == null or campaign.hall.records.is_empty():
		list.add_child(UiKit.paragraph(
			"No campaign is open, or its heroes have yet to fight. Their deeds will be recorded here.", UiKit.MUTED
		))
		return list
	var hall: Hall = campaign.hall
	var table := GridContainer.new()
	table.columns = Hall.STATS.size() + 1
	table.add_theme_constant_override("h_separation", 12)
	table.add_child(UiKit.label("Hero", UiKit.ACCENT, UiKit.SMALL_SIZE))
	for stat_name in Hall.STATS:
		var title := UiKit.label(Hall.STAT_NAMES[stat_name], UiKit.ACCENT, UiKit.SMALL_SIZE)
		title.custom_minimum_size.x = STAT_WIDTH
		table.add_child(title)
	var heroes: Array = hall.records.keys()
	heroes.sort_custom(func(a: String, b: String) -> bool: return hall.stat(a, "kills") > hall.stat(b, "kills"))
	for hero: String in heroes:
		var standing := campaign.member_named(hero) != null
		table.add_child(UiKit.label(hero if standing else hero + " (fallen)", UiKit.TEXT if standing else UiKit.MUTED))
		for stat_name in Hall.STATS:
			var best := hall.leader(stat_name) == hero and hall.stat(hero, stat_name) > 0
			table.add_child(UiKit.label(str(hall.stat(hero, stat_name)), UiKit.GOOD if best else UiKit.TEXT))
	list.add_child(table)
	list.add_child(UiKit.paragraph("Green marks the hero who leads the company in that figure.", UiKit.MUTED, UiKit.SMALL_SIZE))
	list.add_child(_medals(campaign))
	list.add_child(_foes_felled())
	return list


## Earned achievements first, then those still open with how far along they are.
func _achievements() -> Control:
	var list := UiKit.column(6)
	list.add_child(UiKit.label("Achievements", UiKit.ACCENT))
	var situation := session.profile.context(session.campaign, null, false, session.maps.maps().size())
	var ordered := session.data.achievement_list()
	ordered.sort_custom(func(a: Variant, b: Variant) -> bool:
		return session.profile.has(a.id) and not session.profile.has(b.id)
	)
	for found in ordered:
		var done := session.profile.has(found.id)
		var line := found.name
		if not done:
			var at := found.progress(situation)
			if at.y > 1:
				line += "  (%d/%d)" % [at.x, at.y]
		list.add_child(UiKit.label(line, UiKit.GOOD if done else UiKit.TEXT))
		list.add_child(UiKit.paragraph(found.description, UiKit.MUTED, UiKit.SMALL_SIZE))
	return list


## The best medal of each mission the open campaign has won.
func _medals(campaign: Variant) -> Control:
	var list := UiKit.column(4)
	list.add_child(UiKit.label("Medals", UiKit.ACCENT))
	var won := Rehearsal.missions_won(campaign)
	if won.is_empty():
		list.add_child(UiKit.paragraph("No mission has been won yet.", UiKit.MUTED, UiKit.SMALL_SIZE))
	for mission in won:
		var medal: int = campaign.medals.get(mission.id, Medals.NONE)
		var shown := Medals.NAMES[medal] if medal != Medals.NONE else "none"
		list.add_child(UiKit.label("%s: %s" % [mission.name, shown], UiKit.GOOD if medal == Medals.GOLD else UiKit.TEXT))
	list.add_child(UiKit.paragraph("%d gold of %d won" % [Medals.count(campaign.medals), won.size()], UiKit.MUTED, UiKit.SMALL_SIZE))
	return list


## The kinds of foe struck down most often, across every campaign.
func _foes_felled() -> Control:
	var list := UiKit.column(4)
	list.add_child(UiKit.label("Foes struck down, ever", UiKit.ACCENT))
	var felled: Dictionary = session.profile.codex.felled
	var kinds := felled.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool: return felled[a] > felled[b] or (felled[a] == felled[b] and a < b))
	for class_id: String in kinds.slice(0, FOES_SHOWN):
		var known: Variant = session.data.classes.get(class_id)
		list.add_child(UiKit.label("%s: %d" % [known.name if known != null else class_id, felled[class_id]]))
	if kinds.is_empty():
		list.add_child(UiKit.paragraph("None yet.", UiKit.MUTED, UiKit.SMALL_SIZE))
	return list
