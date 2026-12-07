extends RefCounted
## Undo and redo for the map editor: each change keeps the map as it was
## before, and taking a change back keeps the map as it was after.

## Changes kept before the oldest is forgotten.
const LIMIT := 50

var _undo: Array = []
var _redo: Array = []


## Remembers `state`, the map before a change. A new change forgets what was
## taken back.
func record(state: Variant) -> void:
	_undo.append(state)
	if _undo.size() > LIMIT:
		_undo.pop_front()
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


## The state before the last change, keeping `current` for redo; null when
## there is nothing to undo.
func undo(current: Variant) -> Variant:
	if _undo.is_empty():
		return null
	_redo.append(current)
	return _undo.pop_back()


## The state the last undo left, keeping `current` for undo again.
func redo(current: Variant) -> Variant:
	if _redo.is_empty():
		return null
	_undo.append(current)
	return _redo.pop_back()
