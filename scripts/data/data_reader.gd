extends RefCounted
## Typed access to one JSON object. Problems are collected with their location
## instead of crashing, so a bad data file or save can be reported in full.
##
## Passing `null` as a fallback marks a field as required.

var _source := {}
var _path := ""
var _errors: Array[String]
var _used := {}


func _init(source: Variant, path: String, errors: Array[String]) -> void:
	_path = path
	_errors = errors
	if source is Dictionary:
		_source = source
	else:
		error("expected an object")


func error(problem: String) -> void:
	_errors.append("%s: %s" % [_path, problem])


## Problems found so far by this reader and all those sharing its report.
func error_count() -> int:
	return _errors.size()


## The fields present, in the order they were written.
func keys() -> Array[String]:
	var result: Array[String] = []
	result.assign(_source.keys())
	return result


func has(key: String) -> bool:
	return _source.has(key)


func is_text(key: String) -> bool:
	return _source.get(key) is String


func text(key: String, fallback: Variant = null) -> String:
	var value: Variant = _take(key, fallback)
	if value is String:
		return value
	_wrong_type(key, value, "text")
	return ""


func integer(key: String, fallback: Variant = null) -> int:
	var value: Variant = _take(key, fallback)
	if _is_whole(value):
		return int(value)
	_wrong_type(key, value, "a whole number")
	return 0


func boolean(key: String, fallback := false) -> bool:
	var value: Variant = _take(key, fallback)
	if value is bool:
		return value
	_wrong_type(key, value, "true or false")
	return fallback


func choice(key: String, options: Array, fallback: Variant = null) -> String:
	var value := text(key, fallback)
	if value != "" and not options.has(value):
		error("'%s' must be one of %s, not '%s'" % [key, options, value])
	return value


func list(key: String, fallback: Variant = null) -> Array:
	var value: Variant = _take(key, fallback)
	if value is Array:
		return value
	_wrong_type(key, value, "a list")
	return []


func object(key: String, fallback: Variant = null) -> Dictionary:
	var value: Variant = _take(key, fallback)
	if value is Dictionary:
		return value
	_wrong_type(key, value, "an object")
	return {}


func strings(key: String, fallback: Variant = null) -> Array[String]:
	var result: Array[String] = []
	for value: Variant in list(key, fallback):
		if value is String:
			result.append(value)
		else:
			error("'%s' must only contain text" % key)
	return result


## An object whose values are whole numbers. `allowed` limits the keys when not empty.
func int_map(key: String, allowed: Array = [], fallback: Variant = null) -> Dictionary:
	var result := {}
	var source := object(key, fallback)
	for entry: String in source:
		if not allowed.is_empty() and not allowed.has(entry):
			error("'%s' has unknown key '%s'" % [key, entry])
		elif not _is_whole(source[entry]):
			error("'%s.%s' must be a whole number" % [key, entry])
		else:
			result[entry] = int(source[entry])
	return result


## A map position written as [x, y].
func cell(key: String, fallback: Variant = null) -> Vector2i:
	return _to_cell(key, _take(key, fallback))


func cells(key: String, fallback: Variant = null) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for value: Variant in list(key, fallback):
		result.append(_to_cell(key, value))
	return result


func child(key: String, fallback: Variant = null) -> RefCounted:
	return get_script().new(object(key, fallback), "%s.%s" % [_path, key], _errors)


## One reader for every object in the list under `key`.
func children(key: String, fallback: Variant = null) -> Array:
	var result: Array = []
	var values := list(key, fallback)
	for i in values.size():
		result.append(get_script().new(values[i], "%s.%s[%d]" % [_path, key, i], _errors))
	return result


## A reader for `value`, found under this one at `label`, sharing its report.
func nested(value: Variant, label: String) -> RefCounted:
	return get_script().new(value, "%s.%s" % [_path, label], _errors)


## Key -> reader, for every value of the object under `key`.
func keyed_children(key: String, fallback: Variant = null) -> Dictionary:
	var result := {}
	var values := object(key, fallback)
	for entry: String in values:
		result[entry] = get_script().new(values[entry], "%s.%s.%s" % [_path, key, entry], _errors)
	return result


## Reports fields that nothing asked for, which catches misspelled names.
func finish() -> void:
	for key: String in _source:
		if not _used.has(key):
			error("unknown field '%s'" % key)


func _take(key: String, fallback: Variant) -> Variant:
	_used[key] = true
	if _source.has(key):
		return _source[key]
	if fallback == null:
		error("missing '%s'" % key)
	return fallback


## A missing required field was already reported by `_take`.
func _wrong_type(key: String, value: Variant, expected: String) -> void:
	if value != null or _source.has(key):
		error("'%s' must be %s" % [key, expected])


func _to_cell(key: String, value: Variant) -> Vector2i:
	if value is Array and value.size() == 2 and _is_whole(value[0]) and _is_whole(value[1]):
		return Vector2i(int(value[0]), int(value[1]))
	_wrong_type(key, value, "a position written as [x, y]")
	return Vector2i.ZERO


static func _is_whole(value: Variant) -> bool:
	return value is int or (value is float and value == floorf(value))
