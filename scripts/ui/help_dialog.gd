extends "res://scripts/ui/modal.gd"
## How to play.

const SECTIONS := {
	"A turn": "Each hero may move once and then take one action: attack, use a skill, use an item or wait. A move can be taken back until the hero acts. The turn passes when every hero has acted, or when you end it.",
	"Combat": "There are no dice. Physical damage is reduced by defense and the terrain under the target; magic is reduced by resistance. Hover over a target to see exactly what will happen.",
	"Growth": "Fighting and helping allies earns experience. Levels raise stats and teach new skills. Heroes who fall are carried home, but a lost mission has to be fought again.",
	"Promotion": "From level 6 each hero can take up one of two advanced classes on the company screen. The choice is final; stats and skills are kept, and the new class brings a skill and equipment of its own.",
	"Bonds": "Heroes who act next to each other, or heal one another, build a bond. A bond rank gives both a little extra damage and protection while they stand side by side, and a short talk in camp.",
	"Riders and flyers": "Mounted units move further but are slowed by woods and hills and cannot enter marsh; getting down or back up costs the action. Flyers cross any ground, water and walls included, at one point a cell, but get no cover from it. Lances hit riders hard, and arrows flyers.",
	"Ground and weather": "Striking down from a hill adds damage. Fire skills set long grass and palisades alight; fire spreads every round and burns anyone who starts a turn in it. Palisades can be attacked until they break. Rain dampens arrows and puts out fire, snow slows everyone, in fog neither side sees more than a few cells away, a heatwave stops SP returning, and in a thunderstorm lightning strikes anyone who starts a turn on high ground or in the air.",
	"Skirmish": "A one-off battle on a map generated from a seed: the same seed always gives the same ground. Your company keeps the experience, bonds and gold it wins there.",
	"Base camp": "Fallen foes leave materials. At the forge, materials and gold make new equipment or rework what you have, even on a hero's back. The training ground gives a hero experience once between missions, up to one level below your best. Mercenaries arrive as the campaign goes on; the first heroes in the company line take the field and the rest wait in reserve.",
	"Difficulty": "Chosen when a campaign begins. Story and Hard change enemy levels, gold and experience. Ironman adds permadeath: a hero who falls is gone for good, even in a won battle, and there is no saving by hand, loading or restarting; if the whole company falls, the campaign is over.",
	"Enemy commanders": "Each mission may name the temperament of the enemy commander, shown in the briefing. Aggressive commanders press forward and ignore cover, defensive ones wait behind cover until you come close, and opportunists hunt the wounded and pull their own badly hurt units back.",
	"Mouse": "Left click selects, moves and targets. Right click backs out. Hover over an enemy to see the ground it threatens.",
	"Keys": "A attack, 1-9 skills and items, W wait, U undo move, M mount or dismount, E work an object, Tab next hero, Space end turn, Backspace rewind the turn, R restart mission, Esc back or menu. The arrow keys move a cursor and Enter stands in for a click. Every key but the numbers can be changed in the settings.",
	"Before and during a battle": "Until the first order, Arrange company lets heroes swap starting cells. Outside ironman, Rewind turn in the pause menu takes the whole turn back to where it began.",
}


func _init() -> void:
	super("How to play")
	for title: String in SECTIONS:
		body.add_child(UiKit.label(title, UiKit.ACCENT))
		body.add_child(UiKit.paragraph(SECTIONS[title], UiKit.TEXT, UiKit.SMALL_SIZE))
	add_button("Close", close)
