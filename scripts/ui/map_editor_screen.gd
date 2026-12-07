extends "res://scripts/ui/screen.gd"
## Draws skirmish maps: paint terrain, objects and both sides' starting zones,
## see what still stops the map from being fought on, save it, and share it as
## a line of text.

const Battle := preload("res://scripts/battle.gd")
const CustomMap := preload("res://scripts/skirmish/custom_map.gd")
const EditHistory := preload("res://scripts/skirmish/edit_history.gd")
const Grid := preload("res://scripts/battle_grid.gd")

const PALETTE_WIDTH := 200
const SIDE_WIDTH := 300
const DEFAULT_SIZE := Vector2i(12, 9)
## Zone brushes, by the team number CustomMap uses.
const ZONE_NAMES: Array[String] = ["Heroes start", "Foes start"]

var map: CustomMap
## What a click paints: "terrain", "object", "zone" or "erase", and which one.
var brush_kind := "terrain"
var brush_value: Variant = "."
## Ground paints the whole patch of the same ground it is put on.
var fill_mode := false
var history := EditHistory.new()
var board: BoardView
var name_edit: LineEdit
var width_box: SpinBox
var height_box: SpinBox
var _palette: VBoxContainer
var _board_holder: Control
var _report: VBoxContainer


## Opens `drawn` for editing, or a blank map.
func _init(game_session: Session, drawn: Variant = null) -> void:
	super(game_session)
	map = drawn if drawn is CustomMap else CustomMap.blank(DEFAULT_SIZE.x, DEFAULT_SIZE.y, _ground())


