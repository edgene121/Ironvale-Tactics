extends "res://scripts/ui/screen.gd"
## The player's preferences: interface scale, text size, contrast, team
## colours, animation speed and the keys of the battle commands. Every change is
## saved at once.

const Settings := preload("res://scripts/settings.gd")

const CHOICE_WIDTH := 90
const ACTION_WIDTH := 180
const KEY_WIDTH := 120
const SWATCH_SIZE := Vector2(22, 22)

## The main scene resizes the interface when this fires.
signal settings_changed

## The screen to go back to.
var return_to: String
## The command waiting for its new key, or "" when none is.
var rebinding := ""
var _body: VBoxContainer


func _init(game_session: Session, back_to: Variant = null) -> void:
	super(game_session)
	return_to = back_to if back_to is String else "title"


func _ready() -> void:
	var content := UiKit.page(self)
	content.add_child(UiKit.heading("Settings"))
	_body = UiKit.column(14)
	content.add_child(UiKit.panel(UiKit.scrolling(_body)))
	var actions := UiKit.row()
	UiKit.add_all(actions, [
		UiKit.button("Default keys", restore_keys, "Puts every command back on its usual key"),
		UiKit.button("All defaults", restore_all, "Puts every setting back as it was"),
		UiKit.button("Back", go.bind(return_to)),
	])
	content.add_child(actions)
	refresh()


func refresh() -> void:
	UiKit.clear(_body)
	var settings := session.settings
	_body.add_child(_choices("Interface scale", Settings.SCALES, settings.ui_scale, choose_scale,
		func(value: float) -> String: return "%d%%" % roundi(value * 100)))
	_body.add_child(_choices("Animation speed", Settings.SPEEDS, settings.animation_speed, choose_speed,
		func(value: float) -> String: return "x%s" % str(value)))
	_body.add_child(_choices("Text size", Settings.TEXT_SIZES, settings.text_size, choose_text_size,
		func(value: int) -> String: return "%d pt" % value))
	_body.add_child(_toggle("High contrast", settings.high_contrast, toggle_contrast,
		"Bright edges on frames, buttons and units"))
	_body.add_child(_toggle("Field notes", settings.show_hints, toggle_hints,
		"A word on each new thing a battle brings, given once"))
	_body.add_child(_toggle("Ask before ending a turn", settings.confirm_end_turn, toggle_confirm,
		"When heroes have yet to act"))
	_body.add_child(UiKit.label("Team colours", UiKit.ACCENT))
	for id: String in Settings.PALETTES:
		var entry := UiKit.row()
		var pick := UiKit.button(Settings.PALETTE_NAMES[id], choose_palette.bind(id))
		pick.disabled = id == settings.palette
		pick.custom_minimum_size.x = 260
		entry.add_child(pick)
		for color: Color in Settings.PALETTES[id]:
			var swatch := ColorRect.new()
			swatch.color = color
			swatch.custom_minimum_size = SWATCH_SIZE
			entry.add_child(swatch)
		_body.add_child(entry)
	_body.add_child(UiKit.paragraph(
		"Foes are also marked with a notch, so the sides can be told apart without colour.",
		UiKit.MUTED, UiKit.SMALL_SIZE
	))
	_body.add_child(UiKit.label("Keys", UiKit.ACCENT))
	var table := GridContainer.new()
	table.columns = 3
	table.add_theme_constant_override("h_separation", 12)
	for action: String in Settings.DEFAULT_KEYS:
		var name_label := UiKit.label(Settings.ACTION_NAMES[action])
		name_label.custom_minimum_size.x = ACTION_WIDTH
		var shown := "press a key..." if action == rebinding else Settings.key_name(settings.keys[action])
		var key_label := UiKit.label(shown, UiKit.ACCENT if action == rebinding else UiKit.TEXT)
		key_label.custom_minimum_size.x = KEY_WIDTH
		var change := UiKit.button("Change", start_rebinding.bind(action), "Then press the new key; Esc keeps the old one")
		change.name = "Change " + action
		change.disabled = rebinding != ""
		UiKit.add_all(table, [name_label, key_label, change])
	_body.add_child(table)
	_body.add_child(UiKit.paragraph(
		"Number keys always pick skills and items. A key taken by another command swaps with it.",
		UiKit.MUTED, UiKit.SMALL_SIZE
	))


## A labelled row with one button per option, the current one disabled.
func _choices(title: String, options: Array, current: float, action: Callable, text: Callable) -> Control:
	var entry := UiKit.row()
	var caption := UiKit.label(title, UiKit.ACCENT)
	caption.custom_minimum_size.x = ACTION_WIDTH
	entry.add_child(caption)
	for option: Variant in options:
		var pick := UiKit.button(text.call(option), action.bind(option))
		pick.custom_minimum_size.x = CHOICE_WIDTH
		pick.disabled = is_equal_approx(float(option), current)
		entry.add_child(pick)
	return entry


## A labelled row with one button saying whether `value` is on.
func _toggle(title: String, value: bool, action: Callable, tooltip: String) -> Control:
	var entry := UiKit.row()
	var caption := UiKit.label(title, UiKit.ACCENT)
	caption.custom_minimum_size.x = ACTION_WIDTH
	var button := UiKit.button("On" if value else "Off", action, tooltip)
	button.name = title
	UiKit.add_all(entry, [caption, button])
	return entry


func toggle_confirm() -> void:
	session.settings.confirm_end_turn = not session.settings.confirm_end_turn
	_changed()


func toggle_hints() -> void:
	session.settings.show_hints = not session.settings.show_hints
	_changed()


func choose_scale(value: float) -> void:
	session.settings.ui_scale = value
	_changed()


func choose_speed(value: float) -> void:
	session.settings.animation_speed = value
	_changed()


func choose_text_size(value: int) -> void:
	session.settings.text_size = value
	_changed()


func toggle_contrast() -> void:
	session.settings.high_contrast = not session.settings.high_contrast
	_changed()


func choose_palette(id: String) -> void:
	session.settings.palette = id
	_changed()


func start_rebinding(action: String) -> void:
	rebinding = action
	refresh()


func restore_all() -> void:
	rebinding = ""
	session.settings.reset_all()
	_changed()


func restore_keys() -> void:
	rebinding = ""
	session.settings.reset_keys()
	_changed()


func _changed() -> void:
	var result := session.settings.save()
	if result != OK:
		notify("Not saved", "The settings could not be written (%s)." % error_string(result))
	settings_changed.emit()
	refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if rebinding == "" or not event.is_pressed() or event.is_echo():
		super(event)
		return
	get_viewport().set_input_as_handled()
	var key: Key = event.keycode
	var action := rebinding
	rebinding = ""
	if key == KEY_ESCAPE and action != "back":
		refresh()
		return
	if not session.settings.bind(action, key):
		notify("Key not available", "%s is kept for skills and items." % Settings.key_name(key))
		refresh()
		return
	_changed()
