extends "res://scripts/ui/modal.gd"
## Everything said in the battle so far, turn by turn, newest turn first.

const BattleLog := preload("res://scripts/battle_log.gd")

const LOG_HEIGHT := 420
const SIDES := ["your side", "the enemy"]


func _init(record: BattleLog) -> void:
	super("Turn log")
	var list := UiKit.column(6)
	var turns := record.turns()
	turns.reverse()
	for turn in turns:
		list.add_child(UiKit.label("Turn %d" % turn, UiKit.ACCENT))
		var side := -1
		for line in record.lines:
			if line.turn != turn:
				continue
			if line.team != side:
				side = line.team
				list.add_child(UiKit.label("On %s's move" % SIDES[side], UiKit.MUTED, UiKit.SMALL_SIZE))
			list.add_child(UiKit.paragraph(line.text, UiKit.TEXT, UiKit.SMALL_SIZE))
	if turns.is_empty():
		list.add_child(UiKit.paragraph("Nothing has happened yet.", UiKit.MUTED))
	var scroll := UiKit.scrolling(list)
	scroll.custom_minimum_size.y = LOG_HEIGHT
	body.add_child(scroll)
	add_button("Close", close)
