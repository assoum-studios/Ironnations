class_name TestCase
extends RefCounted
## Minimal test base: methods named test_* are run by tests/test_runner.gd.

var failures: PackedStringArray = []
var checks := 0
var runner: Node  # the runner node, for tests that need the scene tree
var _current := ""


func set_current(name: String) -> void:
	_current = name


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append("%s: %s" % [_current, msg])


func eq(a: Variant, b: Variant, msg: String = "") -> void:
	checks += 1
	if typeof(a) != typeof(b) and not ((a is int or a is float) and (b is int or b is float)):
		failures.append("%s: %s expected %s (%s) got %s (%s)" % [_current, msg, str(b), type_string(typeof(b)), str(a), type_string(typeof(a))])
	elif a != b:
		failures.append("%s: %s expected %s got %s" % [_current, msg, str(b), str(a)])


func near(a: float, b: float, tol: float, msg: String = "") -> void:
	checks += 1
	if absf(a - b) > tol:
		failures.append("%s: %s expected %.4f±%.4f got %.4f" % [_current, msg, b, tol, a])
