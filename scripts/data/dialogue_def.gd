extends RefCounted
## Camp conversations and the portraits of those who speak in them, parsed
## from data/dialogue.json.
##
## A conversation is a set of numbered beats. Each beat has a speaker and a
## line, then either the beat that follows ("next"), choices that lead on, or
## nothing, which ends the talk. A choice can set a campaign flag and bring
## the two heroes of a bond talk closer. A conversation is either a bond talk,
## heard when a pair of heroes reaches a rank, or an interlude, heard in camp
## once the company reaches a step of the campaign.

const BondRules := preload("res://scripts/data/bond_rules.gd")
const Reader := preload("res://scripts/data/data_reader.gd")
const RouteCondition := preload("res://scripts/data/route_condition.gd")

## Hair a portrait can have.
const HAIR: Array[String] = ["short", "long", "bald", "hood", "helm", "braid"]
## Most beats a conversation may have, which keeps saves small.
const MOST_BEATS := 40


## How a speaker is drawn: skin, hair and its style, eyes, and the colour of
## their clothes.
class Portrait:
	var skin: Color
	var hair: Color
	var style: String
	var eyes: Color
	var clothes: Color
	## A mark on the cheek or brow, such as a scar.
	var scar := false

	## Left plain when `reader` is null, for portraits made up in code.
	func _init(reader: Reader) -> void:
		if reader == null:
			return
		skin = Color(reader.text("skin"))
		hair = Color(reader.text("hair", "000000"))
		style = reader.choice("style", HAIR)
		eyes = Color(reader.text("eyes", "3a2a1a"))
		clothes = Color(reader.text("clothes"))
		scar = reader.boolean("scar")
		reader.finish()


class Choice:
	var text: String
	## The beat it leads to, or -1 to end the talk.
	var next := -1
	## A campaign flag the choice sets, or "".
	var flag := ""
	## Bond points it adds between the pair of a bond talk.
	var bond := 0


class Beat:
	var speaker: String
	var text: String
	## The beat that follows when there are no choices; -1 ends the talk.
	var next := -1
	var choices: Array[Choice] = []


class Conversation:
	var id: String
	var title: String
	var beats: Array[Beat] = []
	## A bond talk: the two heroes and the rank (from 1) it belongs to.
	var pair: Array[String] = []
	var rank := 0
	## An interlude: the step of the campaign from which it can be heard, and
	## what else must hold.
	var step := -1
	var condition: RouteCondition

	func is_bond_talk() -> bool:
		return not pair.is_empty()

	## Flags any of its choices can set.
	func flags() -> Array[String]:
		var result: Array[String] = []
		for beat in beats:
			for choice in beat.choices:
				if choice.flag != "" and not result.has(choice.flag):
					result.append(choice.flag)
		return result


## Speaker name -> Portrait.
var portraits := {}
## Id -> Conversation, in the order the data lists them.
var conversations := {}


func _init(reader: Reader, bond_rules: BondRules) -> void:
	var faces := reader.keyed_children("portraits", {})
	for speaker_name: String in faces:
		portraits[speaker_name] = Portrait.new(faces[speaker_name])
	var talks := reader.keyed_children("conversations", {})
	for talk_id: String in talks:
		conversations[talk_id] = _read_conversation(talk_id, talks[talk_id], bond_rules)
	reader.finish()


## The bond talk scripted for `a` and `b` at `rank`, in either order, or null.
func bond_talk(a: String, b: String, rank: int) -> Conversation:
	for talk: Conversation in conversations.values():
		if talk.rank == rank and talk.pair.has(a) and talk.pair.has(b) and a != b:
			return talk
	return null


## A conversation without choices made of lines of "Name: words", as the
## talks bonds.json gives every pair.
static func from_lines(talk_id: String, title: String, lines: Array[String]) -> Conversation:
	var talk := Conversation.new()
	talk.id = talk_id
	talk.title = title
	for i in lines.size():
		var beat := Beat.new()
		var parts := lines[i].split(": ", true, 1)
		beat.speaker = parts[0] if parts.size() == 2 else ""
		beat.text = parts[-1]
		beat.next = i + 1 if i + 1 < lines.size() else -1
		talk.beats.append(beat)
	return talk


