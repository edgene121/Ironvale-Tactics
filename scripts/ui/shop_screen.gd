extends "res://scripts/ui/screen.gd"
## The armoury, where gold becomes equipment and supplies.

const Campaign := preload("res://scripts/campaign/campaign.gd")
const Defs := preload("res://scripts/data/defs.gd")
const Describe := preload("res://scripts/ui/describe.gd")

var _gold: Label
var _wares: VBoxContainer
var _stores: VBoxContainer


func _ready() -> void:
	var content := UiKit.page(self)
	var header := UiKit.row(24)
	_gold = UiKit.label("", UiKit.ACCENT)
	UiKit.add_all(header, [UiKit.heading("Armoury"), _gold])
	content.add_child(header)
	var columns := UiKit.row(12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wares = UiKit.column(10)
	_stores = UiKit.column(10)
	UiKit.add_all(columns, [
		UiKit.panel(UiKit.scrolling(_wares)), UiKit.panel(UiKit.scrolling(_stores)),
	])
	content.add_child(columns)
	var actions := UiKit.row()
	actions.add_child(UiKit.button("Back", go.bind("campaign")))
	content.add_child(actions)
	refresh()


func buy(item: Defs.ItemDef) -> void:
	if session.campaign.buy(item):
		_changed()


func sell(item: Defs.ItemDef) -> void:
	if session.campaign.sell(item):
		_changed()


func refresh() -> void:
	var campaign := session.campaign
	_gold.text = "Gold %d" % campaign.gold
	UiKit.clear(_wares)
	_wares.add_child(UiKit.label("For sale", UiKit.ACCENT))
	for item in campaign.shop_stock():
		var purchase := UiKit.button("Buy  %d" % item.price, buy.bind(item))
		purchase.disabled = campaign.gold < item.price
		_wares.add_child(_entry(item, purchase))
	UiKit.clear(_stores)
	_stores.add_child(UiKit.label("Your stores", UiKit.ACCENT))
	for item in campaign.inventory.items():
		var value := Campaign.sale_value(item)
		var sale := UiKit.button("Sell  %d" % value, sell.bind(item))
		sale.disabled = value == 0
		_stores.add_child(_entry(item, sale))


func _changed() -> void:
	session.autosave()
	refresh()


func _entry(item: Defs.ItemDef, control: Button) -> Control:
	var users: Array[String] = []
	if item.slot == "weapon" or item.slot == "armor":
		for member in session.campaign.roster:
			if member.class_def.can_equip(item):
				users.append(member.name)
	var title := "%s  (held %d)" % [item.name, session.campaign.inventory.count(item)]
	var detail := Describe.item(item)
	if item.slot == "weapon" or item.slot == "armor":
		detail += "\nFor: " + (", ".join(users) if not users.is_empty() else "nobody yet")
	var text := UiKit.column(2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.add_all(text, [UiKit.paragraph(title), UiKit.paragraph(detail, UiKit.MUTED, UiKit.SMALL_SIZE)])
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var line := UiKit.row()
	UiKit.add_all(line, [text, control])
	return line
