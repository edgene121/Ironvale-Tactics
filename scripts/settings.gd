extends RefCounted
## The player's preferences: interface scale, text size, high contrast, team
## colours that stay apart for colour-blind players, how fast things move, and
## which key does what.
## Kept in a small file beside the saves.

## Sizes of ordinary text on offer, in points.
const TEXT_SIZES: Array[int] = [13, 15, 18, 21]
## Interface scales on offer.
const SCALES: Array[float] = [0.75, 0.9, 1.0, 1.25, 1.5]
## Animation speeds on offer: enemy moves and floating numbers run this many
## times as fast.
const SPEEDS: Array[float] = [0.5, 1.0, 2.0, 4.0]
## Team colours, the heroes' then the foes', for each palette. The colour-blind
## palettes keep the two apart by lightness as well as hue.
const PALETTES := {
	"standard": [Color("3d7bd9"), Color("c4453c")],
	"deuteranopia": [Color("2f6db5"), Color("e69f00")],
	"protanopia": [Color("1f78b4"), Color("f0e442")],
	"tritanopia": [Color("009e73"), Color("a3195b")],
}
const PALETTE_NAMES := {
	"standard": "Standard", "deuteranopia": "Red-green (deuteranopia)",
	"protanopia": "Red-blind (protanopia)", "tritanopia": "Blue-yellow (tritanopia)",
}
## Commands that keys are bound to, in the order the settings show them, with
## the key each has unless the player changes it.
const DEFAULT_KEYS := {
	"cursor_up": KEY_UP, "cursor_down": KEY_DOWN, "cursor_left": KEY_LEFT, "cursor_right": KEY_RIGHT,
	"confirm": KEY_ENTER, "back": KEY_ESCAPE, "attack": KEY_A, "wait": KEY_W, "undo": KEY_U,
	"next_hero": KEY_TAB, "end_turn": KEY_SPACE, "mount": KEY_M, "work": KEY_E, "restart": KEY_R,
	"rewind": KEY_BACKSPACE, "foresight": KEY_F, "threat": KEY_T,
}
const ACTION_NAMES := {
	"cursor_up": "Cursor up", "cursor_down": "Cursor down", "cursor_left": "Cursor left",
	"cursor_right": "Cursor right", "confirm": "Choose / continue", "back": "Back / menu",
	"attack": "Aim attack", "wait": "Wait", "undo": "Undo move", "next_hero": "Next hero",
	"end_turn": "End turn", "mount": "Mount or dismount", "work": "Work an object", "restart": "Restart mission",
	"rewind": "Rewind turn", "foresight": "Foresight (Story)", "threat": "Show all threats",
}
## Number keys pick skills and choices; they cannot be bound to anything else.
const RESERVED: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]

var path: String
var ui_scale := 1.0
var palette := "standard"
var animation_speed := 1.0
var text_size := 15
## Bright edges on frames, buttons and the units on the board.
var high_contrast := false
## Field notes on what a battle brings that is new.
var show_hints := true
## Ask before ending a turn while heroes have yet to act.
var confirm_end_turn := false
## Action -> Key.
var keys := {}


func _init(settings_path := "") -> void:
	path = settings_path
	reset_keys()
	if path != "":
		load_file()


## Every preference as it was before the player changed anything.
func reset_all() -> void:
	ui_scale = 1.0
	palette = "standard"
	animation_speed = 1.0
	text_size = 15
	high_contrast = false
	show_hints = true
	confirm_end_turn = false
	reset_keys()


func reset_keys() -> void:
	keys = DEFAULT_KEYS.duplicate()


func team_colors() -> Array:
	return PALETTES[palette]


## The action bound to the key of `event`, or "" for none.
func action_for(event: InputEvent) -> String:
	if not event is InputEventKey:
		return ""
	var pressed: Key = event.keycode
	for action: String in keys:
		if keys[action] == pressed:
			return action
	return ""


## Binds `action` to `key`. An action already on that key swaps to the key
## `action` had, so no key does two things and no action is left without one.
## Number keys and unknown actions are refused.
func bind(action: String, key: Key) -> bool:
	if not keys.has(action) or RESERVED.has(key) or key == KEY_NONE:
		return false
	var before: Key = keys[action]
	for other: String in keys:
		if other != action and keys[other] == key:
			keys[other] = before
	keys[action] = key
	return true


static func key_name(key: Key) -> String:
	return OS.get_keycode_string(key)


## Picks the nearest of `options` to `value`.
static func nearest(options: Array, value: float) -> float:
	var best := float(options[0])
	for option: Variant in options:
		if absf(float(option) - value) < absf(best - value):
			best = float(option)
	return best


func to_dict() -> Dictionary:
	var bound := {}
	for action: String in keys:
		bound[action] = key_name(keys[action])
	return {
		"ui_scale": ui_scale, "palette": palette, "animation_speed": animation_speed, "text_size": text_size,
		"high_contrast": high_contrast, "show_hints": show_hints, "confirm_end_turn": confirm_end_turn,
		"keys": bound,
	}


## Takes what it can from `saved`, keeping the defaults for anything missing,
## unknown or clashing, as a hand-edited file might be.
func apply_dict(saved: Dictionary) -> void:
	ui_scale = nearest(SCALES, float(saved.get("ui_scale", 1.0)))
	animation_speed = nearest(SPEEDS, float(saved.get("animation_speed", 1.0)))
	text_size = int(nearest(TEXT_SIZES, float(saved.get("text_size", 15))))
	var contrast: Variant = saved.get("high_contrast", false)
	high_contrast = contrast is bool and contrast
	var hinting: Variant = saved.get("show_hints", true)
	show_hints = hinting if hinting is bool else true
	var asking: Variant = saved.get("confirm_end_turn", false)
	confirm_end_turn = asking if asking is bool else false
	var chosen: Variant = saved.get("palette", "standard")
	palette = chosen if chosen is String and PALETTES.has(chosen) else "standard"
	reset_keys()
	var bound: Variant = saved.get("keys", {})
	if bound is Dictionary:
		for action: String in bound:
			var key := OS.find_keycode_from_string(str(bound[action]))
			if keys.has(action) and key != KEY_NONE:
				bind(action, key)


func load_file() -> void:
	if not FileAccess.file_exists(path):
		return
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary:
		push_warning("The settings at %s could not be read; the defaults are used" % path)
		return
	apply_dict(parser.data)


func save() -> Error:
	if path == "":
		return OK
	var made := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if made != OK:
		return made
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict(), "\t"))
	file.close()
	return OK