## Interludes in the order listed.
func interludes() -> Array[Conversation]:
	var result: Array[Conversation] = []
	for talk: Conversation in conversations.values():
		if talk.step >= 0:
			result.append(talk)
	return result


## Every flag some choice can set.
func all_flags() -> Dictionary:
	var result := {}
	for talk: Conversation in conversations.values():
		for flag in talk.flags():
			result[flag] = true
	return result


func _read_conversation(talk_id: String, reader: Reader, bond_rules: BondRules) -> Conversation:
	var talk := Conversation.new()
	talk.id = talk_id
	talk.title = reader.text("title")
	if reader.has("bond"):
		var bond := reader.child("bond") as Reader
		talk.pair = bond.strings("between")
		var names: Array[String] = []
		if bond_rules != null:
			for rank in bond_rules.ranks:
				names.append(rank.name)
		else:
			bond.error("bond talks need the rules in data/bonds.json")
		talk.rank = names.find(bond.choice("rank", names)) + 1
		if talk.pair.size() != 2 or talk.pair[0] == talk.pair[1]:
			bond.error("'between' must name two heroes")
		bond.finish()
	if reader.has("step"):
		talk.step = reader.integer("step")
		talk.condition = RouteCondition.new(reader.child("if", {}) as Reader, bond_rules)
		if talk.step < 0:
			reader.error("'step' cannot be negative")
	if talk.is_bond_talk() == (talk.step >= 0):
		reader.error("a conversation is either a bond talk or an interlude with a 'step'")
	var entries := reader.children("beats")
	for entry: Reader in entries:
		talk.beats.append(_read_beat(entry, entries.size()))
	if talk.beats.is_empty() or talk.beats.size() > MOST_BEATS:
		reader.error("a conversation needs 1 to %d beats" % MOST_BEATS)
	if talk.is_bond_talk() and talk.beats.any(func(beat: Beat) -> bool:
		return beat.choices.any(func(choice: Choice) -> bool: return choice.bond < 0)
	):
		reader.error("a choice cannot take bond points away")
	_check_flow(reader, talk)
	reader.finish()
	return talk


func _read_beat(reader: Reader, count: int) -> Beat:
	var beat := Beat.new()
	beat.speaker = reader.text("speaker")
	beat.text = reader.text("text")
	beat.next = reader.integer("next", -1)
	for entry: Reader in reader.children("choices", []):
		var choice := Choice.new()
		choice.text = entry.text("text")
		choice.next = entry.integer("next", -1)
		choice.flag = entry.text("set", "")
		choice.bond = entry.integer("bond", 0)
		if choice.next < -1 or choice.next >= count:
			entry.error("'next' must be a beat of this conversation or -1")
		entry.finish()
		beat.choices.append(choice)
	if beat.next < -1 or beat.next >= count:
		reader.error("'next' must be a beat of this conversation or -1")
	if not beat.choices.is_empty() and beat.next != -1:
		reader.error("a beat with choices leads on through them, not 'next'")
	if beat.choices.size() == 1:
		reader.error("a single choice is no choice; use 'next'")
	reader.finish()
	return beat


## Every beat must be reachable from the first, and every path must end: a
## talk cannot go round in circles.
func _check_flow(reader: Reader, talk: Conversation) -> void:
	var reached := {}
	var on_path := {}
	var looped := [false]
	var visit := func(index: int, again: Callable) -> void:
		if index < 0 or index >= talk.beats.size():
			return
		if on_path.has(index):
			looped[0] = true
			return
		if reached.has(index):
			return
		reached[index] = true
		on_path[index] = true
		var beat := talk.beats[index]
		if beat.choices.is_empty():
			again.call(beat.next, again)
		for choice in beat.choices:
			again.call(choice.next, again)
		on_path.erase(index)
	visit.call(0, visit)
	if looped[0]:
		reader.error("the conversation goes round in a circle")
	if reached.size() < talk.beats.size():
		reader.error("some beats can never be reached")
