extends "res://scripts/ui/modal.gd"
## How to play.

const SECTIONS := {
	"A turn": "Each hero may move once and then take one action: attack, use a skill, use an item or wait. A move can be taken back until the hero acts. The turn passes when every hero has acted, or when you end it.",
	"Combat": "There are no dice. Physical damage is reduced by defense and the terrain under the target; magic is reduced by resistance. Hover over a target to see exactly what will happen.",
	"Growth": "Fighting and helping allies earns experience. Levels raise stats and teach new skills. Heroes who fall are carried home, but a lost mission has to be fought again.",
	"Promotion": "From level 6 each hero can take up one of two advanced classes on the company screen. The choice is final; stats and skills are kept, and the new class brings a skill and equipment of its own.",
	"Bonds": "Heroes who act next to each other, or heal one another, build a bond. A bond rank gives both a little extra damage and protection while they stand side by side, and a short talk in camp.",
	"Skirmish": "A one-off battle on a map generated from a seed: the same seed always gives the same ground. Your company keeps the experience, bonds and gold it wins there.",
	"Mouse": "Left click selects, moves and targets. Right click backs out. Hover over an enemy to see the ground it threatens.",
	"Keys": "A attack, 1-9 skills and items, W wait, U undo move, Tab next hero, Space end turn, R restart mission, Esc back or menu.",
}


func _init() -> void:
	super("How to play")
	for title: String in SECTIONS:
		body.add_child(UiKit.label(title, UiKit.ACCENT))
		body.add_child(UiKit.paragraph(SECTIONS[title], UiKit.TEXT, UiKit.SMALL_SIZE))
	add_button("Close", close)
