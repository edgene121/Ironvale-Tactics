extends "res://scripts/ui/screen.gd"
## The main menu.

const HelpDialog := preload("res://scripts/ui/help_dialog.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")

const BUTTON_WIDTH := 280
const DIFFICULTY_BUTTON_WIDTH := 110


func _ready() -> void:
	var content := UiKit.page(self)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	for line: Label in [
		UiKit.label("IRONVALE TACTICS", UiKit.ACCENT, UiKit.TITLE_SIZE),
		UiKit.label("Five battles to win back the keep", UiKit.MUTED),
	]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(line)
	var menu := UiKit.column(10)
	menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	menu.custom_minimum_size.x = BUTTON_WIDTH
	content.add_child(menu)
	var latest := session.saves.latest_slot()
	var resume_button := UiKit.button("Continue", resume.bind(latest))
	resume_button.disabled = latest == ""
	var skirmish := UiKit.button("Skirmish", go.bind("skirmish", "title"), "A one-off battle on a generated map")
	skirmish.disabled = session.data.skirmish_rules == null
	UiKit.add_all(menu, [
		resume_button,
		UiKit.button("New campaign", _ask_new_campaign),
		UiKit.button("Load game", open_load_dialog),
		UiKit.button("Saves", go.bind("saves", "title"), "Copy, share, paste and delete saves"),
		skirmish,
		UiKit.button("Hall of heroes", go.bind("hall", "title"), "Lifetime deeds of the open campaign's heroes, and achievements"),
		UiKit.button("Codex", go.bind("codex", "title"), "What has been met so far: classes, skills, conditions, equipment, ground and weather"),
		UiKit.button("Settings", go.bind("settings", "title"), "Interface scale, team colours, animation speed and keys"),
		UiKit.button("How to play", func() -> void: open(HelpDialog.new())),
		UiKit.button("Quit", go.bind("quit")),
	])


func _ask_new_campaign() -> void:
	if not session.saves.exists(SaveGame.AUTOSAVE):
		_choose_difficulty()
		return
	confirm(
		"New campaign", "Starting over replaces the autosave. Numbered save slots are kept.",
		"Start over", _choose_difficulty
	)


## One button per difficulty, each with what it means.
func _choose_difficulty() -> void:
	var modes := session.data.difficulties
	if modes.is_empty():
		_start_new_campaign()
		return
	var dialog := Modal.new("Choose a difficulty")
	for mode: Variant in modes.values():
		var entry := UiKit.row()
		var pick := UiKit.button(mode.name, func() -> void:
			close_dialog()
			_start_new_campaign(mode.id)
		)
		pick.custom_minimum_size.x = DIFFICULTY_BUTTON_WIDTH
		var text := UiKit.paragraph(mode.description, UiKit.MUTED, UiKit.SMALL_SIZE)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.add_all(entry, [pick, text])
		dialog.body.add_child(entry)
	dialog.add_button("Cancel", dialog.close)
	open(dialog)


func _start_new_campaign(difficulty_id := "") -> void:
	session.new_campaign(difficulty_id)
	go("campaign")
