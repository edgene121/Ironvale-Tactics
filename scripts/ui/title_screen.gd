extends "res://scripts/ui/screen.gd"
## The main menu.

const HelpDialog := preload("res://scripts/ui/help_dialog.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")

const BUTTON_WIDTH := 280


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
		skirmish,
		UiKit.button("How to play", func() -> void: open(HelpDialog.new())),
		UiKit.button("Quit", go.bind("quit")),
	])


func _ask_new_campaign() -> void:
	if not session.saves.exists(SaveGame.AUTOSAVE):
		_start_new_campaign()
		return
	confirm(
		"New campaign", "Starting over replaces the autosave. Numbered save slots are kept.",
		"Start over", _start_new_campaign
	)


func _start_new_campaign() -> void:
	session.new_campaign()
	go("campaign")
