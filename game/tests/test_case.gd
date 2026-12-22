class_name TestCase
extends RefCounted
## Tiny base class for automated tests (no add-ons needed).
## A test is any method whose name starts with "test_".

var failures: PackedStringArray = []


func assert_true(value: bool, message := "") -> void:
	if not value:
		failures.append("expected true. " + message)


func assert_false(value: bool, message := "") -> void:
	if value:
		failures.append("expected false. " + message)


func assert_eq(actual, expected, message := "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("expected %s, got %s. %s" % [str(expected), str(actual), message])


func assert_ne(actual, unexpected, message := "") -> void:
	if typeof(actual) == typeof(unexpected) and actual == unexpected:
		failures.append("did not expect %s. %s" % [str(unexpected), message])


## Override to prepare a fresh state before each test.
func before_each() -> void:
	pass
