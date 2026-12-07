extends RefCounted
## One hearing of a conversation: the beat it has reached, the choices made
## and what they set. Replaying the saved choices gives the same result, which
## is how saves are checked.

const DialogueDef := preload("res://scripts/data/dialogue_def.gd")

var conversation: DialogueDef.Conversation
## Index of the current beat, or -1 once the talk is over.
var index := 0
## The index of each choice made, in order.
var path: Array[int] = []
## Flags the choices set, and bond points they add.
var flags: Array[String] = []
var bond := 0


func _init(talk: DialogueDef.Conversation) -> void:
	conversation = talk


## A hearing that makes the choices of `choices` in order and runs to the
## end. Null when the choices do not fit the conversation or leave it unfinished.
static func replay(talk: DialogueDef.Conversation, choices: Array[int]) -> RefCounted:
	var hearing: RefCounted = new(talk)
	var left := choices.duplicate()
	while not hearing.is_over():
		if hearing.beat().choices.is_empty():
			hearing.advance()
		elif left.is_empty() or not hearing.choose(left.pop_front()):
			return null
	return hearing if left.is_empty() else null


func is_over() -> bool:
	return index < 0


func beat() -> DialogueDef.Beat:
	return null if is_over() else conversation.beats[index]


## Moves past a beat that has no choices.
func advance() -> bool:
	if is_over() or not beat().choices.is_empty():
		return false
	index = beat().next
	return true


## Takes the choice numbered `choice` of the current beat.
func choose(choice: int) -> bool:
	if is_over() or choice < 0 or choice >= beat().choices.size():
		return false
	var taken := beat().choices[choice]
	path.append(choice)
	if taken.flag != "" and not flags.has(taken.flag):
		flags.append(taken.flag)
	bond += taken.bond
	index = taken.next
	return true
