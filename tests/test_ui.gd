extends "res://tests/case.gd"
## Drives the real main scene: buttons are pressed and, for the board, mouse and
## key events are pushed through the viewport.

const BattleScreen := preload("res://scripts/ui/battle_screen.gd")
const CampScreen := preload("res://scripts/ui/camp_screen.gd")
const CampaignScreen := preload("res://scripts/ui/campaign_screen.gd")
const CodexScreen := preload("res://scripts/ui/codex_screen.gd")
const CompanyScreen := preload("res://scripts/ui/company_screen.gd")
const FlowChart := preload("res://scripts/ui/flow_chart.gd")
const ReplayScreen := preload("res://scripts/ui/replay_screen.gd")
const ResultScreen := preload("res://scripts/ui/result_screen.gd")
const SettingsScreen := preload("res://scripts/ui/settings_screen.gd")
const SavesScreen := preload("res://scripts/ui/saves_screen.gd")
const ShopScreen := preload("res://scripts/ui/shop_screen.gd")
const SkirmishScreen := preload("res://scripts/ui/skirmish_screen.gd")
const TalkDialog := preload("res://scripts/ui/talk_dialog.gd")
const TitleScreen := preload("res://scripts/ui/title_screen.gd")
const WarTableScreen := preload("res://scripts/ui/war_table_screen.gd")
const Unit := preload("res://scripts/unit.gd")

## Kept apart from real saves, and removed after every test.
const DIRECTORY := "user://test_ui_saves"

var main: Control
## Set to look at the words spoken when a battle opens; otherwise they are
## waved away, as most tests are about something else.
var keep_talk := false


func clean_up() -> void:
	if main != null:
		main.free()
		main = null
	tree.root.content_scale_factor = 1.0
	for folder in [DIRECTORY.path_join("maps"), DIRECTORY]:
		if DirAccess.dir_exists_absolute(folder):
			for file in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file))
			DirAccess.remove_absolute(folder)


func launch() -> void:
	main = load("res://main.tscn").instantiate()
	main.save_directory = DIRECTORY
	tree.root.add_child(main)
	await settle()


## Lets containers lay themselves out and queued frees happen.
func settle() -> void:
	for frame in 3:
		await tree.process_frame


func buttons(node: Node, found: Array[Button] = []) -> Array[Button]:
	if node is Button:
		found.append(node)
	for child in node.get_children():
		buttons(child, found)
	return found


## Presses the first enabled button whose text starts with `text`. An open dialog
## hides everything behind it.
func press(text: String) -> bool:
	var scope: Node = main.screen.modal if main.screen.modal != null else main.screen
	for button in buttons(scope):
		if button.text.begins_with(text) and not button.disabled:
			button.pressed.emit()
			await settle()
			if not keep_talk and main.screen.modal is TalkDialog:
				main.screen.close_dialog()
				await settle()
			return true
	check(false, "no enabled button '%s'" % text)
	return false


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	tree.root.push_input(event, true)
	await settle()


func mouse(cell: Vector2i, which := MOUSE_BUTTON_LEFT) -> void:
	var board: Control = main.screen.board
	var event := InputEventMouseButton.new()
	event.button_index = which
	event.pressed = true
	event.position = board.get_global_transform() * board.cell_rect(cell).get_center()
	tree.root.push_input(event, true)
	await settle()


## Runs the enemy turn without waiting for the timer.
func play_enemy_turn() -> void:
	var screen: BattleScreen = main.screen
	screen.enemy_timer.stop()
	var steps := 0
	while screen.phase == BattleScreen.Phase.ENEMY and steps < 100:
		screen.advance_enemy()
		screen.enemy_timer.stop()
		steps += 1


## Starts a campaign from the title at the difficulty whose button is `mode`.
func new_campaign(mode := "Normal") -> void:
	await press("New campaign")
	await press(mode)


func start_battle() -> BattleScreen:
	await launch()
	await new_campaign()
	await press("Begin mission")
	return main.screen


func test_menus_lead_through_the_camp() -> void:
	await launch()
	check(main.screen is TitleScreen, "opens on the title")
	await press("How to play")
	check(main.screen.modal != null, "help is shown")
	await key(KEY_ESCAPE)
	check(main.screen.modal == null, "escape closes it")
	await new_campaign()
	check(main.screen is CampaignScreen, "camp")
	await press("Company and equipment")
	check(main.screen is CompanyScreen, "company")
	var campaign: Variant = main.session.campaign
	var data: Variant = main.session.data
	campaign.inventory.add(data.items["steel_sword"])
	main.screen.refresh()
	await press("Equip")
	equal(campaign.roster[0].weapon().id, "steel_sword", "equipped through the screen")
	await press("Best kit")
	check(main.screen.modal != null, "nothing better in the stores, and it says so")
	await press("Close")
	await press("Remove")
	check(not campaign.roster[0].equipment.has("armor"), "armour removed")
	main.screen.select(1)
	await settle()
	await press("Back")
	await press("Armoury")
	check(main.screen is ShopScreen, "armoury")
	var gold: int = campaign.gold
	await press("Buy")
	check(campaign.gold < gold, "gold spent")
	await press("Sell")
	await press("Back")
	await press("Main menu")
	check(main.screen is TitleScreen, "back to the title")
	await press("Continue")
	check(main.screen is CampaignScreen, "continue returns to camp")
	equal(main.session.campaign.roster[0].weapon().id, "steel_sword", "changes were autosaved")


