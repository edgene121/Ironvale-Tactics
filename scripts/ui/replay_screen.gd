extends "res://scripts/ui/screen.gd"
## Watches a finished battle again from its first order, a step or a turn at a
## time or playing by itself, with the turn log beside the board.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const Replay := preload("res://scripts/replay.gd")
const Settings := preload("res://scripts/settings.gd")
const Unit := preload("res://scripts/unit.gd")

const PLAY_SECONDS := 0.45
const TEAM_NAMES := ["Your turn", "Enemy turn"]

## The report this replay belongs to, to go back to.
var report: Campaign.Report
var replay: Replay
var board: BoardView
var play_timer: Timer
var _status: Label
var _log: Label
var _board_holder: Control
var _play_button: Button
var _speeds: HBoxContainer
## How many times as fast as usual the replay plays by itself.
var speed := 1.0


func _init(game_session: Session, finished: Campaign.Report) -> void:
	super(game_session)
	report = finished
	replay = Replay.new(report.record)


func _ready() -> void:
	var content := UiKit.page(self, 10)
	var bar := UiKit.row(16)
	_status = UiKit.label("", UiKit.ACCENT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_play_button = UiKit.button("Play", toggle_play)
	_speeds = UiKit.row(4)
	UiKit.add_all(bar, [
		_status, UiKit.button("Restart", restart), UiKit.button("Step", step),
		UiKit.button("Next turn", step_turn), _play_button, _speeds, UiKit.button("Back", go.bind("result", report)),
	])
	var main := UiKit.row(10)
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_holder = Control.new()
	_board_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log = UiKit.paragraph("", UiKit.MUTED, UiKit.SMALL_SIZE)
	UiKit.add_all(main, [_board_holder, UiKit.panel(UiKit.scrolling(_log), 340)])
	UiKit.add_all(content, [bar, main])
	play_timer = Timer.new()
	add_child(play_timer)
	set_speed(session.settings.animation_speed)
	play_timer.timeout.connect(_on_tick)
	_show_battle()


## Plays by itself `value` times as fast as usual, for this replay only.
func set_speed(value: float) -> void:
	speed = value
	play_timer.wait_time = PLAY_SECONDS / speed
	UiKit.clear(_speeds)
	for option: float in Settings.SPEEDS:
		var pick := UiKit.button("x%s" % str(option), set_speed.bind(option))
		pick.disabled = is_equal_approx(option, speed)
		_speeds.add_child(pick)


func restart() -> void:
	play_timer.stop()
	replay.restart()
	_show_battle()


func step() -> void:
	replay.step()
	refresh()


func step_turn() -> void:
	replay.step_turn()
	refresh()


func toggle_play() -> void:
	if play_timer.is_stopped() and not replay.is_finished():
		play_timer.start()
	else:
		play_timer.stop()
	refresh()


func refresh() -> void:
	if replay.is_empty():
		_status.text = "Nothing happened in this battle to replay."
		return
	var battle := replay.battle
	var shown := "Turn %d, %s" % [battle.turn, TEAM_NAMES[battle.active_team]]
	shown += "  |  order %d of %d" % [replay.next, replay.record.commands.size()]
	if replay.broken:
		shown += "  |  the record went astray here"
	elif replay.is_finished():
		shown += "  |  end"
	_status.text = shown
	_play_button.text = "Pause" if not play_timer.is_stopped() else "Play"
	board.queue_redraw()


## The board of a fresh replay battle, whose words go to the log.
func _show_battle() -> void:
	UiKit.clear(_board_holder)
	_log.text = ""
	if replay.is_empty():
		refresh()
		return
	board = board_for(replay.battle)
	# Nothing is hidden in a replay, fog or no fog.
	board.show_everything = true
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board_holder.add_child(board)
	replay.battle.message.connect(_add_line)
	replay.battle.unit_affected.connect(func(cell: Vector2i, _kind: String, text: String) -> void:
		board.add_floating_text(cell, text, UiKit.TEXT)
	)
	refresh()


func _add_line(text: String) -> void:
	var line := "T%d  %s" % [replay.battle.turn, text]
	_log.text = line if _log.text == "" else _log.text + "\n" + line


func _on_tick() -> void:
	if not replay.step() or replay.is_finished():
		play_timer.stop()
	refresh()
