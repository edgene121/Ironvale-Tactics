extends Control
## A speaker's face, drawn with shapes: shoulders in their clothes, a head,
## hair in one of a few styles, eyes and a mouth. Speakers without a portrait
## in the data get one made up from their name, the same every time.

const DialogueDef := preload("res://scripts/data/dialogue_def.gd")

const SIZE := Vector2(96, 112)
const SKINS: Array[Color] = [Color("f1c9a5"), Color("d9a47a"), Color("a8714a"), Color("6e4a32"), Color("e8b98f")]
const HAIRS: Array[Color] = [Color("2b1e14"), Color("6b4423"), Color("c8a160"), Color("8a2e1c"), Color("9a9a9a")]
const CLOTHES: Array[Color] = [Color("3d5a80"), Color("7a3b3b"), Color("4f6d3a"), Color("6b5a8a"), Color("8a7a4f")]

var face: DialogueDef.Portrait
var speaker := ""


func _init(portrait: DialogueDef.Portrait = null, speaker_name := "") -> void:
	custom_minimum_size = SIZE
	show_face(portrait, speaker_name)


## Shows `portrait`, or one made up for `speaker_name` when it is null.
func show_face(portrait: DialogueDef.Portrait, speaker_name: String) -> void:
	speaker = speaker_name
	face = portrait if portrait != null else made_up(speaker_name)
	queue_redraw()


## A plain portrait chosen by the name's hash.
static func made_up(speaker_name: String) -> DialogueDef.Portrait:
	var pick := absi(speaker_name.hash())
	var portrait: DialogueDef.Portrait = DialogueDef.Portrait.new(null)
	portrait.skin = SKINS[pick % SKINS.size()]
	portrait.hair = HAIRS[(pick / 7) % HAIRS.size()]
	portrait.clothes = CLOTHES[(pick / 49) % CLOTHES.size()]
	portrait.style = DialogueDef.HAIR[(pick / 343) % DialogueDef.HAIR.size()]
	portrait.eyes = Color("3a2a1a")
	return portrait


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	draw_rect(box, Color("1c222b"))
	draw_rect(box, Color("3a4455"), false, 2.0)
	var unit := minf(size.x, size.y) / 100.0
	var centre := Vector2(size.x / 2.0, size.y * 0.42)
	var head := 24.0 * unit
	# Shoulders, then the neck, so the head sits on top of both.
	draw_colored_polygon(PackedVector2Array([
		Vector2(size.x * 0.1, size.y), Vector2(size.x * 0.22, size.y * 0.74),
		Vector2(size.x * 0.78, size.y * 0.74), Vector2(size.x * 0.9, size.y),
	]), face.clothes)
	draw_rect(Rect2(centre + Vector2(-7, head * 0.6) * Vector2(unit, 1), Vector2(14 * unit, head * 0.7)), face.skin.darkened(0.1))
	if face.style == "long" or face.style == "braid":
		draw_rect(Rect2(centre + Vector2(-head * 1.05, -head * 0.2), Vector2(head * 2.1, head * 1.5)), face.hair)
	if face.style == "hood":
		draw_circle(centre, head * 1.35, face.clothes.darkened(0.25))
	draw_circle(centre, head, face.skin)
	_draw_hair(centre, head)
	for side: float in [-1.0, 1.0]:
		var eye := centre + Vector2(side * head * 0.38, -head * 0.05)
		draw_circle(eye, head * 0.13, Color.WHITE)
		draw_circle(eye, head * 0.08, face.eyes)
		draw_line(eye + Vector2(-head * 0.18, -head * 0.22), eye + Vector2(head * 0.18, -head * 0.25), face.hair.darkened(0.2), 2.0)
	draw_arc(centre + Vector2(0, head * 0.38), head * 0.28, 0.25 * PI, 0.75 * PI, 8, face.skin.darkened(0.45), 2.0)
	if face.scar:
		draw_line(centre + Vector2(head * 0.25, -head * 0.45), centre + Vector2(head * 0.6, head * 0.2), Color("b0504a"), 2.0)


func _draw_hair(centre: Vector2, head: float) -> void:
	match face.style:
		"short", "long":
			draw_arc(centre, head, PI * 1.05, PI * 1.95, 16, face.hair, head * 0.45)
		"braid":
			draw_arc(centre, head, PI * 1.05, PI * 1.95, 16, face.hair, head * 0.4)
			for i in 3:
				draw_circle(centre + Vector2(head * 1.0, head * (0.5 + i * 0.35)), head * 0.2, face.hair)
		"helm":
			draw_arc(centre, head * 1.02, PI, TAU, 16, Color("8a8f99"), head * 0.55)
			draw_line(centre + Vector2(0, -head * 1.1), centre + Vector2(0, -head * 0.2), Color("6a6f79"), 3.0)
		"hood":
			draw_arc(centre, head * 1.05, PI * 0.95, PI * 2.05, 16, face.clothes.darkened(0.25), head * 0.4)
