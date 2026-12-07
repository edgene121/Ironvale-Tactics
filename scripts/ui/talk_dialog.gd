extends "res://scripts/ui/modal.gd"
## Words spoken during a battle, one line at a time, beside the speaker's
## portrait. More lines can be added while it is open, as when two events
## happen together.

const Portrait := preload("res://scripts/ui/portrait.gd")

var _lines: Array = []
var _shown := 0
var _speaker: Label
var _text: Label
var _next: Button
var _portrait: Portrait
## Speaker name -> DialogueDef.Portrait.
var _faces: Dictionary


## `lines` are EventDef.Line entries.
func _init(lines: Array, faces := {}) -> void:
	super("")
	_faces = faces
	_speaker = UiKit.label("", UiKit.ACCENT, UiKit.HEADING_SIZE)
	_text = UiKit.paragraph("")
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_portrait = Portrait.new()
	var words := UiKit.column(6)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.add_all(words, [_speaker, _text])
	var line := UiKit.row(14)
	UiKit.add_all(line, [_portrait, words])
	body.add_child(line)
	_next = add_button("Next", advance)
	add_lines(lines)


func add_lines(lines: Array) -> void:
	_lines.append_array(lines)
	_show()


## Moves to the next line, or closes after the last.
func advance() -> void:
	if _shown + 1 >= _lines.size():
		close()
		return
	_shown += 1
	_show()


func _show() -> void:
	var line: Variant = _lines[_shown]
	_speaker.text = line.speaker
	_text.text = line.text
	_portrait.show_face(_faces.get(line.speaker), line.speaker)
	_next.text = "Next" if _shown + 1 < _lines.size() else "Close"


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.keycode in [KEY_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		advance()
