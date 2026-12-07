extends Control
## Draws the battlefield and reports what the mouse does on it. It knows nothing
## of the rules beyond what it needs to show.

const Battle := preload("res://scripts/battle.gd")
const Unit := preload("res://scripts/unit.gd")
const UiKit := preload("res://scripts/ui/ui_kit.gd")

const NOWHERE := Vector2i(-1, -1)
const MAX_TILE := 76
## Cell tints by purpose, painted in this order.
const MARK_COLORS := {
	"reach": Color(1.0, 0.25, 0.2, 0.28),
	"move": Color(0.2, 0.5, 1.0, 0.5),
	"target": Color(1.0, 0.65, 0.1, 0.55),
	"area": Color(1.0, 0.95, 0.4, 0.65),
}
## Ground threatened by the enemy under the pointer is boxed rather than tinted,
## so that it stays readable over the other marks.
const DANGER_COLOR := Color(1.0, 0.2, 0.15, 0.95)
## Links between bonded heroes standing side by side.
const BOND_COLOR := Color(0.95, 0.65, 0.85, 0.9)
## Flames on burning ground, and the dark over cells nobody on our side can see.
const FIRE_COLOR := Color(1.0, 0.45, 0.1, 0.85)
const FOG_COLOR := Color(0.06, 0.07, 0.1, 0.55)
const FLOAT_SECONDS := 1.1
## The ironwork of levers, traps and ballistae.
const OBJECT_COLOR := Color("e3d9b8")

signal cell_clicked(cell: Vector2i)
## `NOWHERE` when the mouse leaves the map.
signal cell_hovered(cell: Vector2i)
signal back_requested


## Text rising from a cell after something happened there.
class Floater:
	var cell: Vector2i
	var text: String
	var color: Color
	var age := 0.0


var battle: Battle
## The unit ringed as selected or acting.
var focus: Unit
var hover := NOWHERE
## Draws every unit and no fog, for replays.
var show_everything := false
## The heroes' and the foes' colours, from the player's settings.
var team_colors: Array = [Color("3d7bd9"), Color("c4453c")]
## How many times as fast as usual floating numbers rise.
var speed := 1.0
## Rings every unit in white, so it stands out from any ground.
var high_contrast := false
## Mark kind -> cells to tint.
var marks := {}
var _floaters: Array[Floater] = []


func _init(shown: Battle) -> void:
	battle = shown
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	mouse_exited.connect(_set_hover.bind(NOWHERE))
	resized.connect(queue_redraw)


func tile_size() -> int:
	var fit := minf(size.x / battle.grid.width, size.y / battle.grid.height)
	return clampi(int(fit), 8, MAX_TILE)


## Top left corner of the map, which is centred in the view.
func map_origin() -> Vector2:
	var extent := Vector2(battle.grid.width, battle.grid.height) * tile_size()
	return ((size - extent) / 2.0).floor()


func cell_rect(cell: Vector2i) -> Rect2:
	var tile := tile_size()
	return Rect2(map_origin() + Vector2(cell) * tile, Vector2(tile, tile))


func cell_at(point: Vector2) -> Vector2i:
	var cell := Vector2i(((point - map_origin()) / tile_size()).floor())
	return cell if battle.grid.contains(cell) else NOWHERE


func add_floating_text(cell: Vector2i, text: String, color: Color) -> void:
	var floater := Floater.new()
	floater.cell = cell
	floater.text = text
	floater.color = color
	# Later messages on the same cell queue up beneath earlier ones.
	for other in _floaters:
		if other.cell == cell:
			floater.age = minf(floater.age, other.age - 0.25)
	_floaters.append(floater)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_hover(cell_at(event.position))
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and cell_at(event.position) != NOWHERE:
			cell_clicked.emit(cell_at(event.position))
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			back_requested.emit()
			accept_event()


func _set_hover(cell: Vector2i) -> void:
	if cell != hover:
		hover = cell
		cell_hovered.emit(cell)
		queue_redraw()


func _process(delta: float) -> void:
	if _floaters.is_empty():
		return
	for floater in _floaters.duplicate():
		floater.age += delta
		if floater.age >= FLOAT_SECONDS / speed:
			_floaters.erase(floater)
	queue_redraw()


