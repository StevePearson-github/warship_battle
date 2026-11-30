class_name TestCase
extends RefCounted
## Minimal assertion base for the headless test runner.

var failures: Array[String] = []
var current := ""


func check(cond: bool, msg := "") -> void:
	if not cond:
		failures.append("%s: %s" % [current, msg if msg != "" else "check failed"])


func check_eq(a, b, msg := "") -> void:
	if a != b:
		failures.append("%s: expected %s, got %s %s" % [current, str(b), str(a), msg])