func test_mouse_and_keys_command_a_hero() -> void:
	var screen: BattleScreen = await start_battle()
	var hero := screen.battle.units[0]
	var start := hero.cell
	await mouse(start)
	check(screen.selected == hero, "a click selects")
	var goal := Vector2i(2, 2)
	await mouse(goal)
	equal(hero.cell, goal, "a click moves")
	await mouse(goal, MOUSE_BUTTON_RIGHT)
	equal(hero.cell, start, "right click takes the move back")
	await key(KEY_2)
	check(screen.aiming != null and screen.aiming.id == "shield_wall", "number keys pick skills")
	await key(KEY_2)
	check(hero.condition_of("guard") != null and hero.has_acted, "repeating a self skill uses it")
	await key(KEY_TAB)
	check(screen.selected != null and screen.selected != hero, "tab finds the next hero")
	var second := screen.selected
	await key(KEY_W)
	check(second.has_acted, "wait")
	await key(KEY_SPACE)
	equal(screen.phase, BattleScreen.Phase.ENEMY, "space ends the turn")
	await mouse(start)
	check(screen.selected == null, "no commands during the enemy turn")
	play_enemy_turn()
	equal(screen.phase, BattleScreen.Phase.PLAYER, "control returns")
	equal(screen.battle.turn, 2, "next turn")


func test_the_enemy_turn_advances_by_itself() -> void:
	var screen: BattleScreen = await start_battle()
	screen.enemy_timer.wait_time = 0.01
	screen.end_turn()
	var waited := 0
	while screen.phase == BattleScreen.Phase.ENEMY and waited < 300:
		await tree.create_timer(0.02).timeout
		waited += 1
	equal(screen.phase, BattleScreen.Phase.PLAYER, "the timer plays the enemy side")


func test_saving_and_loading_from_the_pause_menu() -> void:
	var screen: BattleScreen = await start_battle()
	var cell := Vector2i(2, 2)
	screen.click(screen.battle.units[0].cell)
	screen.click(cell)
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(screen.modal != null, "escape backs out and then opens the menu")
	equal(screen.battle.units[0].cell, Vector2i(0, 2), "the move was undone on the way")
	await press("Resume")
	screen.click(screen.battle.units[0].cell)
	screen.click(cell)
	await press("Menu")
	await press("Save game")
	await press("Save")
	check(main.session.saves.exists("1"), "slot one written")
	await press("Close")
	screen.battle.units[0].hp = 1
	await press("Menu")
	await press("Load game")
	main.screen.modal.loaded.emit("1")
	await settle()
	var restored: BattleScreen = main.screen
	check(restored != screen, "a fresh battle screen")
	equal(restored.battle.units[0].cell, cell, "position restored")
	equal(restored.battle.units[0].hp, restored.battle.units[0].max_hp, "health restored")


func test_overwriting_and_deleting_saves_ask_twice() -> void:
	await launch()
	await new_campaign()
	await press("Save game")
	await press("Save")
	main.session.campaign.gold = 999
	await press("Overwrite")
	equal(main.session.saves.read("1").campaign.gold, 150, "one press changes nothing")
	await press("Confirm overwrite")
	equal(main.session.saves.read("1").campaign.gold, 999, "the second overwrites")
	await press("Delete")
	check(main.session.saves.exists("1"), "still there")
	await press("Confirm delete")
	check(not main.session.saves.exists("1"), "gone")


func test_victory_leads_to_the_next_mission() -> void:
	var screen: BattleScreen = await start_battle()
	var hero := screen.battle.units[0]
	var enemies := screen.battle.living(Unit.Team.ENEMY)
	for foe in enemies.slice(1):
		foe.hp = 0
	enemies[0].cell = hero.cell + Vector2i.RIGHT
	enemies[0].hp = 1
	await mouse(hero.cell)
	await mouse(enemies[0].cell)
	equal(screen.phase, BattleScreen.Phase.DONE, "battle won")
	equal(main.session.campaign.progress, 1, "the victory is settled immediately")
	equal(main.session.saves.read("auto").campaign.progress, 1, "and autosaved")
	await key(KEY_R)
	check(screen.modal == null, "a decided battle cannot be restarted")
	await press("Continue")
	check(main.screen is ResultScreen, "results")
	await press("Continue")
	equal(main.session.campaign.progress, 1, "campaign advanced")
	equal(main.session.campaign.roster.size(), 4, "the cleric joined")
	await press("Begin mission")
	equal((main.screen as BattleScreen).battle.mission_id, "marsh", "second map")



func test_the_report_and_replay_of_a_won_battle() -> void:
	var screen: BattleScreen = await start_battle()
	var hero := screen.battle.units[0]
	var enemies := screen.battle.living(Unit.Team.ENEMY)
	for foe in enemies.slice(1):
		foe.hp = 0
	enemies[0].cell = hero.cell + Vector2i.RIGHT
	enemies[0].hp = 1
	await key(KEY_ESCAPE)
	await press("Turn log")
	check(labels(screen.modal).contains("Aldric: Raiders on the far bank"), "the opening words are logged")
	await press("Close")
	await mouse(hero.cell)
	await mouse(enemies[0].cell)
	await press("Continue")
	var text := labels(main.screen)
	check(text.contains("Battle report"), "a report")
	check(text.contains("Most valuable: Aldric: 1 damage, 1 kill"), "the knight did it")
	var charts: Array = main.screen.find_children("*", "Control", true, false).filter(func(node: Node) -> bool:
		return node.get_script() == FlowChart
	)
	check(charts.size() == 1 and charts[0].rounds[0].x == 1, "the flow of the battle, round by round")
	await press("Watch replay")
	check(main.screen is ReplayScreen, "the replay")
	var replay: Variant = main.screen.replay
	check(not replay.battle.is_over(), "from before the blow")
	await press("Step")
	check(replay.battle.is_over(), "the blow lands again")
	check(labels(main.screen).contains("Aldric hits"), "and is logged")
	await press("Restart")
	equal(main.screen.replay.next, 0, "back to the start")
	await press("Back")
	check(main.screen is ResultScreen, "back to the results")