func _ready() -> void:
	var content := UiKit.page(self)
	var top := UiKit.row(10)
	name_edit = LineEdit.new()
	name_edit.text = map.name
	name_edit.max_length = CustomMap.NAME_LENGTH
	name_edit.custom_minimum_size.x = 220
	name_edit.text_changed.connect(func(text: String) -> void:
		map.name = text
		_show_report()
	)
	width_box = _size_box(map.size().x, CustomMap.MIN_SIZE.x, CustomMap.MissionDef.MAX_SIZE.x)
	height_box = _size_box(map.size().y, CustomMap.MIN_SIZE.y, CustomMap.MissionDef.MAX_SIZE.y)
	UiKit.add_all(top, [
		UiKit.heading("Map editor"), UiKit.label("Name", UiKit.MUTED), name_edit,
		UiKit.label("Size", UiKit.MUTED), width_box, UiKit.label("by", UiKit.MUTED), height_box,
		UiKit.button("Resize", resize_map),
	])
	content.add_child(top)
	var columns := UiKit.row(12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_palette = UiKit.column(4)
	_board_holder = Control.new()
	_board_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_report = UiKit.column(8)
	UiKit.add_all(columns, [
		UiKit.panel(UiKit.scrolling(_palette), PALETTE_WIDTH),
		UiKit.panel(_board_holder),
		UiKit.panel(UiKit.scrolling(_report), SIDE_WIDTH),
	])
	content.add_child(columns)
	var actions := UiKit.row()
	UiKit.add_all(actions, [
		UiKit.button("Save", save_map),
		UiKit.button("Undo", undo, "Ctrl+Z"),
		UiKit.button("Redo", redo, "Ctrl+Y"),
		UiKit.button("Mirror", mirror_map, "Copy the left half onto the right, with the foes starting opposite the heroes"),
		UiKit.button("Copy as text", copy_text),
		UiKit.button("Paste text", open_paste),
		UiKit.button("New map", func() -> void: go("editor")),
		UiKit.button("Back", go.bind("skirmish", "title")),
	])
	content.add_child(actions)
	_build_palette()
	refresh()


## Chooses what clicks paint.
func choose_brush(kind: String, value: Variant) -> void:
	brush_kind = kind
	brush_value = value
	_build_palette()


## Applies the brush to `cell`.
func paint(cell: Vector2i) -> void:
	_change(func() -> void:
		match brush_kind:
			"terrain":
				if fill_mode:
					map.fill_terrain(cell, brush_value)
				else:
					map.paint_terrain(cell, brush_value)
			"object":
				map.place_object(cell, brush_value)
			"zone":
				map.paint_zone(cell, brush_value)
			"erase":
				map.erase(cell)
	)


func resize_map() -> void:
	_change(func() -> void: map.resize(int(width_box.value), int(height_box.value), _ground()))


func mirror_map() -> void:
	_change(map.mirror)


func toggle_fill() -> void:
	fill_mode = not fill_mode
	_build_palette()


## Makes a change through `edit`, remembering the map as it was for undo.
func _change(edit: Callable) -> void:
	var before := map.to_dict()
	edit.call()
	if map.to_dict() != before:
		history.record(before)
	refresh()


func undo() -> void:
	_restore(history.undo(map.to_dict()))


func redo() -> void:
	_restore(history.redo(map.to_dict()))


## Puts back a map kept by the history, if there is one.
func _restore(state: Variant) -> void:
	if state == null:
		return
	var errors: Array[String] = []
	var restored: CustomMap = CustomMap.from_dict(state, errors)
	if restored != null:
		_show_map(restored)


## Edits `shown` from now on.
func _show_map(shown: CustomMap) -> void:
	map = shown
	name_edit.text = map.name
	width_box.value = map.size().x
	height_box.value = map.size().y
	refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if modal == null and event.is_pressed() and event.is_command_or_control_pressed():
		match event.keycode:
			KEY_Z:
				undo()
				get_viewport().set_input_as_handled()
				return
			KEY_Y:
				redo()
				get_viewport().set_input_as_handled()
				return
	super(event)


## Saves the map, once nothing stops it from being fought on.
func save_map() -> void:
	var problems := map.problems(session.data.terrain)
	if not problems.is_empty():
		notify("Not yet", "The map cannot be saved until it is ready:\n" + "\n".join(problems))
		return
	if session.maps.save(map) != OK:
		notify("Not saved", "The map could not be written.")
		return
	var earned := session.check_achievements()
	var news := "" if earned.is_empty() else "\nAchievement: " + earned[0].name
	notify("Saved", "'%s' is in the skirmish menu.%s" % [map.name, news])


## Shows the map as a line of text, and puts it on the clipboard where there is one.
func copy_text() -> void:
	show_shared_text("Share map", map.to_text(), "Anyone can paste this line into their own map editor.")


func open_paste() -> void:
	ask_for_text("Paste a map", "Open", paste)


## Opens the map in shared `text`, if it is one this game can draw.
func paste(text: String) -> bool:
	var errors: Array[String] = []
	var pasted: CustomMap = CustomMap.from_text(text, errors)
	if pasted != null:
		var terrain := session.data.terrain
		var unknown := Array(pasted.rows).any(func(row: String) -> bool:
			return Array(row.split("")).any(func(symbol: String) -> bool: return not terrain.has(symbol))
		)
		if unknown:
			errors.append("The map uses ground this game does not have.")
	if not errors.is_empty():
		notify("Could not open", "\n".join(errors))
		return false
	close_dialog()
	history.record(map.to_dict())
	_show_map(pasted)
	return true


func refresh() -> void:
	UiKit.clear(_board_holder)
	var preview := Battle.new(Grid.new(map.rows, session.data.terrain))
	preview.place_objects(map.object_templates(), session.data.object_rules)
	board = board_for(preview)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.marks = {"move": map.player_zone, "reach": map.enemy_zone}
	board.show_everything = true
	board.cell_clicked.connect(paint)
	board.back_requested.connect(func() -> void: choose_brush("erase", null))
	_board_holder.add_child(board)
	_show_report()


func _show_report() -> void:
	UiKit.clear(_report)
	_report.add_child(UiKit.label("Ready to fight?", UiKit.ACCENT))
	var problems := map.problems(session.data.terrain)
	if problems.is_empty():
		_report.add_child(UiKit.paragraph("Yes. Every starting cell can be reached on foot.", UiKit.GOOD))
	for problem in problems:
		_report.add_child(UiKit.paragraph(problem, UiKit.BAD, UiKit.SMALL_SIZE))
	_report.add_child(UiKit.paragraph(
		"Blue cells: where the heroes start (up to six take the field). Red cells: where the foes start; "
		+ "the seed picks them, the goal and the weather. Right click picks the eraser.",
		UiKit.MUTED, UiKit.SMALL_SIZE
	))


func _build_palette() -> void:
	UiKit.clear(_palette)
	_palette.add_child(UiKit.label("Ground", UiKit.ACCENT))
	var terrain := session.data.terrain
	for symbol: String in terrain:
		_palette.add_child(_brush_button(terrain[symbol].name, "terrain", symbol))
	_palette.add_child(UiKit.button("Fill: %s" % ("on" if fill_mode else "off"), toggle_fill,
		"Ground fills the whole patch it is put on"))
	if session.data.object_rules != null:
		_palette.add_child(UiKit.label("Objects", UiKit.ACCENT))
		for kind in CustomMap.KINDS:
			_palette.add_child(_brush_button(kind.capitalize(), "object", kind))
	_palette.add_child(UiKit.label("Zones", UiKit.ACCENT))
	for team in ZONE_NAMES.size():
		_palette.add_child(_brush_button(ZONE_NAMES[team], "zone", team))
	_palette.add_child(_brush_button("Eraser", "erase", null))


func _brush_button(text: String, kind: String, value: Variant) -> Button:
	var button := UiKit.button(text, choose_brush.bind(kind, value))
	button.disabled = brush_kind == kind and typeof(brush_value) == typeof(value) and brush_value == value
	return button


func _size_box(value: int, low: int, high: int) -> SpinBox:
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.value = value
	return box


## The ground a new map, or new rows, are laid with.
func _ground() -> String:
	var rules := session.data.skirmish_rules
	return rules.terrain["open"] if rules != null else session.data.terrain.keys()[0]
