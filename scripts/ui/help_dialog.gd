extends "res://scripts/ui/modal.gd"
## How to play.

const SECTIONS := {
	"A turn": "Each hero may move once and then take one action: attack, use a skill, use an item or wait. A move can be taken back until the hero acts. The turn passes when every hero has acted, or when you end it.",
	"Combat": "There are no dice. Physical damage is reduced by defense and the terrain under the target; magic is reduced by resistance. Hover over a target to see exactly what will happen.",
	"Growth": "Fighting and helping allies earns experience. Levels raise stats and teach new skills. Heroes who fall are carried home, but a lost mission has to be fought again.",
	"Mouse": "Left click selects, moves and targets. Right click backs out. Hover over an enemy to see the ground it threatens.",
	"Keys": "A attack, 1-9 skills and items, W wait, U undo move, Tab next hero, Space end turn, R restart mission, Esc back or menu.",
}


func _init() -> void:
	super("How to play")
	for title: String in SECTIONS:
		body.add_child(UiKit.label(title, UiKit.ACCENT))
		body.add_child(UiKit.paragraph(SECTIONS[title], UiKit.TEXT, UiKit.SMALL_SIZE))
	add_button("Close", close)