func _draw() -> void:
	for y in battle.grid.height:
		for x in battle.grid.width:
			_draw_terrain(Vector2i(x, y))
	for object in battle.objects:
		if show_everything or object.is_seen_by(Unit.Team.PLAYER):
			_draw_object(object)
	_draw_field()
	for kind: String in MARK_COLORS:
		for cell: Vector2i in marks.get(kind, []):
			draw_rect(cell_rect(cell).grow(-1), MARK_COLORS[kind])
	for cell: Vector2i in marks.get("danger", []):
		draw_rect(cell_rect(cell).grow(-5), DANGER_COLOR, false, 2.0)
	if battle.objective.kind == "reach":
		draw_rect(cell_rect(battle.objective.cell).grow(-3), UiKit.ACCENT, false, 4.0)
		_text(battle.objective.cell, "GOAL", 0.58, 12, UiKit.ACCENT)
	if hover != NOWHERE:
		draw_rect(cell_rect(hover).grow(-1), Color.WHITE, false, 2.0)
	_draw_bonds()
	for unit in battle.units:
		if unit.is_alive() and (show_everything or battle.can_see(Unit.Team.PLAYER, unit)):
			_draw_unit(unit)
	for floater in _floaters:
		if floater.age >= 0.0:
			var rise := 0.45 - floater.age * speed / FLOAT_SECONDS * 0.6
			_text(floater.cell, floater.text, rise, 17, floater.color)


func _draw_terrain(cell: Vector2i) -> void:
	var terrain := battle.grid.terrain_at(cell)
	var rect := cell_rect(cell).grow(-1)
	draw_rect(rect, terrain.color)
	var shade := terrain.color.darkened(0.3)
	var light := terrain.color.lightened(0.3)
	var at := func(x: float, y: float) -> Vector2: return rect.position + rect.size * Vector2(x, y)
	match terrain.pattern:
		"trees":
			for spot: Vector2 in [Vector2(0.22, 0.2), Vector2(0.72, 0.28), Vector2(0.3, 0.68), Vector2(0.78, 0.74)]:
				draw_colored_polygon(PackedVector2Array([
					at.call(spot.x, spot.y - 0.16), at.call(spot.x + 0.14, spot.y + 0.1),
					at.call(spot.x - 0.14, spot.y + 0.1),
				]), shade)
		"mound":
			draw_arc(at.call(0.35, 0.7), rect.size.x * 0.24, PI, TAU, 12, light, 2.0)
			draw_arc(at.call(0.7, 0.45), rect.size.x * 0.18, PI, TAU, 12, shade, 2.0)
		"bricks":
			for line: float in [0.33, 0.66]:
				draw_line(at.call(0.0, line), at.call(1.0, line), shade, 2.0)
			for joint: Vector2 in [Vector2(0.5, 0.0), Vector2(0.25, 0.33), Vector2(0.7, 0.66)]:
				draw_line(at.call(joint.x, joint.y), at.call(joint.x, joint.y + 0.33), shade, 2.0)
		"waves":
			for line: float in [0.35, 0.7]:
				draw_polyline(PackedVector2Array([
					at.call(0.1, line), at.call(0.3, line - 0.08), at.call(0.5, line),
					at.call(0.7, line - 0.08), at.call(0.9, line),
				]), light, 2.0)
		"reeds":
			for blade: float in [0.2, 0.45, 0.75]:
				draw_line(at.call(blade, 0.8), at.call(blade + 0.05, 0.55), light, 2.0)
		"cross":
			draw_line(at.call(0.5, 0.18), at.call(0.5, 0.82), light, 4.0)
			draw_line(at.call(0.26, 0.38), at.call(0.74, 0.38), light, 4.0)
		"grass":
			for tuft: Vector2 in [Vector2(0.25, 0.35), Vector2(0.65, 0.3), Vector2(0.4, 0.75), Vector2(0.8, 0.7)]:
				draw_line(at.call(tuft.x, tuft.y), at.call(tuft.x - 0.06, tuft.y - 0.14), light, 1.5)
				draw_line(at.call(tuft.x, tuft.y), at.call(tuft.x + 0.06, tuft.y - 0.14), light, 1.5)
		"stakes":
			for stake: float in [0.18, 0.4, 0.62, 0.84]:
				draw_colored_polygon(PackedVector2Array([
					at.call(stake - 0.08, 0.9), at.call(stake + 0.08, 0.9), at.call(stake + 0.08, 0.25), at.call(stake, 0.1),
					at.call(stake - 0.08, 0.25),
				]), shade)
		"gate":
			for bar: float in [0.25, 0.5, 0.75]:
				draw_line(at.call(bar, 0.08), at.call(bar, 0.92), shade, 3.0)
			for band: float in [0.3, 0.7]:
				draw_line(at.call(0.08, band), at.call(0.92, band), light, 2.0)
		"ladder":
			for rail: float in [0.3, 0.7]:
				draw_line(at.call(rail, 0.05), at.call(rail, 0.95), Color("b08a55"), 3.0)
			for rung: float in [0.2, 0.4, 0.6, 0.8]:
				draw_line(at.call(0.3, rung), at.call(0.7, rung), Color("b08a55"), 2.0)
		"planks":
			for seam: float in [0.2, 0.4, 0.6, 0.8]:
				draw_line(at.call(seam, 0.0), at.call(seam, 1.0), shade, 1.5)
		"stones":
			for stone: Vector3 in [Vector3(0.3, 0.35, 0.12), Vector3(0.68, 0.45, 0.15), Vector3(0.4, 0.72, 0.1)]:
				draw_circle(at.call(stone.x, stone.y), rect.size.x * stone.z, shade)


