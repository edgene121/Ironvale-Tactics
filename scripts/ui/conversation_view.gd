extends VBoxContainer
## Plays a conversation one beat at a time: the speaker's portrait and name,
## what they say, and either "Continue" or the choices on offer. Emits
## `finished` with the hearing once the talk ends.

const DialogueDef := preload("res://scripts/data/dialogue_def.gd")
const Portrait := preload("res://scripts/ui/portrait.gd")
const Talk := preload("res://scripts/campaign/talk.gd")
const UiKit := preload("res://scripts/ui/ui_kit.gd")

signal finished(hearing: Talk)

var hearing: Talk
var portrait: Portrait
var _speaker: Label
var _text: Label
var _choices: VBoxContainer
## Speaker name -> DialogueDef.Portrait.
var _faces: Dictionary


func _init(talk: DialogueDef.Conversation, faces: Dictionary) -> void:
	hearing = Talk.new(talk)
	_faces = faces
	add_theme_constant_override("separation", 10)
	add_child(UiKit.label(talk.title, UiKit.ACCENT))
	var line := UiKit.row(14)
	portrait = Portrait.new()
	var words := UiKit.column(6)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speaker = UiKit.label("", UiKit.ACCENT)
	_text = UiKit.paragraph("")
	UiKit.add_all(words, [_speaker, _text])
	UiKit.add_all(line, [portrait, words])
	_choices = UiKit.column(4)
	UiKit.add_all(self, [line, _choices])
	show_beat()


## Shows the current beat and what can be done next.
func show_beat() -> void:
	UiKit.clear(_choices)
	var beat := hearing.beat()
	if beat == null:
		return
	portrait.show_face(_faces.get(beat.speaker), beat.speaker)
	_speaker.text = beat.speaker
	_text.text = beat.text
	if beat.choices.is_empty():
		_choices.add_child(UiKit.button("Continue", advance))
		return
	for i in beat.choices.size():
		_choices.add_child(UiKit.button("%d. %s" % [i + 1, beat.choices[i].text], choose.bind(i)))


func advance() -> void:
	if hearing.advance():
		_after()


func choose(choice: int) -> void:
	if hearing.choose(choice):
		_after()


func _after() -> void:
	if hearing.is_over():
		finished.emit(hearing)
	else:
		show_beat()


## Enter continues, and number keys pick a choice.
func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo() or hearing.is_over():
		return
	var key: Key = event.keycode
	if key == KEY_ENTER or key == KEY_SPACE:
		advance()
	elif key >= KEY_1 and key <= KEY_9:
		choose(key - KEY_1)
	else:
		return
	get_viewport().set_input_as_handled()
