extends "res://scripts/ui/modal.gd"
## The list of save slots, for either saving or loading.

const Describe := preload("res://scripts/ui/describe.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const Session := preload("res://scripts/campaign/session.gd")

## A slot was chosen for loading.
signal loaded(slot: String)

var _session: Session
var _saving: bool
var _battle: Variant
var _status: Label


func _init(session: Session, saving := false, battle: Variant = null) -> void:
	super("Save game" if saving else "Load game")
	_session = session
	_saving = saving
	_battle = battle
	_status = UiKit.paragraph("", UiKit.GOOD)
	add_button("Close", close)
	_list()


func save_to(slot: String) -> void:
	var outcome := _session.saves.write(slot, _session.campaign, _battle)
	_list()
	if outcome == OK:
		_status.text = "Saved to slot %s." % slot
		_status.add_theme_color_override("font_color", UiKit.GOOD)
	else:
		_status.text = "Could not save: " + error_string(outcome)
		_status.add_theme_color_override("font_color", UiKit.BAD)


func _list() -> void:
	if _status.get_parent() != null:
		_status.get_parent().remove_child(_status)
	UiKit.clear(body)
	var slots: Array[String] = []
	slots.assign(SaveGame.MANUAL_SLOTS)
	if not _saving:
		slots.push_front(SaveGame.AUTOSAVE)
	for slot in slots:
		body.add_child(_entry(slot))
	body.add_child(_status)


func _entry(slot: String) -> Control:
	var title := "Autosave" if slot == SaveGame.AUTOSAVE else "Slot " + slot
	var used := _session.saves.exists(slot)
	var description := "Empty"
	var readable := false
	if used:
		var contents := _session.saves.read(slot)
		readable = contents.errors.is_empty()
		description = Describe.save(contents)
	var text := UiKit.column(2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.add_all(text, [
		UiKit.label(title, UiKit.ACCENT),
		UiKit.paragraph(description, UiKit.TEXT if used else UiKit.MUTED, UiKit.SMALL_SIZE),
	])
	var line := UiKit.row()
	line.add_child(text)
	var choose: Button
	if _saving and used:
		choose = _twice("Overwrite", save_to.bind(slot))
	elif _saving:
		choose = UiKit.button("Save", save_to.bind(slot))
	else:
		choose = UiKit.button("Load", func() -> void: loaded.emit(slot))
		choose.disabled = not readable
	line.add_child(choose)
	if used:
		line.add_child(_twice("Delete", _erase.bind(slot)))
	return line


func _erase(slot: String) -> void:
	_session.saves.erase(slot)
	_list()


## A button that acts only on the second press, for what cannot be undone.
static func _twice(text: String, action: Callable) -> Button:
	var result := UiKit.button(text, func() -> void: pass)
	result.pressed.connect(func() -> void:
		if result.text == text:
			result.text = "Confirm " + text.to_lower()
		else:
			action.call()
	)
	return result
