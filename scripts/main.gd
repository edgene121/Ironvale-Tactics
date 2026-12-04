extends Node2D
## Draws the battle and turns mouse and keyboard input into commands.

const Battle := preload("res://scripts/battle.gd")
const Grid := preload("res://scripts/battle_grid.gd")
const Unit := preload("res://scripts/unit.gd")
const EnemyAI := preload("res://scripts/enemy_ai.gd")

const TILE := 56
const ORIGIN := Vector2(32, 80)
const TERRAIN_COLORS := {
	".": Color("5b8c4a"), "f": Color("2f5d34"), "h": Color("8a7a4f"), "#": Color("55555f"),
}
const MAP: PackedStringArray = [
	"..........",
	"..ff...h..",
	"..f..#.hh.",
	".....#....",
	"..h..#..f.",
	"..hh...ff.",
	"..........",
]
const KNIGHT := {"hp": 24, "attack": 10, "defense": 4, "movement": 4, "range": 1}
const ARCHER := {"hp": 16, "attack": 9, "defense": 1, "movement": 4, "range": 3}
const RAIDER := {"hp": 18, "attack": 9, "defense": 2, "movement": 4, "range": 1}

var battle: Battle
var selected: Unit = null
var status: Label
var log_label: Label


func _ready() -> void:
	status = _make_label(Vector2(32, 20))
	log_label = _make_label(Vector2(620, 80))
	_start_battle()


func _make_label(at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	add_child(label)
	return label


func _start_battle() -> void:
	battle = Battle.new(Grid.new(MAP))
	battle.message.connect(_on_message)
	battle.add_unit(Unit.new("Aldric", Unit.Team.PLAYER, Vector2i(0, 2), KNIGHT))
	battle.add_unit(Unit.new("Brenna", Unit.Team.PLAYER, Vector2i(0, 3), ARCHER))
	battle.add_unit(Unit.new("Corin", Unit.Team.PLAYER, Vector2i(0, 4), KNIGHT))
	battle.add_unit(Unit.new("Raider A", Unit.Team.ENEMY, Vector2i(9, 1), RAIDER))
	battle.add_unit(Unit.new("Raider B", Unit.Team.ENEMY, Vector2i(9, 3), RAIDER))
	battle.add_unit(Unit.new("Raider C", Unit.Team.ENEMY, Vector2i(9, 5), RAIDER))
	selected = null
	log_label.text = ""
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			_start_battle()
		elif event.keycode == KEY_SPACE:
			_finish_player_turn()
		elif event.keycode == KEY_W and selected != null:
			battle.wait(selected)
			selected = null
			_after_action()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var local: Vector2 = (get_local_mouse_position() - ORIGIN) / TILE
		_click(Vector2i(local.floor()))


func _click(cell: Vector2i) -> void:
	if battle.is_over() or not battle.grid.contains(cell):
		return
	var occupant := battle.unit_at(cell)
	if occupant != null and occupant.team == Unit.Team.PLAYER:
		selected = null if occupant.has_acted else occupant
	elif selected != null and occupant != null:
		if battle.attack(selected, occupant):
			selected = null
	elif selected != null:
		battle.move(selected, cell)
	_after_action()


func _after_action() -> void:
	var ready_units := battle.living(Unit.Team.PLAYER).filter(
		func(unit: Unit) -> bool: return not unit.has_acted
	)
	if ready_units.is_empty():
		_finish_player_turn()
	else:
		_refresh()


func _finish_player_turn() -> void:
	if battle.is_over():
		_refresh()
		return
	selected = null
	battle.end_turn()
	if not battle.is_over():
		EnemyAI.take_turn(battle)
		battle.end_turn()
	_refresh()


func _on_message(text: String) -> void:
	var lines := log_label.text.split("\n", false)
	lines.append(text)
	log_label.text = "\n".join(lines.slice(maxi(lines.size() - 14, 0)))


func _refresh() -> void:
	if battle.is_over():
		var won := battle.winner() == Unit.Team.PLAYER
		status.text = ("Victory!" if won else "Defeat.") + "  Press R to play again."
	else:
		status.text = "Turn %d   Click: select, move, attack   W: wait   Space: end turn" % battle.turn
	queue_redraw()


func _draw() -> void:
	if battle == null:
		return
	var reachable: Array[Vector2i] = []
	if selected != null:
		reachable = battle.destinations(selected)
	for y in battle.grid.height:
		for x in battle.grid.width:
			var cell := Vector2i(x, y)
			var rect := Rect2(ORIGIN + Vector2(cell) * TILE, Vector2(TILE - 2, TILE - 2))
			draw_rect(rect, TERRAIN_COLORS[battle.grid.terrain_at(cell)])
			if reachable.has(cell):
				draw_rect(rect, Color(0.3, 0.6, 1.0, 0.35))
	for unit in battle.units:
		if unit.is_alive():
			_draw_unit(unit)


func _draw_unit(unit: Unit) -> void:
	var corner := ORIGIN + Vector2(unit.cell) * TILE
	var center := corner + Vector2(TILE, TILE) / 2.0
	var color := Color("3d7bd9") if unit.team == Unit.Team.PLAYER else Color("c4453c")
	if unit.team == battle.active_team and unit.has_acted:
		color = color.darkened(0.45)
	if unit == selected:
		draw_circle(center, 22.0, Color.WHITE)
	draw_circle(center, 19.0, color)
	if selected != null and battle.can_attack(selected, unit):
		draw_arc(center, 24.0, 0.0, TAU, 32, Color.YELLOW, 3.0)
	var font := ThemeDB.fallback_font
	draw_string(font, center + Vector2(-5, 5), unit.name.left(1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(font, corner + Vector2(4, TILE - 5), "%d/%d" % [unit.hp, unit.max_hp], HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
