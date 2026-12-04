extends ColorRect
## A dialog over a dimmed screen. Add content to `body`.

const UiKit := preload("res://scripts/ui/ui_kit.gd")

const WIDTH := 520

signal closed

var body: VBoxContainer
var _buttons: HBoxContainer


func _init(title: String) -> void:
	color = Color(0, 0, 0, 0.65)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var content := UiKit.column(14)
	var frame := UiKit.panel(content, WIDTH)
	center.add_child(frame)
	body = UiKit.column()
	_buttons = UiKit.row()
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	UiKit.add_all(content, [UiKit.heading(title), body, _buttons])


func add_button(text: String, action: Callable) -> Button:
	var result := UiKit.button(text, action)
	_buttons.add_child(result)
	return result


func close() -> void:
	closed.emit()
