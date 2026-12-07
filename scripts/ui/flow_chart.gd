extends Control
## The flow of a battle: for each round, a bar of the damage the heroes dealt
## rising from the middle line and one of the damage the foes dealt below it,
## in the team colours.

const UiKit := preload("res://scripts/ui/ui_kit.gd")

const HEIGHT := 140
const LABEL_SIZE := 11
## Room kept for the round numbers.
const MARGIN := 16.0

## Damage by the heroes (x) and the foes (y), one entry a round.
var rounds: Array[Vector2i] = []
## The number of the first round shown.
var first_round := 1
var colors: Array = [Color("3d7bd9"), Color("c4453c")]


func _init(flow: Array[Vector2i], first := 1, team_colors: Array = []) -> void:
	rounds = flow
	first_round = first
	if team_colors.size() == 2:
		colors = team_colors
	custom_minimum_size = Vector2(0, HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tooltip_text = "Damage dealt each round: the heroes above the line, the foes below"


## The largest damage any side dealt in a round, so the bars share a scale.
func peak() -> int:
	var most := 1
	for entry in rounds:
		most = maxi(most, maxi(entry.x, entry.y))
	return most


## Where the bar of round `index` for `team` (0 or 1) is drawn.
func bar_rect(index: int, team: int) -> Rect2:
	var slot := (size.x - MARGIN) / maxf(rounds.size(), 1)
	var half := (size.y - MARGIN) / 2.0
	var value: int = rounds[index].x if team == 0 else rounds[index].y
	var tall := half * value / peak()
	var left := MARGIN + slot * index + slot * 0.15
	var width := slot * 0.7
	if team == 0:
		return Rect2(left, half - tall, width, tall)
	return Rect2(left, half, width, tall)


func _draw() -> void:
	var half := (size.y - MARGIN) / 2.0
	draw_line(Vector2(MARGIN, half), Vector2(size.x, half), UiKit.MUTED, 1.0)
	var font := get_theme_default_font()
	for index in rounds.size():
		for team in 2:
			draw_rect(bar_rect(index, team), colors[team])
		var under := bar_rect(index, 1)
		var label := str(first_round + index)
		draw_string(font, Vector2(under.position.x, size.y - 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, UiKit.MUTED)