func test_defeat_offers_another_try() -> void:
	var screen: BattleScreen = await start_battle()
	for hero in screen.battle.living(Unit.Team.PLAYER):
		hero.hp = 0
	screen.end_turn()
	await settle()
	await press("Continue")
	await press("Try again")
	check(main.screen is BattleScreen and main.screen != screen, "the mission restarts")
	equal((main.screen as BattleScreen).battle.living(Unit.Team.PLAYER).size(), 3, "everyone is back")


func test_every_mission_can_be_shown_and_inspected() -> void:
	await launch()
	await new_campaign()
	var campaign: Variant = main.session.campaign
	var steps: Array = main.session.data.route.steps
	var path: Array[String] = []
	for i in steps.size():
		campaign.progress = i
		campaign.taken.assign(path)
		main.show_screen("campaign")
		await settle()
		if campaign.needs_choice():
			await press("Take this road")
			equal(campaign.taken.size(), i + 1, "step %d: the choice is made" % i)
		await press("Begin mission")
		var screen: BattleScreen = main.screen
		path.append(screen.battle.mission_id)
		screen.select_next()
		for unit in screen.battle.units:
			screen.board._set_hover(unit.cell)
		await settle()
		var board := screen.board
		var far := Vector2i(screen.battle.grid.width - 1, screen.battle.grid.height - 1)
		check(board.get_rect().size.x >= board.tile_size() * screen.battle.grid.width, "map %d fits across" % i)
		equal(board.cell_at(board.cell_rect(far).get_center()), far, "map %d maps points to cells" % i)
		check(screen.panel.unit_card.text != "", "map %d describes units" % i)
	campaign.progress = steps.size()
	main.show_screen("campaign")
	await settle()
	check(buttons(main.screen).any(
		func(button: Button) -> bool: return button.text == "Begin mission" and button.disabled
	), "nothing left to fight")


func test_a_skirmish_from_the_title_uses_a_stand_in_company() -> void:
	await launch()
	await press("Skirmish")
	check(main.screen is SkirmishScreen, "setup screen")
	var setup: SkirmishScreen = main.screen
	setup.seed_edit.text = "1234"
	setup.seed_edit.text_changed.emit("1234")
	await settle()
	var rows: PackedStringArray = setup.plan.layout.rows
	await press("Hard")
	equal(setup.plan.difficulty.id, "hard", "difficulty chosen")
	equal(setup.plan.layout.rows, rows, "the map does not change with difficulty")
	check(setup.plan.practice, "no campaign is open")
	await press("Fight")
	check(main.screen is BattleScreen, "battle")
	var screen: BattleScreen = main.screen
	check(screen._headline.text.begins_with("Skirmish 1234"), "named after the seed")
	for foe in screen.battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	screen.battle.waves.clear()
	screen.end_turn()
	await settle()
	check(not main.session.saves.exists("auto"), "a practice skirmish writes no save")
	await press("Continue")
	check(main.screen is ResultScreen, "results")
	await press("Fight again")
	check(main.screen is BattleScreen, "the same skirmish again")
	equal((main.screen as BattleScreen).battle.grid.width, rows[0].length(), "on the same ground")


func test_a_skirmish_from_camp_rewards_the_company() -> void:
	await launch()
	await new_campaign()
	await press("Skirmish")
	var setup: SkirmishScreen = main.screen
	check(not setup.plan.practice, "the company fights")
	var gold: int = main.session.campaign.gold
	await press("Fight")
	var screen: BattleScreen = main.screen
	screen.open_menu()
	check(buttons(screen.modal).any(
		func(button: Button) -> bool: return button.text == "Save game" and button.disabled
	), "skirmishes cannot be saved")
	screen.close_dialog()
	for foe in screen.battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	screen.battle.waves.clear()
	screen.end_turn()
	await settle()
	check(main.session.campaign.gold > gold, "paid")
	equal(main.session.campaign.progress, 0, "the campaign waits")
	equal(main.session.saves.read("auto").campaign.gold, main.session.campaign.gold, "and autosaved")
	await press("Continue")
	await press("Back to camp")
	check(main.screen is CampaignScreen, "back in camp")


func test_promotion_through_the_company_screen() -> void:
	await launch()
	await new_campaign()
	var campaign: Variant = main.session.campaign
	campaign.roster[0].level = 6
	await press("Company and equipment")
	await press("Become Paladin")
	check(main.screen.modal != null, "asks first")
	await press("Promote")
	equal(campaign.roster[0].class_def.id, "paladin", "promoted")
	equal(campaign.roster[0].weapon().id, "blessed_blade", "with the oath blade")
	check(campaign.inventory.count(main.session.data.items["iron_sword"]) == 1, "old sword stored")
	await press("Close")
	equal(main.session.saves.read("auto").campaign.roster[0].class_def.id, "paladin", "autosaved")


