extends RefCounted
## Items the company holds but is not wearing.

const Defs := preload("res://scripts/data/defs.gd")

## ItemDef -> count, always above zero. Keeps the order items were first gained.
var _counts := {}


func _init(stock: Dictionary = {}) -> void:
	for item: Defs.ItemDef in stock:
		add(item, stock[item])


func count(item: Defs.ItemDef) -> int:
	return _counts.get(item, 0)


func add(item: Defs.ItemDef, amount := 1) -> void:
	if amount > 0:
		_counts[item] = count(item) + amount


func remove(item: Defs.ItemDef) -> bool:
	if count(item) == 0:
		return false
	_counts[item] -= 1
	if _counts[item] == 0:
		_counts.erase(item)
	return true


func items(slot := "") -> Array[Defs.ItemDef]:
	var result: Array[Defs.ItemDef] = []
	for item: Defs.ItemDef in _counts:
		if slot == "" or item.slot == slot:
			result.append(item)
	return result


## The held consumable whose use is `action`, or null.
func item_for(action: Defs.ActionDef) -> Defs.ItemDef:
	for item: Defs.ItemDef in _counts:
		if item.use == action:
			return item
	return null


func clone() -> RefCounted:
	return get_script().new(_counts)