func _draw_unit(unit: Unit) -> void:
	var rect := cell_rect(unit.cell)
	var tile := rect.size.x
	var center := rect.get_center()
	var color: Color = team_colors[unit.team]
	if unit.team == battle.active_team and unit.has_acted:
		color = color.darkened(0.45)
	if unit == focus:
		draw_circle(center, tile * 0.4, Color.WHITE)
	if unit.is_leader:
		draw_circle(center, tile * 0.37, UiKit.ACCENT)
	# Wings for flyers, a saddle-cloth for riders.
	if unit.is_flying():
		for side: float in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(side * tile * 0.25, -tile * 0.05), center + Vector2(side * tile * 0.48, -tile * 0.3),
				center + Vector2(side * tile * 0.42, tile * 0.08),
			]), color.lightened(0.35))
	elif unit.mounted:
		draw_rect(Rect2(center + Vector2(-tile * 0.42, tile * 0.08), Vector2(tile * 0.84, tile * 0.16)), color.darkened(0.3))
	if high_contrast:
		draw_circle(center, tile * 0.35, Color.WHITE)
	draw_circle(center, tile * 0.32, color)
	# Foes also carry a notch at the top, so the sides never rest on colour alone.
	if unit.team != Unit.Team.PLAYER:
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-tile * 0.12, -tile * 0.3), center + Vector2(tile * 0.12, -tile * 0.3),
			center + Vector2(0, -tile * 0.44),
		]), color.darkened(0.4))
	_text(unit.cell, unit.character.class_def.glyph, 0.57, int(tile * 0.26), Color.WHITE)
	var bar := Rect2(rect.position + Vector2(tile * 0.12, tile * 0.85), Vector2(tile * 0.76, maxf(tile * 0.09, 4.0)))
	draw_rect(bar.grow(1), Color(0, 0, 0, 0.8))
	var health := float(unit.hp) / unit.max_hp
	var fill := UiKit.BAD.lerp(UiKit.GOOD, health)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * health, bar.size.y)), fill)
	var font := ThemeDB.fallback_font
	var badge_width := tile * 0.31
	for i in unit.conditions.size():
		var status := unit.conditions[i].status
		var corner := rect.position + Vector2(2 + (i % 3) * badge_width, 2 + floorf(i / 3.0) * 13)
		draw_rect(Rect2(corner, Vector2(badge_width - 2, 12)), status.color)
		draw_string(font, corner + Vector2(1, 10), status.badge, HORIZONTAL_ALIGNMENT_CENTER, badge_width - 4, 10)