func test_bond_talks_are_heard_in_camp() -> void:
	await launch()
	await new_campaign()
	var campaign: Variant = main.session.campaign
	campaign.bonds.add("Aldric", "Brenna", 25)
	main.show_screen("campaign")
	await settle()
	await press("Bonds (1 new)")
	await press("Talk")
	var text := labels(main.screen.modal)
	check(text.contains("Aldric\nStay at my shoulder, Brenna."), "the knight opens, beside his portrait")
	await press("Continue")
	check(labels(main.screen.modal).contains("Brenna\n"), "the archer replies")
	await press("Continue")
	await press("Back to the list")
	await press("Close")
	await settle()
	check(buttons(main.screen).any(func(button: Button) -> bool: return button.text == "Bonds"), "nothing new")



func test_the_base_camp_forges_trains_and_hires() -> void:
	await launch()
	await new_campaign()
	var campaign: Variant = main.session.campaign
	var items: Dictionary = main.session.data.items
	campaign.progress = 1
	campaign.taken.append("ford")
	campaign.gold = 1000
	campaign.inventory.add(items["iron_ore"], 2)
	campaign.roster[0].level = 4
	main.show_screen("campaign")
	await settle()
	await press("Base camp")
	check(main.screen is CampScreen, "camp")
	await press("Aldric's")
	equal(campaign.roster[0].weapon().id, "steel_sword", "the knight's sword reworked")
	await press("Close")
	await press("Train")
	check(not campaign.trained.is_empty(), "somebody trained")
	await press("Hire")
	equal(campaign.roster[-1].name, "Hask", "the sellsword joins")
	await press("Close")
	await press("Back")
	await press("Company and equipment")
	main.screen.select(campaign.roster.size() - 1)
	await settle()
	await press("Up")
	equal(campaign.roster[-2].name, "Hask", "moved up the line")
	equal(main.session.saves.read("auto").campaign.hired, ["Hask"] as Array[String], "autosaved")

## Every label's text under `node`, one per line.
func labels(node: Node) -> String:
	var found: Array[String] = []
	if node is Label:
		found.append(node.text)
	for child in node.get_children():
		found.append(labels(child))
	return "\n".join(found)


func test_an_ironman_campaign_cannot_be_saved_or_retried() -> void:
	await launch()
	await new_campaign("Ironman")
	check(main.session.campaign.is_ironman(), "ironman chosen from the title")
	await press("Begin mission")
	var screen: BattleScreen = main.screen
	screen.click(screen.battle.units[0].cell)
	screen.wait_selected()
	check(not screen.can_rewind(), "a turn cannot be taken back")
	await press("Menu")
	for text in ["Save game", "Load game", "Rewind turn", "Restart mission"]:
		var found := buttons(screen.modal).filter(func(button: Button) -> bool: return button.text == text)
		check(found.size() == 1 and found[0].disabled, "%s is shut" % text)
	await press("Resume")
	for hero in screen.battle.living(Unit.Team.PLAYER):
		hero.hp = 0
	screen.end_turn()
	await settle()
	await press("Continue")
	var text := labels(main.screen)
	check(text.contains("The campaign is over."), "the company is gone")
	check(buttons(main.screen).all(func(button: Button) -> bool: return button.text != "Try again"), "no second try")
	check(not main.session.saves.exists("auto"), "nothing to continue")
	await press("Main menu")
	check(main.screen is TitleScreen and main.session.campaign == null, "back to the title")


## Leaving an ironman battle and continuing keeps what happened, losses included.
func test_leaving_an_ironman_battle_keeps_its_losses() -> void:
	await launch()
	await new_campaign("Ironman")
	await press("Begin mission")
	var screen: BattleScreen = main.screen
	var heroes := screen.battle.living(Unit.Team.PLAYER)
	var fallen := screen.battle.units.find(heroes[1])
	var waited := screen.battle.units.find(heroes[0])
	heroes[1].hp = 0
	screen.select(heroes[0])
	await key(KEY_W)
	await press("Menu")
	await press("Main menu")
	check(labels(main.screen.modal).contains("kept exactly as it stands"), "the warning says so")
	await press("Leave")
	await press("Continue")
	check(main.screen is BattleScreen, "back in the battle")
	var resumed: BattleScreen = main.screen
	check(not resumed.battle.units[fallen].is_alive(), "the fallen hero stays fallen")
	check(resumed.battle.units[waited].has_acted, "the order stands")


## The first mission opens with a few words, which hold the battle until read.
func test_a_battle_opens_with_scripted_words() -> void:
	keep_talk = true
	await launch()
	await new_campaign()
	await press("Begin mission")
	var screen: BattleScreen = main.screen
	check(screen.modal is TalkDialog, "the talk is shown")
	check(labels(screen.modal).contains("Aldric"), "with its speaker")
	await key(KEY_ENTER)
	check(screen.modal is TalkDialog, "a second line follows")
	check(labels(screen.modal).contains("Brenna"), "spoken by another")
	await key(KEY_ENTER)
	check(screen.modal == null, "closed after the last line")
	await key(KEY_ENTER)
	check(screen.battle.record.lines.size() >= 2, "the words are in the turn log")


