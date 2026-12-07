extends RefCounted
## The look of the interface and small constructors for its widgets.

const BACKGROUND := Color("161a21")
const PANEL := Color("232a35")
const PANEL_EDGE := Color("3a4455")
const TEXT := Color("e4e2da")
const MUTED := Color("9aa3b2")
const ACCENT := Color("e0b75c")
const GOOD := Color("7fd18b")
const BAD := Color("e8776c")

const TITLE_SIZE := 44
const HEADING_SIZE := 22
const SMALL_SIZE := 13


## The interface's look. `font_size` is the size of ordinary text; with
## `high_contrast`, frames and buttons get bright edges and disabled buttons
## stay legible.
static func theme(font_size := 15, high_contrast := false) -> Theme:
	var result := Theme.new()
	result.default_font_size = font_size
	var edge := Color.WHITE if high_contrast else PANEL_EDGE
	var button_edge := ACCENT if high_contrast else Color("4c5d80")
	var width := 2 if high_contrast else 1
	result.set_color("font_color", "Label", TEXT)
	result.set_stylebox("panel", "PanelContainer", _box(PANEL, edge, 12, width))
	result.set_stylebox("normal", "Button", _box(Color("33405a"), button_edge, 7, width))
	result.set_stylebox("hover", "Button", _box(Color("41527a"), Color.WHITE if high_contrast else ACCENT, 7, width))
	result.set_stylebox("pressed", "Button", _box(Color("293348"), ACCENT, 7, width))
	result.set_stylebox("disabled", "Button", _box(Color("272c36"), Color("6a7385") if high_contrast else Color("333a47"), 7, width))
	result.set_color("font_color", "Button", Color.WHITE if high_contrast else TEXT)
	result.set_color("font_hover_color", "Button", Color.WHITE)
	result.set_color("font_disabled_color", "Button", Color("a9b0bd") if high_contrast else Color("69707d"))
	return result


static func _box(fill: Color, edge: Color, padding: int, width := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_corner_radius_all(5)
	box.set_content_margin_all(padding)
	return box


static func label(text: String, color := TEXT, size := 0) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_color_override("font_color", color)
	if size > 0:
		result.add_theme_font_size_override("font_size", size)
	return result


## Text that wraps to the width of its container.
static func paragraph(text: String, color := TEXT, size := 0) -> Label:
	var result := label(text, color, size)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return result


static func heading(text: String) -> Label:
	return label(text, ACCENT, HEADING_SIZE)


## Buttons never take keyboard focus, so that game keys are not swallowed.
static func button(text: String, action: Callable, tooltip := "") -> Button:
	var result := Button.new()
	result.text = text
	result.tooltip_text = tooltip
	result.focus_mode = Control.FOCUS_NONE
	result.pressed.connect(action)
	return result


static func column(separation := 8) -> VBoxContainer:
	var result := VBoxContainer.new()
	result.add_theme_constant_override("separation", separation)
	return result


static func row(separation := 8) -> HBoxContainer:
	var result := HBoxContainer.new()
	result.add_theme_constant_override("separation", separation)
	return result


static func add_all(container: Node, children: Array) -> void:
	for child: Node in children:
		container.add_child(child)


## A framed column. With no width it shares the spare space of its row.
static func panel(content: Control, width := 0) -> PanelContainer:
	var result := PanelContainer.new()
	if width > 0:
		result.custom_minimum_size.x = width
	else:
		result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.add_child(content)
	return result


static func scrolling(content: Control) -> ScrollContainer:
	var result := ScrollContainer.new()
	result.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	result.size_flags_vertical = Control.SIZE_EXPAND_FILL
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.add_child(content)
	return result


## Fills `host` with a padded column, returned for the caller to populate.
static func page(host: Control, margin := 20) -> VBoxContainer:
	var frame := MarginContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, margin)
	var content := column(12)
	frame.add_child(content)
	host.add_child(frame)
	return content


## Removes children at once, so a rebuilt list never shows stale entries.
static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
