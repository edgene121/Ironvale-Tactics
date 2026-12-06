extends PanelContainer
## The side bar of a battle: the unit under inspection, its commands, what the
## pointer would do, and the record of events.

const Describe := preload("res://scripts/ui/describe.gd")
const Unit := preload("res://scripts/unit.gd")
const UiKit := preload("res://scripts/ui/ui_kit.gd")

const WIDTH := 370
const LOG_LINES := 80


## One command button.
class Command:
	var text: String
	var action: Callable
	var enabled := true
	var tooltip := ""
	## Set on the command being aimed.
	var active := false

	func _init(label: String, run: Callable) -> void:
		text = label
		action = run


var unit_card: Label
var commands: GridContainer
var preview: Label
var _log: Label
var _log_scroll: ScrollContainer
var _lines: PackedStringArray = []


func _init() -> void:
	custom_minimum_size.x = WIDTH
	var content := UiKit.column(10)
	add_child(content)
	unit_card = UiKit.paragraph("", UiKit.TEXT, UiKit.SMALL_SIZE)
	unit_card.custom_minimum_size.y = 128
	commands = GridContainer.new()
	commands.columns = 2
	preview = UiKit.paragraph("", UiKit.ACCENT, UiKit.SMALL_SIZE)
	preview.custom_minimum_size.y = 120
	preview.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_log = UiKit.paragraph("", UiKit.MUTED, UiKit.SMALL_SIZE)
	_log_scroll = UiKit.scrolling(_log)
	UiKit.add_all(content, [unit_card, commands, HSeparator.new(), preview, HSeparator.new(), _log_scroll])


func show_unit(unit: Unit, support := "") -> void:
	if unit == null:
		unit_card.text = "Select a hero, or hover over any unit."
		return
	var lines: Array[String] = [Describe.character_title(unit.character)]
	if unit.team == Unit.Team.PLAYER:
		lines[0] += "    " + Describe.experience(unit.character)
	elif unit.is_leader:
		lines[0] += "   (leader)"
	lines.append("HP %d/%d    SP %d/%d" % [unit.hp, unit.max_hp, unit.sp, unit.max_sp])
	lines.append("Attack %d   Magic %d   Defense %d   Resist %d" % [unit.attack, unit.magic, unit.defense, unit.resistance])
	lines.append("Move %d    %s (range %s)" % [
		unit.movement, unit.character.weapon().name, Describe.span(unit.min_range, unit.max_range),
	])
	var riding := Describe.movement(unit)
	if riding != "":
		lines.append(riding)
	if support != "":
		lines.append(support)
	for condition in unit.conditions:
		lines.append("%s (%d): %s" % [condition.status.name, condition.turns, condition.status.description])
	if unit.team == Unit.Team.ENEMY:
		var names := unit.skills().map(func(skill: Variant) -> String: return skill.name)
		if not names.is_empty():
			lines.append("Skills: " + ", ".join(PackedStringArray(names)))
	unit_card.text = "\n".join(lines)


func set_commands(list: Array[Command]) -> void:
	UiKit.clear(commands)
	for command in list:
		var button := UiKit.button(command.text, command.action, command.tooltip)
		button.disabled = not command.enabled
		button.custom_minimum_size.x = (WIDTH - 34) / 2.0
		button.clip_text = true
		if command.active:
			button.add_theme_color_override("font_color", UiKit.ACCENT)
		commands.add_child(button)


func set_preview(text: String) -> void:
	preview.text = text


func add_message(text: String) -> void:
	_lines.append(text)
	if _lines.size() > LOG_LINES:
		_lines.remove_at(0)
	_log.text = "\n".join(_lines)
	_scroll_to_end.call_deferred()


func _scroll_to_end() -> void:
	_log_scroll.scroll_vertical = int(_log_scroll.get_v_scroll_bar().max_value)