func test_a_hero_works_an_object_with_the_e_key() -> void:
	var screen: BattleScreen = await start_battle()
	var hero := screen.battle.units[0]
	var chest := BattleScreen.Battle.MapObject.new()
	chest.kind = "chest"
	chest.gold = 30
	chest.cell = hero.cell
	screen.battle.objects.append(chest)
	await mouse(hero.cell)
	check(screen.selected == hero, "selected")
	check(screen._commands().any(func(command: Variant) -> bool: return command.text == "E  Open the chest"), "the command is offered")
	await key(KEY_E)
	check(chest.opened, "E opens the chest underfoot")
	equal(screen.battle.found_gold, 30, "its gold is found")
	check(hero.has_acted, "at the cost of the action")


func test_a_finished_campaign_shows_its_ending_and_closed_roads() -> void:
	await launch()
	await new_campaign()
	var campaign: Variant = main.session.campaign
	campaign.progress = 13
	campaign.taken.assign(["ford", "marsh", "watchtower", "pass", "keep", "crossroads", "bridge", "abbey", "woods", "stair", "spire", "harbor", "pyre"])
	campaign.bonds.restore("Aldric", "Brenna", 50, 0)
	campaign.bonds.restore("Brenna", "Corin", 50, 0)
	main.show_screen("campaign")
	await settle()
	check(buttons(main.screen).filter(func(button: Button) -> bool: return button.text == "Take this road").size() == 2, "both roads open")
	campaign.bonds.restore("Brenna", "Corin", 0, 0)
	main.show_screen("campaign")
	await settle()
	check(labels(main.screen).contains("The Sealed Vault is closed to the company. Needs: 2 pairs at bond rank B or better"), "a closed road says why")
	campaign.taken.append("causeway")
	campaign.taken.append("throne")
	campaign.progress = 15
	campaign.ending_id = "ashes"
	main.show_screen("campaign")
	await settle()
	check(labels(main.screen).contains("Ashes and Iron"), "the ending is named")
	check(labels(main.screen).contains("Aldric, level"), "with an epilogue for each hero")


func test_talents_are_learned_in_the_company_screen_and_unlearned_at_camp() -> void:
	await launch()
	await new_campaign()
	var campaign: Variant = main.session.campaign
	var hero: Variant = campaign.roster[0]
	hero.level = 6
	campaign.promote(hero, main.session.data.classes["paladin"])
	hero.talent_points = 2
	campaign.gold = 500
	await press("Company and equipment")
	await press("Talents (2 to spend)")
	check(main.screen.modal != null, "the tree opens")
	check(labels(main.screen.modal).contains("Tier 3"), "in tiers")
	await press("Learn (1)")
	equal(hero.talents.size(), 1, "a talent is learned")
	equal(main.session.saves.read("auto").campaign.roster[0].talents.size(), 1, "and saved at once")
	await press("Close")
	await press("Back")
	await press("Base camp")
	await press("Unlearn")
	check(hero.talents.is_empty(), "unlearned at camp")
	equal(hero.talent_points, 2, "with the point back")
	equal(campaign.gold, 400, "for the price")


func test_a_written_bond_talk_offers_choices_and_interludes_wait_in_camp() -> void:
	await launch()
	await new_campaign()
	var campaign: Variant = main.session.campaign
	campaign.bonds.restore("Aldric", "Brenna", 50, 1)
	main.show_screen("campaign")
	await settle()
	await press("Bonds (1 new)")
	await press("Talk")
	check(labels(main.screen.modal).contains("Old debts"), "the talk written for them")
	await press("Continue")
	await press("1. Tell her it was not her fault either.")
	await press("Continue")
	check(labels(main.screen.modal).contains("grow closer"), "it ends")
	equal(campaign.bonds.pair("Aldric", "Brenna").points, 56, "the kind answer brings them closer")
	equal(campaign.talks.get("aldric_brenna_b"), [0], "the choice is kept")
	await press("Close")
	campaign.progress = 5
	campaign.taken.assign(["ford", "marsh", "watchtower", "pass", "keep"])
	main.show_screen("campaign")
	await settle()
	await press("Camp talk (1)")
	check(main.screen.modal != null and labels(main.screen.modal).contains("After the keep"), "the interlude opens")
	await press("Continue")
	await press("1. Bury them with honour.")
	await press("Continue")
	check(campaign.flags().has("honoured_dead"), "the choice sets its flag")
	equal(main.session.saves.read("auto").campaign.talks.get("interlude_keep"), [0], "and is saved")
	check(buttons(main.screen).any(func(button: Button) -> bool: return button.text == "Camp talk" and button.disabled), "nothing left to hear")


func test_a_map_is_drawn_saved_and_fought_on() -> void:
	await launch()
	await press("Skirmish")
	await press("Map editor")
	var editor: Variant = main.screen
	check(labels(editor).contains("Mark where the heroes start."), "a blank map is not ready")
	await press("Heroes start")
	for y in range(2, 6):
		await mouse(Vector2i(0, y))
	await press("Foes start")
	for y in range(2, 6):
		await mouse(Vector2i(11, y))
	await press("Wall")
	await mouse(Vector2i(6, 0))
	equal(editor.map.terrain_at(Vector2i(6, 0)), "#", "the wall is painted")
	await press("Chest")
	await mouse(Vector2i(5, 4))
	equal(editor.map.objects.size(), 1, "the chest is placed")
	editor.name_edit.text = "Test field"
	editor.name_edit.text_changed.emit("Test field")
	check(labels(editor).contains("Yes. Every starting cell can be reached on foot."), "now it is ready")
	await press("Save")
	check(main.session.maps.maps().size() == 1, "saved")
	await press("Close")
	await press("Copy as text")
	var shared: Array = main.screen.modal.body.get_children().filter(func(node: Node) -> bool: return node is TextEdit)
	check(shared.size() == 1 and shared[0].text.begins_with("ironvale-map:"), "shown as a line of text")
	await press("Close")
	check(editor.paste(editor.map.to_text()), "pasting a shared map opens it")
	await press("Back")
	await press("Test field")
	check(main.screen.plan.custom != null and main.screen.plan.custom.name == "Test field", "the skirmish uses the drawn map")
	await press("Fight")
	check(main.screen is BattleScreen, "and it can be fought")
	equal(main.screen.battle.objects.size(), 1, "with its chest")


