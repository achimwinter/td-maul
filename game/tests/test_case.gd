extends RefCounted
## Basisklasse für Tests. Methoden `test_*` werden vom Runner ausgeführt.

var failures: Array[String] = []

func assert_true(cond: bool, msg: String = "") -> void:
	if not cond:
		failures.append("assert_true fehlgeschlagen. %s" % msg)

func assert_eq(actual, expected, msg: String = "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("erwartet <%s>, erhalten <%s>. %s" % [str(expected), str(actual), msg])

func assert_ne(a, b, msg: String = "") -> void:
	if typeof(a) == typeof(b) and a == b:
		failures.append("Werte sollten verschieden sein: <%s>. %s" % [str(a), msg])
