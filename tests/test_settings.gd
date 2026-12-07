extends "res://tests/case.gd"
## The player's preferences: key binding rules, palettes, and the settings file
## surviving a round trip and a damaged or hand-edited copy.

const Settings := preload("res://scripts/settings.gd")

const DIRECTORY := "user://test_settings"
const PATH := DIRECTORY + "/settings.json"


func clean_up() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	if DirAccess.dir_exists_absolute(DIRECTORY):
		DirAccess.remove_absolute(DIRECTORY)


func _press(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func test_the_defaults() -> void:
	var settings := Settings.new()
	equal(settings.ui_scale, 1.0, "full size")
	equal(settings.animation_speed, 1.0, "usual speed")
	equal(settings.palette, "standard", "standard colours")
	equal(settings.action_for(_press(KEY_SPACE)), "end_turn", "space ends the turn")
	equal(settings.action_for(_press(KEY_1)), "", "number keys are no command")
	equal(settings.action_for(InputEventMouseButton.new()), "", "a click is no key")
	for action: String in Settings.DEFAULT_KEYS:
		check(Settings.ACTION_NAMES.has(action), "%s has a name" % action)


func test_binding_a_taken_key_swaps_the_two() -> void:
	var settings := Settings.new()
	check(settings.bind("wait", KEY_Z), "a free key")
	equal(settings.action_for(_press(KEY_Z)), "wait", "Z now waits")
	equal(settings.action_for(_press(KEY_W)), "", "W does nothing")
	check(settings.bind("undo", KEY_Z), "a key taken by another command")
	equal(settings.keys["undo"], KEY_Z, "undo moved to Z")
	equal(settings.keys["wait"], KEY_U, "and wait took undo's old key")
	var used := {}
	for action: String in settings.keys:
		check(not used.has(settings.keys[action]), "%s shares no key" % action)
		used[settings.keys[action]] = true


func test_some_bindings_are_refused() -> void:
	var settings := Settings.new()
	check(not settings.bind("wait", KEY_3), "number keys pick skills")
	check(not settings.bind("fly", KEY_F), "no such command")
	check(not settings.bind("wait", KEY_NONE), "no key at all")
	equal(settings.keys["wait"], KEY_W, "wait is unchanged")
	settings.bind("wait", KEY_F)
	settings.reset_keys()
	equal(settings.keys, Settings.DEFAULT_KEYS, "the defaults come back")


func test_every_palette_keeps_the_sides_apart() -> void:
	for id: String in Settings.PALETTES:
		var colors: Array = Settings.PALETTES[id]
		equal(colors.size(), 2, "%s has two colours" % id)
		check(Settings.PALETTE_NAMES.has(id), "%s has a name" % id)
		if id != "standard":
			check(absf(colors[0].get_luminance() - colors[1].get_luminance()) > 0.15,
				"%s differs in lightness, not only hue" % id)
	var settings := Settings.new()
	settings.palette = "tritanopia"
	equal(settings.team_colors(), Settings.PALETTES["tritanopia"], "the chosen palette is used")


func test_settings_survive_a_save() -> void:
	var settings := Settings.new(PATH)
	settings.ui_scale = 1.25
	settings.animation_speed = 2.0
	settings.palette = "deuteranopia"
	settings.bind("end_turn", KEY_N)
	equal(settings.save(), OK, "written")
	var loaded := Settings.new(PATH)
	equal(loaded.ui_scale, 1.25, "scale")
	equal(loaded.animation_speed, 2.0, "speed")
	equal(loaded.palette, "deuteranopia", "palette")
	equal(loaded.keys["end_turn"], KEY_N, "the new key")
	equal(loaded.keys, settings.keys, "every key")
	equal(Settings.new("").save(), OK, "settings without a file are not written")


func test_a_hand_edited_file_keeps_what_it_can() -> void:
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"ui_scale": 1.3, "animation_speed": "fast", "palette": "purple",
		"keys": {"wait": "Q", "undo": "Q", "jump": "J", "attack": "not a key", "end_turn": "3"},
	}, "", false))
	file.close()
	var settings := Settings.new(PATH)
	equal(settings.ui_scale, 1.25, "the nearest scale on offer")
	equal(settings.animation_speed, Settings.nearest(Settings.SPEEDS, 0.0), "an unreadable speed falls to the slowest")
	equal(settings.palette, "standard", "an unknown palette")
	equal(settings.keys["undo"], KEY_Q, "the last of two claims on a key wins")
	equal(settings.keys["wait"], KEY_U, "and the other swaps out")
	equal(settings.keys["attack"], KEY_A, "an unknown key name is ignored")
	equal(settings.keys["end_turn"], KEY_SPACE, "a number key is refused")


func test_a_damaged_file_gives_the_defaults() -> void:
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	var settings := Settings.new(PATH)
	equal(settings.ui_scale, 1.0, "full size")
	equal(settings.keys, Settings.DEFAULT_KEYS, "the usual keys")


func test_text_size_and_contrast_are_kept() -> void:
	var settings := Settings.new(PATH)
	equal(settings.text_size, 15, "the usual size")
	check(not settings.high_contrast, "ordinary contrast")
	settings.text_size = 21
	settings.high_contrast = true
	settings.save()
	var loaded := Settings.new(PATH)
	equal(loaded.text_size, 21, "the larger text")
	check(loaded.high_contrast, "high contrast")
	loaded.apply_dict({"text_size": 30, "high_contrast": "yes"})
	equal(loaded.text_size, 21, "the nearest size on offer")
	check(not loaded.high_contrast, "only true turns contrast on")


func test_the_theme_follows_text_size_and_contrast() -> void:
	var UiKit := preload("res://scripts/ui/ui_kit.gd")
	var usual := UiKit.theme()
	var large := UiKit.theme(21, true)
	equal(usual.default_font_size, 15, "ordinary text")
	equal(large.default_font_size, 21, "larger text")
	var plain: StyleBoxFlat = usual.get_stylebox("panel", "PanelContainer")
	var bright: StyleBoxFlat = large.get_stylebox("panel", "PanelContainer")
	check(bright.border_width_left > plain.border_width_left, "thicker edges")
	equal(bright.border_color, Color.WHITE, "in white")
	check(large.get_color("font_disabled_color", "Button").get_luminance()
		> usual.get_color("font_disabled_color", "Button").get_luminance(), "disabled buttons stay readable")


func test_asking_before_ending_a_turn_is_kept() -> void:
	var settings := Settings.new(PATH)
	check(not settings.confirm_end_turn, "off unless chosen")
	settings.confirm_end_turn = true
	settings.save()
	check(Settings.new(PATH).confirm_end_turn, "kept")
	settings.apply_dict({"confirm_end_turn": 1})
	check(not settings.confirm_end_turn, "only true turns it on")


func test_every_setting_goes_back_to_its_default() -> void:
	var settings := Settings.new()
	var usual := settings.to_dict()
	settings.ui_scale = 1.5
	settings.palette = "protanopia"
	settings.text_size = 21
	settings.high_contrast = true
	settings.show_hints = false
	settings.confirm_end_turn = true
	settings.bind("wait", KEY_Q)
	settings.reset_all()
	equal(settings.to_dict(), usual, "all as they were")