func test_the_hall_of_heroes_shows_deeds_and_achievements() -> void:
	await launch()
	await press("Hall of heroes")
	check(labels(main.screen).contains("Their deeds will be recorded here"), "an empty hall without a campaign")
	await press("Back")
	await new_campaign()
	var campaign: Variant = main.session.campaign
	campaign.hall.restore("Aldric", {"kills": 7, "battles": 3, "victories": 3})
	campaign.hall.restore("Brenna", {"kills": 2, "battles": 3, "victories": 3})
	campaign.progress = 1
	campaign.taken.assign(["ford"])
	main.show_screen("campaign")
	await settle()
	await press("Hall of heroes")
	check(main.screen.modal != null and labels(main.screen.modal).contains("First Victory"), "achievements earned since are announced")
	await press("Close")
	var text := labels(main.screen)
	check(text.contains("Aldric") and text.contains("Foes felled"), "the heroes and their figures")
	check(text.contains("Medals") and text.contains("0 gold of 1 won"), "the medals of the missions won")
	check(text.contains("Foes struck down, ever"), "and the foes felled")
	check(text.contains("Slayer  (7/25)"), "open achievements show how far along they are")
	check(main.session.profile.has("first_blood"), "kept in the profile")
	await press("Back")
	check(main.screen is CampaignScreen, "back to the campaign")


func test_settings_are_chosen_saved_and_used_in_battle() -> void:
	await launch()
	await press("Settings")
	check(main.screen is SettingsScreen, "the settings screen")
	await press("125%")
	equal(tree.root.content_scale_factor, 1.25, "the interface grows at once")
	await press("100%")
	await press("x2")
	await press("18 pt")
	equal(main.theme.default_font_size, 18, "the text grows")
	await press("Off")
	check(main.session.settings.high_contrast, "high contrast on")
	check(main.theme.get_stylebox("panel", "PanelContainer").border_color == Color.WHITE, "bright edges")
	await press("Red-green")
	var settings: Variant = main.session.settings
	equal(settings.palette, "deuteranopia", "palette chosen")
	main.screen.start_rebinding("end_turn")
	await settle()
	check(labels(main.screen).contains("press a key"), "waits for a key")
	await key(KEY_ESCAPE)
	equal(settings.keys["end_turn"], KEY_SPACE, "escape keeps the old key")
	main.screen.start_rebinding("end_turn")
	await key(KEY_5)
	check(main.screen.modal != null, "number keys are refused")
	await press("Close")
	main.screen.start_rebinding("end_turn")
	await key(KEY_N)
	equal(settings.keys["end_turn"], KEY_N, "N ends the turn now")
	check(FileAccess.file_exists(DIRECTORY.path_join("settings.json")), "kept beside the saves")
	await press("Back")
	check(main.screen is TitleScreen, "back to the title")
	await new_campaign()
	await press("Begin mission")
	var screen: BattleScreen = main.screen
	equal(screen.board.team_colors, settings.team_colors(), "the board uses the palette")
	check(screen.board.high_contrast, "and the contrast")
	equal(screen.enemy_timer.wait_time, BattleScreen.ENEMY_STEP_SECONDS / 2.0, "the enemy moves twice as fast")
	await key(KEY_SPACE)
	equal(screen.phase, BattleScreen.Phase.PLAYER, "space no longer ends the turn")
	await key(KEY_N)
	equal(screen.phase, BattleScreen.Phase.ENEMY, "N does")


func test_the_keyboard_cursor_selects_and_moves_a_hero() -> void:
	var screen: BattleScreen = await start_battle()
	var hero := screen.battle.units[0]
	await key(KEY_TAB)
	var chosen := screen.selected
	check(chosen != null, "a hero is selected")
	await key(KEY_RIGHT)
	equal(screen.board.hover, chosen.cell, "the cursor starts on the selected hero")
	await key(KEY_RIGHT)
	var goal := chosen.cell + Vector2i.RIGHT
	equal(screen.board.hover, goal, "the cursor moves")
	await key(KEY_ENTER)
	equal(chosen.cell, goal, "enter stands in for a click")


