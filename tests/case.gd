extends RefCounted
## Base class for a group of tests.

const Fixtures := preload("res://tests/fixtures.gd")

var tree: SceneTree
var checks := 0
var failures: Array[String] = []


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)


func equal(actual: Variant, expected: Variant, label: String) -> void:
	checks += 1
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s (expected %s, got %s)" % [label, expected, actual])


## Override to release anything a test created outside itself.
func clean_up() -> void:
	pass
