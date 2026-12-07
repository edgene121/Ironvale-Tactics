extends "res://scripts/ui/screen.gd"
## The codex: missions, classes, skills, conditions, equipment, ground and
## weather, each described from the data once it has been come across, and
## hidden until then.

const Codex := preload("res://scripts/campaign/codex.gd")
const Describe := preload("res://scripts/ui/describe.gd")

const LIST_WIDTH := 260
const HIDDEN := "???"

## The screen to go back to.
var return_to: String
var category := "missions"
## The entry shown on the right, or null.
var chosen: Variant
var _tabs: HBoxContainer
var _list: VBoxContainer
var _page: VBoxContainer
var _found: Label


func _init(game_session: Session, back_to: Variant = null) -> void:
	super(game_session)
	return_to = back_to if back_to is String else "title"


func _ready() -> void:
	# The open campaign's company and stores count as come across.
	session.update_codex()
	var content := UiKit.page(self)
	var header := UiKit.row(24)
	_found = UiKit.label("", UiKit.ACCENT)
	UiKit.add_all(header, [UiKit.heading("Codex"), _found])
	_tabs = UiKit.row()
	var columns := UiKit.row(12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = UiKit.column(6)
	_page = UiKit.column(8)
	UiKit.add_all(columns, [UiKit.panel(UiKit.scrolling(_list), LIST_WIDTH), UiKit.panel(UiKit.scrolling(_page))])
	var actions := UiKit.row()
	actions.add_child(UiKit.button("Back", go.bind(return_to)))
	UiKit.add_all(content, [header, _tabs, columns, actions])
	refresh()


func show_category(id: String) -> void:
	category = id
	chosen = null
	refresh()


func show_entry(entry: Variant) -> void:
	chosen = entry
	refresh()


func refresh() -> void:
	var codex: Codex = session.profile.codex
	_found.text = "%d of %d found" % [codex.count(), Codex.size_of(session.data)]
	UiKit.clear(_tabs)
	for id in Codex.CATEGORIES:
		var tab := UiKit.button("%s %d/%d" % [Codex.CATEGORY_NAMES[id], codex.count(id), Codex.size_of(session.data, id)],
			show_category.bind(id))
		tab.disabled = id == category
		_tabs.add_child(tab)
	UiKit.clear(_list)
	for entry: Variant in Codex.entries(session.data, category):
		var known := codex.has(category, Codex.id_of(category, entry))
		var pick := UiKit.button(entry.name if known else HIDDEN, show_entry.bind(entry))
		pick.disabled = not known or entry == chosen
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list.add_child(pick)
	UiKit.clear(_page)
	if chosen == null:
		_page.add_child(UiKit.paragraph(
			"Choose an entry. Hidden ones are found by meeting a class in battle, owning a piece of equipment, "
			+ "fighting on the ground or in the weather.", UiKit.MUTED
		))
		return
	_page.add_child(UiKit.heading(chosen.name))
	for line in page_lines(chosen):
		_page.add_child(UiKit.paragraph(line))


## What the codex says about `entry` of the current category.
func page_lines(entry: Variant) -> Array[String]:
	var lines: Array[String] = []
	match category:
		"missions":
			lines = Describe.mission_sheet(entry)
		"classes":
			lines = Describe.class_sheet(entry)
			var felled: int = session.profile.codex.felled.get(entry.id, 0)
			if felled > 0:
				lines.append("Struck down so far: %d" % felled)
		"skills":
			lines.assign(Describe.action(entry, null).split("\n").slice(1))
		"statuses":
			lines = Describe.status_sheet(entry)
		"items":
			lines.append(Describe.item(entry))
			if entry.price > 0:
				lines.append("Worth %d gold" % entry.price)
		"terrain":
			lines = Describe.terrain_sheet(entry, session.data.terrain)
		"weather":
			lines.append(entry.description)
	return lines