func test_the_codex_hides_what_has_not_been_met() -> void:
	await launch()
	await press("Codex")
	check(main.screen is CodexScreen, "the codex")
	var text := labels(main.screen)
	check(text.contains("0 of "), "nothing found without a campaign")
	await press("Back")
	await new_campaign()
	await press("Codex")
	text = labels(main.screen)
	check(not text.contains("0 of "), "the company counts as found")
	var shown := buttons(main.screen).map(func(button: Button) -> String: return button.text)
	check(shown.has(CodexScreen.HIDDEN), "missions not yet fought are hidden")
	await press("Classes")
	shown = buttons(main.screen).map(func(button: Button) -> String: return button.text)
	check(shown.has("Knight"), "the company's classes")
	main.session.profile.codex.felled["knight"] = 4
	await press("Knight")
	check(labels(main.screen).contains("Advances to Paladin or Sentinel"), "the knight's page")
	check(labels(main.screen).contains("Struck down so far: 4"), "with the foes of the class felled")
	await press("Ground")
	check(main.screen.category == "terrain" and main.screen.chosen == null, "another category")
	await press("Back")
	check(main.screen is CampaignScreen, "back to the camp")


func test_a_skirmish_record_is_set_and_listed() -> void:
	await launch()
	await new_campaign()
	await press("Skirmish")
	await press("Seed of the day")
	var setup: SkirmishScreen = main.screen
	check(setup.seed_edit.text.begins_with("day-"), "today's seed")
	check(labels(setup).contains("Not won yet"), "no record yet")
	await press("Records")
	check(labels(main.screen.modal).contains("No skirmish has been won yet"), "an empty list")
	await press("Close")
	await press("Fight")
	var screen: BattleScreen = main.screen
	for foe in screen.battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	screen.battle.waves.clear()
	screen.end_turn()
	await settle()
	await press("Continue")
	check(labels(main.screen).contains("A new best for this skirmish"), "announced on the report")
	await press("New skirmish")
	await press("Seed of the day")
	check(labels(main.screen).contains("Best: Won on turn"), "shown with the skirmish")
	await press("Records")
	check(labels(main.screen.modal).contains("Seed day-"), "and in the list")


func test_saves_are_copied_shared_and_deleted_on_the_saves_screen() -> void:
	await launch()
	await new_campaign()
	await press("Main menu")
	await press("Saves")
	check(main.screen is SavesScreen, "the saves screen")
	await press("Copy to 2")
	check(main.session.saves.exists("2"), "the autosave copied to slot 2")
	await press("Copy to 2")
	await press("Confirm copy to 2")
	check(main.session.saves.read("2").errors.is_empty(), "an occupied slot is replaced on the second press")
	var text: String = main.session.saves.export_text("2")
	main.screen.paste_save(text, "3")
	await settle()
	check(main.session.saves.exists("3"), "pasted into slot 3")
	check(not main.screen.paste_save("nonsense", "1"), "noise is refused")
	await settle()
	check(main.screen.modal != null and labels(main.screen.modal).contains("not a shared Ironvale save"), "and says why")
	await press("Close")
	await press("Delete")
	await press("Confirm delete")
	check(not main.session.saves.exists("auto"), "the first save in the list deleted")
	await press("Load")
	check(main.screen is CampaignScreen, "a copy loads")


func test_field_notes_are_given_once_in_battle() -> void:
	var screen: BattleScreen = await start_battle()
	var first: Array[String] = screen.notes.duplicate()
	check(not first.is_empty(), "the first battle has something to say")
	check(screen._notes_bar.visible, "shown above the board")
	await press("Got it")
	check(main.session.profile.hints.seen.has(first[0]), "the note read is remembered")
	equal(screen.notes.size(), first.size() - 1, "and the next is shown")
	await press("No more notes")
	check(not screen._notes_bar.visible, "hidden")
	check(not main.session.settings.show_hints, "and turned off")
	main.show_screen("battle", main.session.campaign.create_battle())
	await settle()
	check(main.screen.notes.is_empty(), "none once they are off")


func test_the_company_is_arranged_before_the_first_order() -> void:
	var screen: BattleScreen = await start_battle()
	var first := screen.battle.units[0]
	var second := screen.battle.units[1]
	var where := second.cell
	check(screen._arrange_button.visible, "offered at the start")
	await press("Arrange company")
	check(screen.deploying, "arranging")
	await mouse(first.cell)
	check(screen.selected == first, "a hero is picked up")
	await mouse(where)
	equal(first.cell, where, "and put down where the other stood")
	await press("Done arranging")
	check(not screen.deploying, "done")
	await mouse(first.cell)
	await key(KEY_W)
	check(not screen._arrange_button.visible, "gone once an order is given")


func test_a_turn_is_rewound_from_the_pause_menu() -> void:
	var screen: BattleScreen = await start_battle()
	var hero := screen.battle.units[0]
	var start := hero.cell
	await mouse(start)
	await key(KEY_W)
	await key(KEY_SPACE)
	play_enemy_turn()
	var standing := hero.cell
	var mark := screen.battle.record.commands.size()
	screen.open_menu()
	check(buttons(screen.modal).any(func(button: Button) -> bool: return button.text == "Rewind turn" and button.disabled),
		"nothing to take back yet")
	screen.close_dialog()
	await mouse(standing)
	await mouse(standing + Vector2i.RIGHT)
	await key(KEY_BACKSPACE)
	var rewound: BattleScreen = main.screen
	check(rewound != screen, "a fresh battle screen")
	equal(rewound.battle.units[0].cell, standing, "the hero is back where the turn began")
	equal(rewound.battle.turn, 2, "on the same turn")
	equal(rewound.battle.record.commands.size(), mark, "with the earlier orders kept")


