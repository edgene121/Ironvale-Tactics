extends "res://scripts/ui/modal.gd"
## One hero's talent tree, tier by tier: what each talent gives, what it
## needs, and a button to learn it with the hero's points.

const Character := preload("res://scripts/character.gd")
const Describe := preload("res://scripts/ui/describe.gd")

## A talent was learned, so the campaign changed.
signal learned

var _hero: Character


func _init(hero: Character) -> void:
	super("Talents of %s" % hero.name)
	_hero = hero
	add_button("Close", close)
	refresh()


func refresh() -> void:
	UiKit.clear(body)
	var tree := _hero.talent_tree()
	if tree == null:
		body.add_child(UiKit.paragraph(
			"Only heroes of an advanced class have talents. Promote %s first." % _hero.name, UiKit.MUTED
		))
		return
	body.add_child(UiKit.label(
		"%d points to spend, %d spent. Points come with each victory and each level." % [
			_hero.talent_points, _hero.spent_points(),
		], UiKit.ACCENT
	))
	var tiers: Array[Array] = tree.tiers()
	for i in tiers.size():
		body.add_child(UiKit.label("Tier %d" % (i + 1), UiKit.MUTED, UiKit.SMALL_SIZE))
		var line := UiKit.row(6)
		for talent: RefCounted in tiers[i]:
			line.add_child(_card(talent))
		body.add_child(line)


## Learns the talent `talent_id` if the hero can.
func learn(talent_id: String) -> void:
	if _hero.learn_talent(talent_id):
		learned.emit()
		refresh()


func _card(talent: RefCounted) -> Control:
	var card := UiKit.column(2)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var known := _hero.talents.has(talent.id)
	card.add_child(UiKit.label(talent.name, UiKit.GOOD if known else UiKit.TEXT))
	card.add_child(UiKit.paragraph(Describe.talent(talent), UiKit.MUTED, UiKit.SMALL_SIZE))
	if known:
		card.add_child(UiKit.label("Learned", UiKit.GOOD, UiKit.SMALL_SIZE))
		return card
	var reason := _hero.why_not_learn(talent.id)
	var buy := UiKit.button("Learn (%d)" % talent.cost, learn.bind(talent.id), reason)
	buy.disabled = reason != ""
	card.add_child(buy)
	return card
