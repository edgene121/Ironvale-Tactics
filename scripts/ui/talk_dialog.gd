extends "res://scripts/ui/modal.gd"
## Words spoken during a battle, one line at a time. More lines can be added
## while it is open, as when two events happen together.

var _lines: Array = []
var _shown := 0
var _speaker: Label
var _text: Label
var _next: Button


## `lines` are EventDef.Line entries.
func _init(lines: Array) -> void:
	super("")
	_speaker = UiKit.label("", UiKit.ACCENT, UiKit.HEADING_SIZE)
	_text = UiKit.paragraph("")
	UiKit.add_all(body, [_speaker, _text])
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
	_next.text = "Next" if _shown + 1 < _lines.size() else "Close"


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.keycode in [KEY_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		advance()
