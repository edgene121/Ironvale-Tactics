extends "res://scripts/ui/screen.gd"
## Turns mouse and keyboard input into battle commands and paces the enemy turn.

const Actions := preload("res://scripts/actions.gd")
const Battle := preload("res://scripts/battle.gd")
const BattlePanel := preload("res://scripts/ui/battle_panel.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Describe := preload("res://scripts/ui/describe.gd")
const Hints := preload("res://scripts/campaign/hints.gd")
const Replay := preload("res://scripts/replay.gd")
const Settings := preload("res://scripts/settings.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")
const HelpDialog := preload("res://scripts/ui/help_dialog.gd")
const TalkDialog := preload("res://scripts/ui/talk_dialog.gd")
const ThreatMap := preload("res://scripts/ai/threat_map.gd")
const TurnLogDialog := preload("res://scripts/ui/turn_log_dialog.gd")
const Field := preload("res://scripts/field.gd")
const Unit := preload("res://scripts/unit.gd")

enum Phase { PLAYER, ENEMY, DONE }

const ENEMY_STEP_SECONDS := 0.55
const FLOAT_COLORS := {
	"damage": Color("ff8578"), "heal": Color("8df09b"), "sp": Color("8cc8ff"),
	"status": Color("f0d27a"), "level": Color("ffe066"), "bond": Color("f2a6d8"),
}

var battle: Battle
var board: BoardView
var panel: BattlePanel
var phase := Phase.PLAYER
## The hero taking orders.
var selected: Unit
## The action waiting for a target, or null.
var aiming: Defs.ActionDef
var enemy_timer: Timer
## Set once the battle is decided.
var _report: Campaign.Report
var _headline: Label
var _end_turn_button: Button
## Field notes still to be read in this battle, and where they are shown.
var notes: Array[String] = []
var _notes_bar: HBoxContainer
var _note: Label
## Set while the company is being arranged on its starting cells.
var deploying := false
var _arrange_button: Button
## Orders given before the heroes' current turn began, which a rewind keeps.
var turn_mark := 0
## Boxes every cell a foe in sight could strike next turn.
var show_threat := false


func _init(game_session: Session, shown: Battle) -> void:
	super(game_session)
	battle = shown


func _ready() -> void:
	var content := UiKit.page(self, 10)
	var bar := UiKit.row(16)
	_headline = UiKit.label("", UiKit.ACCENT)
	_headline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_headline.clip_text = true
	var keys := session.settings.keys
	_end_turn_button = UiKit.button("End turn (%s)" % Settings.key_name(keys["end_turn"]), ask_end_turn)
	_arrange_button = UiKit.button("Arrange company", toggle_deploying, "Swap heroes between the starting cells before the first order")
	var threat := UiKit.button("Threat (%s)" % Settings.key_name(keys["threat"]), toggle_threat, "Box every cell a foe in sight could strike")
	var foresight := UiKit.button("Foresight", foresee, "What the enemy would do if the turn ended now")
	foresight.visible = can_foresee()
	UiKit.add_all(bar, [_headline, _arrange_button, threat, foresight, _end_turn_button, UiKit.button("Menu (%s)" % Settings.key_name(keys["back"]), open_menu)])
	_notes_bar = UiKit.row(10)
	_note = UiKit.paragraph("", UiKit.ACCENT, UiKit.SMALL_SIZE)
	UiKit.add_all(_notes_bar, [_note, UiKit.button("Got it", next_note), UiKit.button("No more notes", stop_notes)])
	var main := UiKit.row(10)
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board = board_for(battle)
	panel = BattlePanel.new()
	UiKit.add_all(main, [board, panel])
	UiKit.add_all(content, [bar, _notes_bar, main])
	if session.settings.show_hints:
		notes = session.profile.hints.fresh(battle)
	_show_note()

	board.cell_clicked.connect(click)
	board.cell_hovered.connect(func(_cell: Vector2i) -> void: _show_pointer())
	board.back_requested.connect(step_back)
	battle.message.connect(panel.add_message)
	battle.unit_affected.connect(func(cell: Vector2i, kind: String, text: String) -> void:
		board.add_floating_text(cell, text, FLOAT_COLORS[kind])
	)
	enemy_timer = Timer.new()
	enemy_timer.wait_time = ENEMY_STEP_SECONDS / session.settings.animation_speed
	enemy_timer.timeout.connect(advance_enemy)
	add_child(enemy_timer)

	battle.spoken.connect(_hear)
	panel.add_message("Objective: " + battle.objective.describe())
	battle.check_events()
	_resume_battle()


## --- Arranging the company ---------------------------------------------------


func toggle_deploying() -> void:
	deploying = not deploying and battle.can_rearrange()
	select(null)


## While arranging: a hero is picked up, then put down on a starting cell.
func _deploy_click(cell: Vector2i) -> void:
	var occupant := battle.unit_at(cell)
	if selected != null and battle.rearrange(selected, cell):
		select(null)
	elif occupant != null and occupant.team == Unit.Team.PLAYER:
		select(occupant)
	else:
		select(null)


## --- Field notes -------------------------------------------------------------


## Marks the note shown as read and shows the next, if any.
func next_note() -> void:
	if notes.is_empty():
		return
	session.profile.hints.mark(notes.pop_front())
	session.profile.save()
	_show_note()


## Turns field notes off for good; they can be turned on in the settings.
func stop_notes() -> void:
	notes.clear()
	session.settings.show_hints = false
	session.settings.save()
	_show_note()


func _show_note() -> void:
	_notes_bar.visible = not notes.is_empty()
	if not notes.is_empty():
		_note.text = "Field note: " + Hints.NOTES[notes[0]]


## --- Player commands ---------------------------------------------------------


func click(cell: Vector2i) -> void:
	if phase != Phase.PLAYER or modal != null:
		return
	if deploying:
		_deploy_click(cell)
		return
	if aiming != null:
		if battle.use(selected, aiming, cell):
			_after_action()
		return
	var occupant := battle.unit_at(cell)
	if occupant != null and occupant.team == Unit.Team.PLAYER:
		if not occupant.has_acted:
			select(occupant)
		return
	if selected != null:
		if occupant != null:
			if battle.attack(selected, occupant):
				_after_action()
				return
		elif battle.move(selected, cell):
			_after_action()
			return
	select(null)


func select(unit: Unit) -> void:
	selected = unit
	aiming = null
	refresh()


## Starts aiming `action`. Choosing a self-centred action a second time uses it.
func choose(action: Defs.ActionDef) -> void:
	if phase != Phase.PLAYER or selected == null:
		return
	if aiming == action and action.target == "self":
		click(selected.cell)
		return
	var reason := battle.why_unusable(selected, action)
	if reason != "":
		panel.set_preview("%s: %s." % [action.name, reason.to_lower()])
		return
	if Actions.target_cells(battle, selected, action, selected.cell).is_empty():
		panel.set_preview("%s: no target in range from here." % action.name)
		return
	aiming = action
	refresh()


func wait_selected() -> void:
	if phase == Phase.PLAYER and selected != null:
		battle.wait(selected)
		_after_action()


func switch_mount() -> void:
	if phase == Phase.PLAYER and selected != null and battle.switch_mount(selected):
		_after_action()


## Works an object beside or under the selected hero.
func work_object(object: Battle.MapObject) -> void:
	if phase == Phase.PLAYER and selected != null and battle.work(selected, object):
		_after_action()


## The objects the selected hero could work where it stands.
func workable() -> Array[Battle.MapObject]:
	return battle.workable(selected, selected.cell) if selected != null else [] as Array[Battle.MapObject]


func undo_move() -> void:
	if phase == Phase.PLAYER and selected != null and battle.undo_move(selected):
		aiming = null
		refresh()


## Cancels aiming, then a move, then the selection. False when nothing was open.
func step_back() -> bool:
	if modal != null or phase != Phase.PLAYER:
		return false
	if aiming != null:
		aiming = null
	elif selected != null and battle.can_undo_move(selected):
		battle.undo_move(selected)
	elif selected != null:
		selected = null
	else:
		return false
	refresh()
	return true


func select_next() -> void:
	if phase != Phase.PLAYER:
		return
	var ready := _ready_heroes()
	if not ready.is_empty():
		select(ready[(ready.find(selected) + 1) % ready.size()])


## Ends the turn as the player asked, first checking with them when heroes
## still have orders to give and the settings say to ask.
func ask_end_turn() -> void:
	if phase != Phase.PLAYER or modal != null:
		return
	var waiting := _ready_heroes()
	if not session.settings.confirm_end_turn or waiting.is_empty():
		end_turn()
		return
	var names := waiting.map(func(hero: Unit) -> String: return hero.name)
	confirm("End turn", "%s %s not acted yet." % [", ".join(PackedStringArray(names)), "has" if names.size() == 1 else "have"],
		"End turn", end_turn)


func end_turn() -> void:
	if phase != Phase.PLAYER or modal != null:
		return
	selected = null
	aiming = null
	battle.end_turn()
	if battle.is_over():
		_conclude()
		return
	phase = Phase.ENEMY
	session.keep_battle(battle)
	enemy_timer.start()
	refresh()


## Skills of the selected hero, then the consumables in store, then what the
## ground offers, such as a ballista's bolt.
func options() -> Array[Defs.ActionDef]:
	var result: Array[Defs.ActionDef] = []
	if selected != null:
		result.append_array(selected.skills())
		for item in battle.inventory.items("consumable"):
			result.append(item.use)
		result.append_array(battle.object_actions(selected, selected.cell))
	return result


## Leaves a decided battle for the account of it.
func finish() -> void:
	if phase == Phase.DONE:
		go("result", _report)


## --- Turn flow ---------------------------------------------------------------


## One enemy unit acts. Waits while a dialog is open.
func advance_enemy() -> void:
	if phase != Phase.ENEMY or modal != null:
		return
	var plan := EnemyAI.step(battle)
	if plan != null:
		board.focus = plan.unit
	if battle.is_over():
		_conclude()
	elif plan == null:
		battle.end_turn()
		_resume_battle()
	else:
		session.keep_battle(battle)
		refresh()


## Hands control to whoever's turn it is, as when a turn or a loaded save begins.
func _resume_battle() -> void:
	enemy_timer.stop()
	if battle.is_over():
		_conclude()
		return
	if battle.active_team == Unit.Team.ENEMY:
		phase = Phase.ENEMY
		enemy_timer.start()
		refresh()
		return
	phase = Phase.PLAYER
	turn_mark = battle.record.commands.size()
	if _ready_heroes().is_empty():
		# Everyone is stunned.
		end_turn()
		return
	session.autosave(battle)
	refresh()


func _after_action() -> void:
	aiming = null
	if selected != null and (selected.has_acted or not selected.is_alive()):
		selected = null
	if battle.is_over():
		_conclude()
		return
	session.keep_battle(battle)
	if _ready_heroes().is_empty():
		end_turn()
	else:
		refresh()


## Settles the campaign at once, so that leaving cannot lose the outcome.
func _conclude() -> void:
	if phase == Phase.DONE:
		return
	phase = Phase.DONE
	_report = session.finish_mission(battle)
	enemy_timer.stop()
	selected = null
	aiming = null
	panel.add_message("Victory!" if battle.winner() == Unit.Team.PLAYER else "The company is beaten.")
	refresh()


func _ready_heroes() -> Array[Unit]:
	var result: Array[Unit] = []
	result.assign(battle.living(Unit.Team.PLAYER).filter(
		func(unit: Unit) -> bool: return not unit.has_acted
	))
	return result


## Shows what a scripted event has somebody say. The enemy waits until the
## dialog is closed.
func _hear(lines: Array) -> void:
	if modal is TalkDialog:
		modal.add_lines(lines)
	else:
		open(TalkDialog.new(lines, session.data.dialogue.portraits if session.data.dialogue != null else {}))


## --- Menus and keys ----------------------------------------------------------


func open_menu() -> void:
	var dialog := Modal.new("Paused")
	var save := UiKit.button("Save game", open_save_dialog.bind(battle))
	var by_hand := session.allows_manual_saves()
	save.disabled = not session.saves.can_save(battle) or not by_hand
	var rewind := UiKit.button("Rewind turn", rewind_turn, "Back to the start of this turn")
	rewind.disabled = not can_rewind()
	var restart := UiKit.button("Restart mission", ask_restart)
	restart.disabled = phase == Phase.DONE or not by_hand
	var load := UiKit.button("Load game", open_load_dialog)
	load.disabled = not session.allows_manual_saves()
	UiKit.add_all(dialog.body, [
		save,
		load,
		UiKit.button("Turn log", func() -> void: open(TurnLogDialog.new(battle.record))),
		UiKit.button("Foes in sight", show_foes),
		UiKit.button("How to play", func() -> void: open(HelpDialog.new())),
		rewind,
		restart,
		UiKit.button("Withdraw", ask_withdraw, "Give the battle up: it counts as lost"),
		UiKit.button("Main menu", _ask_quit),
	])
	dialog.add_button("Resume", dialog.close)
	open(dialog)


func toggle_threat() -> void:
	show_threat = not show_threat
	_show_pointer()


## Every cell a living foe the heroes can see could strike after moving.
func threatened_cells() -> Array:
	var cells := {}
	for foe in battle.living(Unit.Team.ENEMY):
		if battle.can_see(Unit.Team.PLAYER, foe) and not foe.is_prevented("act"):
			cells.merge(ThreatMap.threatened_by(battle, foe))
	return cells.keys()


## Whether the difficulty lets the heroes see the enemy's next turn.
func can_foresee() -> bool:
	var company := session.campaign
	return company != null and company.mode != null and company.mode.foresight


## Shows what each foe in sight would do if the turn ended now.
func foresee() -> void:
	if not can_foresee() or phase != Phase.PLAYER:
		return
	var lines := EnemyAI.foresee(battle)
	notify("Foresight", "\n".join(lines) if not lines.is_empty() else "No foe in sight would act.")


## Whether the heroes' turn can be taken back: by hand, when an order was
## given in it, and not in ironman.
func can_rewind() -> bool:
	return phase == Phase.PLAYER and session.allows_manual_saves() and battle.record.start != null \
		and battle.record.commands.size() > turn_mark


## Plays the battle again up to the start of this turn and carries on from there.
func rewind_turn() -> void:
	if not can_rewind():
		return
	var again := Replay.rewind(battle.record, turn_mark)
	if again == null:
		notify("Cannot rewind", "The turn could not be played back.")
		return
	go("battle", again)


## Lists every foe the heroes can see, the most dangerous first.
func show_foes() -> void:
	var lines: Array[String] = []
	var foes := battle.living(Unit.Team.ENEMY).filter(func(foe: Unit) -> bool: return battle.can_see(Unit.Team.PLAYER, foe))
	var reach := {}
	for foe: Unit in foes:
		var cells := ThreatMap.threatened_by(battle, foe)
		reach[foe] = battle.living(Unit.Team.PLAYER).filter(func(hero: Unit) -> bool: return cells.has(hero.cell)).size()
	foes.sort_custom(func(a: Unit, b: Unit) -> bool: return reach[a] > reach[b])
	for foe: Unit in foes:
		lines.append(Describe.foe(foe, reach[foe]))
	notify("Foes in sight", "\n".join(lines) if not lines.is_empty() else "No foe is in sight.")


func ask_withdraw() -> void:
	if phase != Phase.PLAYER:
		return
	var text := "The battle is lost; heroes still standing come home unhurt."
	if session.campaign != null and session.campaign.is_permadeath():
		text = "The battle is lost. Heroes who have fallen are gone for good."
	confirm("Withdraw", text, "Withdraw", func() -> void:
		if battle.withdraw():
			_conclude()
	)


func ask_restart() -> void:
	if phase == Phase.DONE or not session.allows_manual_saves():
		return
	confirm(
		"Restart mission", "The battle starts over with the company as it entered.", "Restart",
		func() -> void: go("battle", session.rematch(battle))
	)


func _ask_quit() -> void:
	if phase == Phase.DONE:
		go("title")
		return
	var text := "Continue resumes from the start of your latest turn. Save first to keep this moment."
	if not session.allows_manual_saves():
		text = "Ironman: the battle is kept exactly as it stands, and Continue picks it up from here."
		session.keep_battle(battle)
	confirm("Main menu", text, "Leave", func() -> void: go("title"))


func _unhandled_key_input(event: InputEvent) -> void:
	if modal != null:
		super(event)
		return
	if not event.is_pressed() or event.is_echo():
		return
	match session.settings.action_for(event):
		"back":
			if not step_back():
				open_menu()
		"end_turn":
			ask_end_turn()
		"confirm":
			if phase == Phase.DONE:
				finish()
			elif board.hover != BoardView.NOWHERE:
				click(board.hover)
		"cursor_up":
			move_cursor(Vector2i.UP)
		"cursor_down":
			move_cursor(Vector2i.DOWN)
		"cursor_left":
			move_cursor(Vector2i.LEFT)
		"cursor_right":
			move_cursor(Vector2i.RIGHT)
		"rewind":
			# The screen is replaced, so the key is dealt with first.
			get_viewport().set_input_as_handled()
			rewind_turn()
			return
		"threat":
			toggle_threat()
		"foresight":
			foresee()
		"restart":
			ask_restart()
		"next_hero":
			select_next()
		"wait":
			wait_selected()
		"undo":
			undo_move()
		"mount":
			switch_mount()
		"work":
			if not workable().is_empty():
				work_object(workable()[0])
		"attack":
			if selected != null:
				choose(selected.attack_action())
		_:
			var index: int = event.keycode - KEY_1
			if index < 0 or index >= mini(options().size(), 9):
				return
			choose(options()[index])
	get_viewport().set_input_as_handled()


## Moves the keyboard cursor, which stands in for the mouse pointer: it starts
## on the selected hero, or the first hero ready to act.
func move_cursor(offset: Vector2i) -> void:
	var from := board.hover
	if from == BoardView.NOWHERE:
		var ready := _ready_heroes()
		from = selected.cell if selected != null else (ready[0].cell if not ready.is_empty() else Vector2i.ZERO)
		offset = Vector2i.ZERO
	var to := from + offset
	if battle.grid.contains(to):
		board._set_hover(to)


## --- Display -----------------------------------------------------------------


## Redraws everything after the battle or the selection changed.
func refresh() -> void:
	var turns := "Turn %d" % battle.turn
	if battle.objective.turn_limit > 0:
		turns += " of %d" % battle.objective.turn_limit
	var mission: Variant = session.data.missions.get(battle.mission_id)
	if battle.mission_id == "" and session.skirmish != null:
		mission = session.skirmish.mission
	var title: String = mission.name if mission != null else "Skirmish"
	_headline.text = "%s  |  %s  |  %s" % [title, turns, battle.objective.describe()]
	if battle.field.weather != null:
		_headline.text += "  |  " + battle.field.weather.name
	_end_turn_button.disabled = phase != Phase.PLAYER
	deploying = deploying and battle.can_rearrange()
	_arrange_button.visible = battle.can_rearrange()
	_arrange_button.text = "Done arranging" if deploying else "Arrange company"
	if phase == Phase.PLAYER:
		board.focus = selected
	panel.set_commands(_commands())
	_show_pointer()


## Redraws what depends on where the mouse is. Commands are left alone.
func _show_pointer() -> void:
	var hovered: Unit = null
	if board.hover != BoardView.NOWHERE:
		hovered = battle.unit_at(board.hover)
		if hovered != null and not battle.can_see(Unit.Team.PLAYER, hovered):
			hovered = null
	board.marks = _marks(hovered)
	var shown: Unit = hovered if hovered != null else selected
	panel.show_unit(shown, _support(shown))
	panel.set_preview(_preview(hovered))
	board.queue_redraw()


func _marks(hovered: Unit) -> Dictionary:
	var marks := {}
	if deploying:
		marks["move"] = battle.deployment
		return marks
	if show_threat and aiming == null:
		marks["danger"] = _standable(threatened_cells())
	elif hovered != null and hovered.team == Unit.Team.ENEMY and aiming == null:
		marks["danger"] = _standable(ThreatMap.threatened_by(battle, hovered).keys())
	if selected == null:
		return marks
	if aiming != null:
		marks["target"] = Actions.target_cells(battle, selected, aiming, selected.cell)
		if marks["target"].has(board.hover):
			marks["area"] = battle.grid.cells_within(board.hover, 0, aiming.radius)
		return marks
	marks["target"] = Actions.target_cells(battle, selected, selected.attack_action(), selected.cell)
	var moves := battle.destinations(selected)
	if not moves.is_empty():
		marks["move"] = moves
		marks["reach"] = _standable(ThreatMap.threatened_by(battle, selected).keys()).filter(
			func(cell: Vector2i) -> bool: return not moves.has(cell)
		)
	return marks


## Only cells somebody could occupy are worth marking.
func _standable(cells: Array) -> Array:
	return cells.filter(
		func(cell: Vector2i) -> bool:
			return battle.grid.contains(cell) and not battle.grid.terrain_at(cell).costs.is_empty()
	)


func _commands() -> Array[BattlePanel.Command]:
	var list: Array[BattlePanel.Command] = []
	if phase == Phase.DONE:
		list.append(BattlePanel.Command.new("Continue (Enter)", finish))
		return list
	if selected == null:
		return list
	list.append(_action_command("A  Attack", selected.attack_action()))
	var choices := options()
	for i in choices.size():
		var action := choices[i]
		var amount := "%d SP" % action.cost
		if action.kind == "item":
			amount = "x%d" % battle.inventory.count(battle.inventory.item_for(action))
		elif action.kind == "ballista":
			amount = "%d left" % battle.object_at(selected.cell).shots
		var key := "%d  " % (i + 1) if i < 9 else ""
		list.append(_action_command("%s%s (%s)" % [key, action.name, amount], action))
	if selected.can_ride():
		var ride := BattlePanel.Command.new("M  Dismount" if selected.mounted else "M  Mount", switch_mount)
		ride.enabled = battle.can_switch_mount(selected)
		ride.tooltip = "Costs the action. %s" % Describe.modifiers(selected.character.class_def.mount.modifiers)
		list.append(ride)
	var objects := workable()
	for i in objects.size():
		var work := BattlePanel.Command.new(
			("E  " if i == 0 else "") + objects[i].verb_for(Unit.Team.PLAYER), work_object.bind(objects[i])
		)
		work.enabled = battle.can_work(selected, objects[i])
		work.tooltip = "Costs the action. " + Describe.map_object(objects[i], battle.grid.terrain_table())
		list.append(work)
	list.append(BattlePanel.Command.new("W  Wait", wait_selected))
	var undo := BattlePanel.Command.new("U  Undo move", undo_move)
	undo.enabled = battle.can_undo_move(selected)
	list.append(undo)
	return list


func _action_command(text: String, action: Defs.ActionDef) -> BattlePanel.Command:
	var command := BattlePanel.Command.new(text, choose.bind(action))
	var reason := battle.why_unusable(selected, action)
	command.enabled = reason == ""
	command.active = action == aiming
	command.tooltip = Describe.action(action, selected)
	if reason != "":
		command.tooltip += "\n" + reason
	return command


## What the pointer would do, or advice on what to do next.
func _preview(hovered: Unit) -> String:
	match phase:
		Phase.ENEMY:
			return "The enemy is moving..."
		Phase.DONE:
			return "Victory!" if battle.winner() == Unit.Team.PLAYER else "Defeat."
	var cell := board.hover
	if aiming != null:
		if cell != BoardView.NOWHERE and Actions.can_target(battle, selected, aiming, selected.cell, cell):
			return _forecast(aiming, cell)
		var hint := "Click your own hero, or choose it again, to use it." if aiming.target == "self" else "Choose a target."
		return "%s\n%s" % [Describe.action(aiming, selected), hint]
	if selected != null and hovered != null and battle.can_attack(selected, hovered):
		return _forecast(selected.attack_action(), cell)
	if cell != BoardView.NOWHERE and (selected == null or cell != selected.cell):
		return _terrain(cell)
	if selected != null:
		if battle.objective.kind == "reach" and selected.cell == battle.objective.cell:
			return "Wait (W) to hold the goal and win."
		return "Click a blue cell to move, or a marked foe to attack."
	return "Click one of your heroes."


func _forecast(action: Defs.ActionDef, cell: Vector2i) -> String:
	var lines: Array[String] = [action.name]
	for outcome in Actions.forecast(battle, selected, action, selected.cell, cell):
		lines.append(Describe.outcome(outcome))
	if battle.unit_at(cell) == null and battle.grid.is_structure(cell):
		lines.append(Describe.structure_hit(battle.grid, cell, Actions.structure_damage(selected, action)))
	if Actions.ignites(action):
		var burns := battle.field.fire_spread() > 0
		lines.append("Sets long grass and wood alight" if burns else "Nothing will burn in this weather")
	return "\n".join(lines)


func _terrain(cell: Vector2i) -> String:
	var terrain := battle.grid.terrain_at(cell)
	var facts: Array[String] = []
	if terrain.costs.is_empty():
		facts.append("impassable")
	else:
		facts.append("defense %+d" % terrain.defense)
		facts.append("movement cost %d" % terrain.costs.get("foot", 0))
	if terrain.heal > 0:
		facts.append("restores %d HP each turn" % terrain.heal)
	if terrain.height > 0:
		facts.append("high ground, +%d damage striking down" % (terrain.height * Actions.HEIGHT_DAMAGE))
	if battle.grid.is_structure(cell):
		facts.append("breaks after %d more damage" % battle.grid.structure_left(cell))
	if battle.field.is_burning(cell):
		facts.append("burning, %d damage to anyone starting a turn here" % Field.FIRE_DAMAGE)
	elif terrain.flammable:
		facts.append("burns")
	var text := "%s: %s" % [terrain.name, ", ".join(facts)]
	var object := battle.object_at(cell)
	if object != null and object.is_seen_by(Unit.Team.PLAYER):
		text += "\n" + Describe.map_object(object, battle.grid.terrain_table())
	return text


## The bond bonus a hero fights with where it stands, or "".
func _support(unit: Unit) -> String:
	if unit == null:
		return ""
	var partner := battle.supporter(unit, unit.cell)
	if partner == null:
		return ""
	var rank := battle.support_rank(unit, unit.cell)
	var rules := battle.bonds.rules
	return "Beside %s (bond %s): +%d damage, -%d damage taken" % [
		partner.name, battle.bonds.rank_name(rank), rules.damage_bonus(rank), rules.guard_bonus(rank),
	]
