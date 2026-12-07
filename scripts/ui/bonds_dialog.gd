extends "res://scripts/ui/modal.gd"
## The company's bonds, and the talks heroes have when a bond deepens.

const Bonds := preload("res://scripts/bonds.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const ConversationView := preload("res://scripts/ui/conversation_view.gd")

## A talk was heard, so the campaign changed.
signal heard

var _campaign: Campaign


func _init(campaign: Campaign) -> void:
	super("Bonds")
	_campaign = campaign
	add_button("Close", close)
	show_list()


func show_list() -> void:
	UiKit.clear(body)
	var bonds := _campaign.bonds
	if bonds.pairs().is_empty():
		body.add_child(UiKit.paragraph(
			"Heroes who fight side by side grow closer. Act next to an ally to build a bond.", UiKit.MUTED
		))
		return
	var rules := bonds.rules
	var pending := bonds.pending(_names())
	for pair in bonds.pairs():
		var rank := bonds.rank(pair.first, pair.second)
		var next := ""
		if rank < rules.ranks.size():
			next = "  (%d/%d to %s)" % [pair.points, rules.ranks[rank].points, rules.ranks[rank].name]
		var text := UiKit.column(2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.add_all(text, [
			UiKit.label("%s and %s: rank %s%s" % [pair.first, pair.second, bonds.rank_name(rank), next]),
			UiKit.paragraph(_bonus(rank), UiKit.MUTED, UiKit.SMALL_SIZE),
		])
		var line := UiKit.row()
		line.add_child(text)
		if pending.has(pair):
			line.add_child(UiKit.button("Talk", talk.bind(pair)))
		body.add_child(line)


## Plays the pair's next talk, written for them or made from their classes'
## lines. The talk counts as heard once it is over.
func talk(pair: Bonds.Pair) -> void:
	UiKit.clear(body)
	var faces: Dictionary = _campaign.data.dialogue.portraits if _campaign.data.dialogue != null else {}
	var view := ConversationView.new(_campaign.next_bond_talk(pair), faces)
	view.finished.connect(func(hearing: ConversationView.Talk) -> void:
		_campaign.finish_talk(hearing, pair)
		heard.emit()
		UiKit.clear(body)
		body.add_child(UiKit.label("%s and %s grow closer." % [pair.first, pair.second], UiKit.GOOD))
		body.add_child(UiKit.button("Back to the list", show_list))
	)
	body.add_child(view)


func _bonus(rank: int) -> String:
	var rules := _campaign.bonds.rules
	if rank == 0:
		return "No bonus yet."
	return "Beside each other: +%d damage, %d less damage taken." % [
		rules.damage_bonus(rank), rules.guard_bonus(rank),
	]


func _names() -> Array[String]:
	var names: Array[String] = []
	for member in _campaign.roster:
		names.append(member.name)
	return names
