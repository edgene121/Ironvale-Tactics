extends "res://scripts/ui/screen.gd"
## Sets up a skirmish on a generated map or one drawn in the editor: a seed, a
## difficulty and a look at the ground and the foes before committing.

const CustomMap := preload("res://scripts/skirmish/custom_map.gd")
const Describe := preload("res://scripts/ui/describe.gd")
const Records := preload("res://scripts/skirmish/records.gd")
const Skirmish := preload("res://scripts/skirmish/skirmish.gd")

const SIDE_WIDTH := 340
const SEED_WIDTH := 220

## The screen to go back to.
var return_to: String
var difficulty_id: String
var seed_edit: LineEdit
var plan: Skirmish
## The drawn map to fight on, or null for a generated one.
var drawn: CustomMap
var _difficulties: HBoxContainer
var _maps: HBoxContainer
var _preview: Control
var _details: VBoxContainer


func _init(game_session: Session, back_to: Variant = null) -> void:
	super(game_session)
	return_to = back_to if back_to is String else "title"


func _ready() -> void:
	var rules := session.data.skirmish_rules
	difficulty_id = rules.difficulties[mini(1, rules.difficulties.size() - 1)].id
	var content := UiKit.page(self)
	content.add_child(UiKit.heading("Skirmish"))

	var settings := UiKit.row(12)
	seed_edit = LineEdit.new()
	seed_edit.custom_minimum_size.x = SEED_WIDTH
	seed_edit.placeholder_text = "Any number or word"
	seed_edit.text = str(randi() % 100000)
	seed_edit.text_changed.connect(func(_text: String) -> void: refresh())
	_difficulties = UiKit.row()
	UiKit.add_all(settings, [
		UiKit.label("Seed", UiKit.MUTED), seed_edit, UiKit.button("Random", reroll),
		UiKit.button("Seed of the day", use_daily_seed, "The same seed for everyone today"),
		UiKit.label("Difficulty", UiKit.MUTED), _difficulties,
	])
	content.add_child(settings)
	_maps = UiKit.row()
	content.add_child(_maps)

	var columns := UiKit.row(12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview = Control.new()
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details = UiKit.column(10)
	UiKit.add_all(columns, [UiKit.panel(_preview), UiKit.panel(UiKit.scrolling(_details), SIDE_WIDTH)])
	content.add_child(columns)

	var actions := UiKit.row()
	UiKit.add_all(actions, [
		UiKit.button("Fight", fight), UiKit.button("Records", show_records), UiKit.button("Map editor", go.bind("editor")),
		UiKit.button("Back", go.bind(return_to)),
	])
	content.add_child(actions)
	refresh()


## The ground to fight on: generated from the seed, or a saved map.
func _show_maps() -> void:
	UiKit.clear(_maps)
	_maps.add_child(UiKit.label("Map", UiKit.MUTED))
	var generated := UiKit.button("Generated", choose_map.bind(null))
	generated.disabled = drawn == null
	_maps.add_child(generated)
	for map in session.maps.maps():
		var pick := UiKit.button(map.name, choose_map.bind(map))
		pick.disabled = drawn != null and drawn.name == map.name
		_maps.add_child(pick)
	if drawn != null:
		_maps.add_child(UiKit.button("Edit", edit_map))
		_maps.add_child(UiKit.button("Delete", delete_map))


func reroll() -> void:
	seed_edit.text = str(randi() % 100000)
	refresh()


func choose_difficulty(id: String) -> void:
	difficulty_id = id
	refresh()


## Fights on `map`, or on generated ground when it is null.
func choose_map(map: CustomMap) -> void:
	drawn = map
	refresh()


func edit_map() -> void:
	if drawn != null:
		go("editor", drawn)


func delete_map() -> void:
	if drawn == null:
		return
	var doomed := drawn
	confirm("Delete map", "Delete '%s' for good?" % doomed.name, "Delete", func() -> void:
		session.maps.remove(doomed.name)
		choose_map(null)
	)


func fight() -> void:
	session.skirmish = plan
	go("battle", plan.create_battle())


## Generates the skirmish for the current settings and shows it.
func refresh() -> void:
	plan = session.plan_skirmish(seed_edit.text, difficulty_id, drawn)
	_show_maps()
	UiKit.clear(_difficulties)
	for difficulty in session.data.skirmish_rules.difficulties:
		var choice := UiKit.button(difficulty.name, choose_difficulty.bind(difficulty.id))
		choice.disabled = difficulty.id == difficulty_id
		_difficulties.add_child(choice)
	UiKit.clear(_preview)
	var board := board_for(plan.create_battle())
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview.add_child(board)
	UiKit.clear(_details)
	var mission := plan.mission
	UiKit.add_all(_details, [
		UiKit.label(mission.name, UiKit.ACCENT),
		UiKit.paragraph(mission.briefing),
		UiKit.paragraph("Objective: " + mission.objective.describe(), UiKit.ACCENT),
		UiKit.paragraph("Enemies: " + Describe.enemy_roster(mission)),
	])
	if mission.weather != null:
		_details.add_child(UiKit.paragraph(Describe.weather(mission.weather)))
	if mission.commander != null:
		_details.add_child(UiKit.paragraph(Describe.commander(mission.commander)))
	if not mission.waves.is_empty():
		_details.add_child(UiKit.paragraph("More will arrive during the battle.", UiKit.BAD))
	_details.add_child(UiKit.paragraph("Reward: %d gold" % mission.reward_gold, UiKit.GOOD))
	var best := Records.describe(session.profile.records.record(plan.record_key()))
	_details.add_child(UiKit.paragraph("Best: " + best if best != "" else "Not won yet", UiKit.ACCENT))
	var heroes := plan.company.roster.slice(0, plan.party_size()).map(
		func(member: Variant) -> String: return member.name
	)
	_details.add_child(UiKit.paragraph("Fighting: " + ", ".join(PackedStringArray(heroes)), UiKit.MUTED))
	var terms := "Experience, bonds and gold are kept; the campaign does not move on."
	if plan.practice:
		terms = "No campaign is open, so the starting company fights and nothing is kept."
	_details.add_child(UiKit.paragraph(terms, UiKit.MUTED, UiKit.SMALL_SIZE))


func use_daily_seed() -> void:
	seed_edit.text = Records.today()
	refresh()


## The best victories, quickest first.
func show_records() -> void:
	var records := session.profile.records
	var dialog := Modal.new("Skirmish records")
	if records.best.is_empty():
		dialog.body.add_child(UiKit.paragraph("No skirmish has been won yet.", UiKit.MUTED))
	for key in records.ranked():
		var entry := UiKit.row(12)
		var title := UiKit.label(Records.title(key), UiKit.ACCENT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.add_all(entry, [title, UiKit.label(Records.describe(records.record(key)))])
		dialog.body.add_child(entry)
	dialog.add_button("Close", dialog.close)
	open(dialog)
