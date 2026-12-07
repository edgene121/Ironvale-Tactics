extends "res://scripts/ui/modal.gd"
## Everything said in the battle so far, turn by turn, newest turn first. The
## lines can be narrowed to one side's moves, or to those holding some words.

const BattleLog := preload("res://scripts/battle_log.gd")

const LOG_HEIGHT := 420
const SIDES := ["your side", "the enemy"]
const FILTERS := ["All", "Your side", "The enemy"]

var record: BattleLog
## -1 for both sides, or the team whose moves are shown.
var side_shown := -1
## Only lines holding this text are shown, ignoring case; empty for all.
var search := ""
var _filters: HBoxContainer
var _list: VBoxContainer


func _init(battle_record: BattleLog) -> void:
	super("Turn log")
	record = battle_record
	_filters = UiKit.row()
	var search_box := LineEdit.new()
	search_box.placeholder_text = "Search"
	search_box.custom_minimum_size.x = 160
	search_box.text_changed.connect(func(text: String) -> void:
		search = text
		_fill()
	)
	var top := UiKit.row(12)
	UiKit.add_all(top, [_filters, search_box])
	_list = UiKit.column(6)
	var scroll := UiKit.scrolling(_list)
	scroll.custom_minimum_size.y = LOG_HEIGHT
	UiKit.add_all(body, [top, scroll])
	add_button("Close", close)
	_fill()


func show_side(team: int) -> void:
	side_shown = team
	_fill()


## Whether `line` passes the side and search filters.
func shows(line: BattleLog.Line) -> bool:
	if side_shown >= 0 and line.team != side_shown:
		return false
	return search.strip_edges() == "" or line.text.containsn(search.strip_edges())


func _fill() -> void:
	UiKit.clear(_filters)
	for i in FILTERS.size():
		var pick := UiKit.button(FILTERS[i], show_side.bind(i - 1))
		pick.disabled = side_shown == i - 1
		_filters.add_child(pick)
	UiKit.clear(_list)
	var turns := record.turns()
	turns.reverse()
	var any := false
	for turn in turns:
		var lines := record.lines.filter(func(line: BattleLog.Line) -> bool: return line.turn == turn and shows(line))
		if lines.is_empty():
			continue
		any = true
		_list.add_child(UiKit.label("Turn %d" % turn, UiKit.ACCENT))
		var side := -1
		for line: BattleLog.Line in lines:
			if line.team != side:
				side = line.team
				_list.add_child(UiKit.label("On %s's move" % SIDES[side], UiKit.MUTED, UiKit.SMALL_SIZE))
			_list.add_child(UiKit.paragraph(line.text, UiKit.TEXT, UiKit.SMALL_SIZE))
	if not any:
		var empty := "Nothing has happened yet." if record.lines.is_empty() else "Nothing matches."
		_list.add_child(UiKit.paragraph(empty, UiKit.MUTED))
