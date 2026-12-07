extends "res://scripts/ui/screen.gd"
## Every save at once: load one, copy it to another slot, share it as a line of
## text or paste one in, or delete it.

const Describe := preload("res://scripts/ui/describe.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")

## The screen to go back to.
var return_to: String
var _list: VBoxContainer


func _init(game_session: Session, back_to: Variant = null) -> void:
	super(game_session)
	return_to = back_to if back_to is String else "title"


func _ready() -> void:
	var content := UiKit.page(self)
	content.add_child(UiKit.heading("Saves"))
	content.add_child(UiKit.paragraph(
		"Copies and shared saves go in the numbered slots; the autosave belongs to the game. "
		+ "An ironman campaign is kept only in its autosave.", UiKit.MUTED, UiKit.SMALL_SIZE
	))
	_list = UiKit.column(12)
	content.add_child(UiKit.panel(UiKit.scrolling(_list)))
	var actions := UiKit.row()
	actions.add_child(UiKit.button("Back", go.bind(return_to)))
	content.add_child(actions)
	refresh()


func refresh() -> void:
	UiKit.clear(_list)
	for slot: String in [SaveGame.AUTOSAVE] + SaveGame.MANUAL_SLOTS:
		_list.add_child(_entry(slot))


func _entry(slot: String) -> Control:
	var saves := session.saves
	var used := saves.exists(slot)
	var contents: SaveGame.Loaded = saves.read(slot) if used else null
	var readable := contents != null and contents.errors.is_empty()
	var entry := UiKit.column(4)
	var title := UiKit.label("Autosave" if slot == SaveGame.AUTOSAVE else "Slot " + slot, UiKit.ACCENT)
	var description := "Empty"
	if used:
		description = Describe.save(contents) if readable else "Damaged: " + contents.errors[0]
	UiKit.add_all(entry, [title, UiKit.paragraph(description, UiKit.TEXT if readable else UiKit.MUTED, UiKit.SMALL_SIZE)])
	var buttons := UiKit.row()
	var load := UiKit.button("Load", resume.bind(slot))
	load.disabled = not readable
	buttons.add_child(load)
	var refusal := saves.why_not_share(slot)
	for other in SaveGame.MANUAL_SLOTS:
		if other == slot:
			continue
		var copy := _guarded("Copy to %s" % other, copy_save.bind(slot, other), saves.exists(other))
		copy.disabled = refusal != ""
		copy.tooltip_text = refusal
		buttons.add_child(copy)
	var share := UiKit.button("Share", share_save.bind(slot), "Shows the save as a line of text")
	share.disabled = refusal != ""
	buttons.add_child(share)
	if SaveGame.MANUAL_SLOTS.has(slot):
		buttons.add_child(UiKit.button("Paste", ask_for_text.bind("Paste a save into slot " + slot, "Paste", paste_save.bind(slot))))
	if used:
		buttons.add_child(_guarded("Delete", delete_save.bind(slot), true))
	entry.add_child(buttons)
	return entry


## A button that asks for a second press first when `risky`, for what cannot
## be undone.
static func _guarded(text: String, action: Callable, risky: bool) -> Button:
	return SlotDialog._twice(text, action) if risky else UiKit.button(text, action)


func copy_save(from: String, to: String) -> void:
	var outcome := session.saves.copy(from, to)
	refresh()
	if outcome != OK:
		notify("Not copied", "The save could not be copied (%s)." % error_string(outcome))


func share_save(slot: String) -> void:
	var text := session.saves.export_text(slot)
	if text != "":
		show_shared_text("Share save", text, "Paste this line into the saves screen of any copy of the game.")


## Writes the save in `text` to `slot`. Returns whether it was written.
func paste_save(text: String, slot: String) -> bool:
	var errors := session.saves.import_text(slot, text)
	if not errors.is_empty():
		notify("Could not paste", "\n".join(errors))
		return false
	close_dialog()
	refresh()
	return true


func delete_save(slot: String) -> void:
	session.saves.erase(slot)
	refresh()