## Levers, chests, traps and ballistae drawn over the ground; spent ones are
## greyed. Ladders are part of the ground.
func _draw_object(object: Battle.MapObject) -> void:
	var rect := cell_rect(object.cell).grow(-1)
	var at := func(x: float, y: float) -> Vector2: return rect.position + rect.size * Vector2(x, y)
	var ink := OBJECT_COLOR.darkened(0.5) if object.is_spent() else OBJECT_COLOR
	match object.kind:
		"lever":
			draw_rect(Rect2(at.call(0.3, 0.7), rect.size * Vector2(0.4, 0.14)), ink.darkened(0.3))
			var tip: Vector2 = at.call(0.7, 0.25) if object.pulled else at.call(0.3, 0.25)
			draw_line(at.call(0.5, 0.72), tip, ink, 3.0)
			draw_circle(tip, rect.size.x * 0.07, Color("c4453c"))
		"chest":
			var body := Rect2(at.call(0.22, 0.42), rect.size * Vector2(0.56, 0.36))
			draw_rect(body, Color("7a4f25") if not object.opened else Color("4a3a2a"))
			draw_rect(body, ink, false, 2.0)
			if not object.opened:
				draw_rect(Rect2(at.call(0.45, 0.5), rect.size * Vector2(0.1, 0.12)), ink)
		"trap":
			var teeth := PackedVector2Array()
			for i in 7:
				teeth.append(at.call(0.15 + i * 0.7 / 6.0, 0.62 if i % 2 == 0 else 0.4))
			draw_polyline(teeth, Color("d0d0d0") if not object.sprung else Color("6a6a6a"), 2.0)
			draw_arc(rect.get_center() + Vector2(0, rect.size.y * 0.1), rect.size.x * 0.32, 0.0, TAU, 16, ink, 1.5)
		"ballista":
			draw_line(at.call(0.15, 0.3), at.call(0.85, 0.3), ink, 3.0)
			draw_line(at.call(0.5, 0.2), at.call(0.5, 0.85), ink.darkened(0.2), 4.0)
			draw_polyline(PackedVector2Array([at.call(0.15, 0.3), at.call(0.5, 0.6), at.call(0.85, 0.3)]), ink, 1.5)
			_text(object.cell, str(object.shots), 0.95, 11, ink)


## Centred, outlined text at a fraction of the way down a cell.
func _text(cell: Vector2i, text: String, height: float, font_size: int, color: Color) -> void:
	var rect := cell_rect(cell)
	var font := ThemeDB.fallback_font
	var width := rect.size.x * 2.0
	var at := rect.position + Vector2(-rect.size.x * 0.5, rect.size.y * height)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, 4, Color(0, 0, 0, 0.8))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


## A short bar between each pair of adjacent heroes who share a bond, thicker
## for higher ranks.
func _draw_bonds() -> void:
	var heroes := battle.living(Unit.Team.PLAYER)
	for i in heroes.size():
		for j in range(i + 1, heroes.size()):
			var a := heroes[i]
			var b := heroes[j]
			var rank := battle.bonds.rank(a.name, b.name)
			if rank == 0 or absi(a.cell.x - b.cell.x) + absi(a.cell.y - b.cell.y) != 1:
				continue
			var from := cell_rect(a.cell).get_center()
			var to := cell_rect(b.cell).get_center()
			draw_line(from.lerp(to, 0.3), from.lerp(to, 0.7), BOND_COLOR, 2.0 + rank * 1.5)


## Weather, fire, cracked structures and fog of war.
func _draw_field() -> void:
	var field := battle.field
	for cell: Vector2i in field.fires:
		var rect := cell_rect(cell).grow(-1)
		var at := func(x: float, y: float) -> Vector2: return rect.position + rect.size * Vector2(x, y)
		for flame: float in [0.3, 0.55, 0.78]:
			draw_colored_polygon(PackedVector2Array([
				at.call(flame - 0.12, 0.85), at.call(flame, 0.35), at.call(flame + 0.12, 0.85),
			]), FIRE_COLOR)
	for cell: Vector2i in battle.grid.wear_record():
		var rect := cell_rect(cell).grow(-1)
		var at := func(x: float, y: float) -> Vector2: return rect.position + rect.size * Vector2(x, y)
		draw_polyline(PackedVector2Array([
			at.call(0.2, 0.1), at.call(0.45, 0.4), at.call(0.35, 0.6), at.call(0.6, 0.9),
		]), Color.BLACK, 2.0)
	if field.weather != null and field.weather.tint.a > 0.0:
		var extent := Vector2(battle.grid.width, battle.grid.height) * tile_size()
		draw_rect(Rect2(map_origin(), extent), field.weather.tint)
	if field.sight() > 0 and not show_everything:
		for y in battle.grid.height:
			for x in battle.grid.width:
				if not battle.sees_cell(Unit.Team.PLAYER, Vector2i(x, y)):
					draw_rect(cell_rect(Vector2i(x, y)), FOG_COLOR)
