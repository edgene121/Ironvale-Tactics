extends Control
## Base of every full-window screen. A screen never replaces itself; it asks the
## main scene to by emitting `navigate`.

const BoardView := preload("res://scripts/ui/board_view.gd")
const Modal := preload("res://scripts/ui/modal.gd")
const Session := preload("res://scripts/campaign/session.gd")
const SlotDialog := preload("res://scripts/ui/slot_dialog.gd")
const UiKit := preload("res://scripts/ui/ui_kit.gd")

signal navigate(destination: String, payload: Variant)

var session: Session
## The dialog currently covering the screen, if any.
var modal: Modal


func _init(game_session: Session) -> void:
	session = game_session
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## A board for `shown`, in the player's team colours and animation speed.
func board_for(shown: RefCounted) -> BoardView:
	var board := BoardView.new(shown)
	board.team_colors = session.settings.team_colors()
	board.speed = session.settings.animation_speed
	board.high_contrast = session.settings.high_contrast
	return board


func go(destination: String, payload: Variant = null) -> void:
	navigate.emit(destination, payload)


## Shows `dialog` over the screen, replacing any dialog already open.
func open(dialog: Modal) -> void:
	close_dialog()
	modal = dialog
	dialog.closed.connect(close_dialog)
	add_child(dialog)


func close_dialog() -> void:
	if modal != null:
		remove_child(modal)
		modal.queue_free()
		modal = null


func notify(title: String, text: String) -> void:
	var dialog := Modal.new(title)
	dialog.body.add_child(UiKit.paragraph(text))
	dialog.add_button("Close", dialog.close)
	open(dialog)


func confirm(title: String, text: String, accept: String, action: Callable) -> void:
	var dialog := Modal.new(title)
	dialog.body.add_child(UiKit.paragraph(text))
	dialog.add_button(accept, func() -> void:
		close_dialog()
		action.call()
	)
	dialog.add_button("Cancel", dialog.close)
	open(dialog)


## Offers the save slots for loading, then moves to wherever the save was made.
func open_load_dialog() -> void:
	var dialog := SlotDialog.new(session)
	dialog.loaded.connect(resume)
	open(dialog)


func open_save_dialog(battle: Variant = null) -> void:
	open(SlotDialog.new(session, true, battle))


## Loads a slot and continues from it.
func resume(slot: String) -> void:
	var result := session.load_game(slot)
	if not result.errors.is_empty():
		notify("Could not load", "\n".join(result.errors.slice(0, 6)))
	elif result.battle != null:
		go("battle", result.battle)
	else:
		go("campaign")


func _unhandled_key_input(event: InputEvent) -> void:
	if modal != null and event.is_pressed() and event.keycode == KEY_ESCAPE:
		close_dialog()
		get_viewport().set_input_as_handled()
