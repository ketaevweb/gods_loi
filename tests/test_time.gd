# test_time.gd — время и ночь/день (мануал p.8: рассвет 06:00, сумерки после 19:00).
extends RefCounted


func run_all() -> void:
	_test_start_and_advance()
	_test_day_rollover()
	_test_is_night_boundaries()


func _test_start_and_advance() -> void:
	Assert.begin_case("time: старт 06:00 day 1, advance_time(60) -> 07:00")
	Game.new_game()
	Assert.assert_eq(Game.get_hour(), 6, "старт 6:00 (рассвет)")
	Assert.assert_eq(Game.get_minute(), 0, "минуты 0")
	Assert.assert_eq(Game.day, 1, "day 1")
	Game.advance_time(60)
	Assert.assert_eq(Game.get_hour(), 7, "+60 минут -> 7:00")
	Assert.assert_eq(Game.day, 1, "день не сменился")
	Assert.assert_false(Game.is_night(), "7:00 — день")
	Assert.end_case()


func _test_day_rollover() -> void:
	Assert.begin_case("time: 23:59 + 1 минута -> 00:00, день +1")
	Game.new_game()
	Game.time_minutes = 23 * 60 + 59
	Assert.assert_eq(Game.get_hour(), 23, "выставлено 23:59")
	Game.advance_time(1)
	Assert.assert_eq(Game.get_hour(), 0, "часы 00:00")
	Assert.assert_eq(Game.get_minute(), 0, "минуты 00")
	Assert.assert_eq(Game.day, 2, "день +1")
	Assert.end_case()


func _test_is_night_boundaries() -> void:
	Assert.begin_case("time: границы ночи — 5:59 ночь, 6:00 день, 18:59 день, 19:00 ночь")
	Game.new_game()
	Game.time_minutes = 5 * 60 + 59
	Assert.assert_true(Game.is_night(), "5:59 — ночь")
	Game.time_minutes = 6 * 60
	Assert.assert_false(Game.is_night(), "6:00 — рассвет, день")
	Game.time_minutes = 18 * 60 + 59
	Assert.assert_false(Game.is_night(), "18:59 — ещё день")
	Game.time_minutes = 19 * 60
	Assert.assert_true(Game.is_night(), "19:00 — сумерки, ночь")
	Game.time_minutes = 0
	Assert.assert_true(Game.is_night(), "00:00 — ночь")
	Assert.end_case()
