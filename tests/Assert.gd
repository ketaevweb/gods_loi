# Assert — общие ассерты тестового раннера P4.5.
# Правила проекта: тесты без плагинов (GUT запрещён), свой микро-фреймворк.
# Провал НЕ прерывает тест: push_error + запись в счётчик — «увидеть все
# провалы сразу» (требование промпта P4.5). Итоги печатает end_case().
class_name Assert
extends RefCounted

static var total_passed: int = 0
static var total_failed: int = 0
static var _case_name: String = ""
static var _case_failures: Array[String] = []
static var all_failure_lines: Array[String] = []


## Начало именованного кейса: все ассерты до end_case() относятся к нему.
static func begin_case(case_name: String) -> void:
	_case_name = case_name
	_case_failures.clear()


## Печать итога кейса: "[TEST] <name>: PASS" или "[TEST] <name>: FAIL (details)".
static func end_case() -> void:
	if _case_failures.is_empty():
		total_passed += 1
		print("[TEST] %s: PASS" % _case_name)
	else:
		total_failed += 1
		print("[TEST] %s: FAIL (%s)" % [_case_name, "; ".join(_case_failures)])
		for line in _case_failures:
			all_failure_lines.append("%s — %s" % [_case_name, line])
	_case_name = ""
	_case_failures.clear()


static func _record(ok: bool, msg: String, detail: String) -> bool:
	if ok:
		return true
	var text := msg if not msg.is_empty() else detail
	_case_failures.append(text)
	push_error("[Assert] %s: %s" % [_case_name, text])
	return false


static func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> bool:
	var detail := "expected %s, got %s" % [str(expected), str(actual)]
	return _record(actual == expected, msg, detail)


static func assert_true(cond: bool, msg: String = "") -> bool:
	return _record(cond, msg, "expected true")


static func assert_false(cond: bool, msg: String = "") -> bool:
	return _record(not cond, msg, "expected false")


static func assert_approx(actual: float, expected: float, tolerance: float = 0.01, msg: String = "") -> bool:
	var detail := "expected %.4f +/- %.4f, got %.4f" % [expected, tolerance, actual]
	return _record(absf(actual - expected) <= tolerance, msg, detail)


static func assert_null(value: Variant, msg: String = "") -> bool:
	return _record(value == null, msg, "expected null, got %s" % str(value))


static func assert_not_null(value: Variant, msg: String = "") -> bool:
	return _record(value != null, msg, "expected not null")


## Прямой провал (для веток, которые «не должны сюда попасть»).
static func fail(msg: String) -> bool:
	return _record(false, msg, "")
