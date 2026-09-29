class_name TestCase
extends RefCounted
## Base class for headless tests. Every method named test_* is run by
## tests/run_tests.gd. Failures are collected, not thrown, so one run reports all.

var failures: PackedStringArray = PackedStringArray()
var current_test: String = ""


func assert_true(condition: bool, message: String = "expected true") -> void:
	if not condition:
		failures.append("%s: %s" % [current_test, message])


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s %s" % [current_test, var_to_str(expected), var_to_str(actual), message])


func assert_near(actual: float, expected: float, epsilon: float = 0.0001, message: String = "") -> void:
	if absf(actual - expected) > epsilon:
		failures.append("%s: expected %f +- %f, got %f %s" % [current_test, expected, epsilon, actual, message])
