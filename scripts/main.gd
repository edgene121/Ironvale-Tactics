extends Control
## Loads the game data and swaps between screens as they ask.

const BattleScreen := preload("res://scripts/ui/battle_screen.gd")
const CampScreen := preload("res://scripts/ui/camp_screen.gd")
const CampaignScreen := preload("res://scripts/ui/campaign_screen.gd")
const CodexScreen := preload("res://scripts/ui/codex_screen.gd")
const CompanyScreen := preload("res://scripts/ui/company_screen.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const HallScreen := preload("res://scripts/ui/hall_screen.gd")
const MapEditorScreen := preload("res://scripts/ui/map_editor_screen.gd")
const ReplayScreen := preload("res://scripts/ui/replay_screen.gd")
const ResultScreen := preload("res://scripts/ui/result_screen.gd")
const SaveGame := preload("res://scripts/campaign/save_game.gd")
const SavesScreen := preload("res://scripts/ui/saves_screen.gd")
const Screen := preload("res://scripts/ui/screen.gd")
const Session := preload("res://scripts/campaign/session.gd")
const SettingsScreen := preload("res://scripts/ui/settings_screen.gd")
const ShopScreen := preload("res://scripts/ui/shop_screen.gd")
const SkirmishScreen := preload("res://scripts/ui/skirmish_screen.gd")
const TitleScreen := preload("res://scripts/ui/title_screen.gd")
const UiKit := preload("res://scripts/ui/ui_kit.gd")
const WarTableScreen := preload("res://scripts/ui/war_table_screen.gd")

## Tests point this elsewhere before the node enters the tree.
var save_directory := SaveGame.DEFAULT_DIRECTORY
var session: Session
var screen: Screen


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var background := ColorRect.new()
	background.color = UiKit.BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var data := GameData.new()
	if not data.load_directory():
		_report_broken_data(data.errors)
		return
	session = Session.new(data, save_directory)
	apply_settings()
	show_screen("title")


## Sizes the whole interface and its text by the player's choices.
func apply_settings() -> void:
	get_tree().root.content_scale_factor = session.settings.ui_scale
	theme = UiKit.theme(session.settings.text_size, session.settings.high_contrast)


func show_screen(destination: String, payload: Variant = null) -> void:
	var next: Screen
	match destination:
		"title":
			next = TitleScreen.new(session)
		"campaign":
			next = CampaignScreen.new(session)
		"company":
			next = CompanyScreen.new(session)
		"shop":
			next = ShopScreen.new(session)
		"camp":
			next = CampScreen.new(session)
		"battle":
			next = BattleScreen.new(session, payload)
		"result":
			next = ResultScreen.new(session, payload)
		"replay":
			next = ReplayScreen.new(session, payload)
		"skirmish":
			next = SkirmishScreen.new(session, payload)
		"editor":
			next = MapEditorScreen.new(session, payload)
		"hall":
			next = HallScreen.new(session, payload)
		"codex":
			next = CodexScreen.new(session, payload)
		"saves":
			next = SavesScreen.new(session, payload)
		"war_table":
			next = WarTableScreen.new(session)
		"settings":
			next = SettingsScreen.new(session, payload)
		"quit":
			get_tree().quit()
			return
		_:
			push_error("Unknown screen '%s'" % destination)
			return
	if screen != null:
		# The old screen may be the one asking, so it is freed a little later.
		remove_child(screen)
		screen.queue_free()
	screen = next
	screen.navigate.connect(show_screen)
	if screen.has_signal("settings_changed"):
		screen.settings_changed.connect(apply_settings)
	add_child(screen)


func _report_broken_data(errors: Array[String]) -> void:
	var report := "The game data could not be loaded:\n" + "\n".join(errors)
	push_error(report)
	var content := UiKit.page(self)
	content.add_child(UiKit.scrolling(UiKit.paragraph(report, UiKit.BAD)))