func test_a_won_mission_is_fought_again_from_the_war_table() -> void:
	var screen: BattleScreen = await start_battle()
	for foe in screen.battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	screen.battle.waves.clear()
	screen.end_turn()
	await settle()
	await press("Continue")
	await press("Continue")
	check(main.screen is CampaignScreen, "back in camp")
	var first: String = main.session.campaign.taken[0]
	await press("War table")
	check(main.screen is WarTableScreen, "the war table")
	check(labels(main.screen).contains(main.session.data.missions[first].name), "the won mission is listed")
	check(labels(main.screen).contains("Medal: Gold"), "with the medal it won")
	await press("Fight again")
	var again: BattleScreen = main.screen
	equal(again.battle.mission_id, "", "a battle apart from the road")
	for foe in again.battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	again.battle.waves.clear()
	again.end_turn()
	await settle()
	await press("Continue")
	check(labels(main.screen).contains("won again!"), "the report says so")
	check(labels(main.screen).contains("Gold medal"), "and judges the battle")
	await press("War table")
	check(main.screen is WarTableScreen, "back to the war table")
	equal(main.session.campaign.progress, 1, "the campaign has not moved on")


func test_the_editor_fills_mirrors_and_undoes() -> void:
	await launch()
	await press("Skirmish")
	await press("Map editor")
	var editor: Variant = main.screen
	await press("Forest")
	await press("Fill: off")
	await mouse(Vector2i(3, 3))
	equal(editor.map.terrain_at(Vector2i(11, 8)), "f", "the whole open field filled")
	await press("Undo")
	equal(editor.map.terrain_at(Vector2i(3, 3)), ".", "taken back")
	var redo := InputEventKey.new()
	redo.keycode = KEY_Y
	redo.ctrl_pressed = true
	redo.pressed = true
	tree.root.push_input(redo, true)
	await settle()
	equal(editor.map.terrain_at(Vector2i(3, 3)), "f", "Ctrl+Y puts it back")
	await press("Fill: on")
	await press("Wall")
	await mouse(Vector2i(1, 1))
	await press("Heroes start")
	await mouse(Vector2i(0, 4))
	await press("Mirror")
	equal(editor.map.terrain_at(Vector2i(10, 1)), "#", "the wall mirrored")
	check(editor.map.enemy_zone.has(Vector2i(11, 4)), "and the starting cells")


func test_ending_a_turn_early_can_ask_first() -> void:
	var screen: BattleScreen = await start_battle()
	await key(KEY_SPACE)
	equal(screen.phase, BattleScreen.Phase.ENEMY, "by default the turn simply ends")
	play_enemy_turn()
	main.session.settings.confirm_end_turn = true
	await key(KEY_SPACE)
	check(screen.modal != null and labels(screen.modal).contains("not acted yet"), "now it asks first")
	equal(screen.phase, BattleScreen.Phase.PLAYER, "and waits")
	await press("End turn")
	equal(screen.phase, BattleScreen.Phase.ENEMY, "ended once confirmed")


func test_foresight_is_offered_on_story() -> void:
	var screen: BattleScreen = await start_battle()
	check(not screen.can_foresee(), "not on Normal")
	await key(KEY_F)
	check(screen.modal == null, "the key does nothing there")
	clean_up()
	await launch()
	await new_campaign("Story")
	await press("Begin mission")
	var story: BattleScreen = main.screen
	check(story.can_foresee(), "offered on Story")
	await press("Foresight")
	check(story.modal != null and labels(story.modal).contains(":"), "the enemy's turn is told")
	await press("Close")
	equal(story.phase, BattleScreen.Phase.PLAYER, "and the heroes' turn goes on")


func test_every_threat_can_be_shown_and_replays_change_speed() -> void:
	var screen: BattleScreen = await start_battle()
	await key(KEY_T)
	check(screen.show_threat, "threats shown")
	var boxed: Array = screen.board.marks.get("danger", [])
	check(not boxed.is_empty(), "the cells foes could strike are boxed")
	equal(boxed.size(), screen._standable(screen.threatened_cells()).size(), "every one of them")
	await key(KEY_T)
	check(not screen.board.marks.has("danger"), "and hidden again")
	var hero := screen.battle.units[0]
	var enemies := screen.battle.living(Unit.Team.ENEMY)
	for foe in enemies.slice(1):
		foe.hp = 0
	enemies[0].cell = hero.cell + Vector2i.RIGHT
	enemies[0].hp = 1
	await mouse(hero.cell)
	await mouse(enemies[0].cell)
	await press("Continue")
	await press("Watch replay")
	var replay: ReplayScreen = main.screen
	await press("x4")
	equal(replay.speed, 4.0, "four times as fast")
	check(is_equal_approx(replay.play_timer.wait_time, ReplayScreen.PLAY_SECONDS / 4.0), "the timer follows")


func test_foes_are_listed_and_a_battle_can_be_given_up() -> void:
	var screen: BattleScreen = await start_battle()
	await press("Menu")
	await press("Foes in sight")
	var text := labels(screen.modal)
	check(text.contains("HP") and text.contains("can reach"), "each foe in sight with its health and reach")
	await press("Close")
	await press("Menu")
	await press("Withdraw")
	check(labels(screen.modal).contains("The battle is lost"), "asks first")
	await press("Withdraw")
	equal(screen.phase, BattleScreen.Phase.DONE, "the battle is over")
	equal(screen.battle.winner(), Unit.Team.ENEMY, "and lost")
	await press("Continue")
	check(buttons(main.screen).any(func(button: Button) -> bool: return button.text == "Try again"), "it can be fought again")
