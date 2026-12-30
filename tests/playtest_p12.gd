# playtest_p12.gd — флоу P12 (прокачка 2.0) на реальном WorldRoot:
# авто-режим сохраняет калибровку P2 (Ervin 14: 30/10/18/45/21, 256 melee,
# окно НЕ открывается) -> manual mode: debug_levelup копит unspent, окно
# LevelUpWindow открывается само, allocate 3 str + 2 vit, выбор перка
# карточкой, CareerWindow из StatsWindow, сейв/лоад unspent+perks.
extends RefCounted

const SAVE_SLOT: int = 2


func run_all() -> void:
	_test_auto_calibration()
	await _test_manual_flow_with_window()
	await _test_career_step()
	await _test_save_load_step()
	_test_regression_calibration()
	await _cleanup(null)


func _frames(count: int) -> void:
	for i in range(count):
		await Engine.get_main_loop().process_frame


func _set_mode(mode: String) -> void:
	Settings.values["level_up_mode"] = mode


func _spawn_world() -> Node:
	var world: Node = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
	Engine.get_main_loop().root.add_child(world)
	await _frames(4)
	return world


func _cleanup(world: Node) -> void:
	if world != null and is_instance_valid(world):
		world.queue_free()
	await _frames(2)
	if SaveSystem.slot_exists(SAVE_SLOT):
		SaveSystem.delete_slot(SAVE_SLOT)
	if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
		SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
	_set_mode("auto")


## Шаг 1: auto mode (default) — F9×13 -> Ervin 14, калибровка P2 цела.
func _test_auto_calibration() -> void:
	Assert.begin_case("playtest_p12: auto mode — F9×13 -> Ervin 14, калибровка P2")
	_set_mode("auto")
	Game.new_game(12345)
	Game.set_active(1)
	var ervin := Game.get_active_character()
	Assert.assert_eq(ervin.data.id, "ervin", "активный Ervin")
	for i in range(13):
		Game.debug_levelup()
	Assert.assert_eq(ervin.hero_level, 14, "уровень 14")
	Assert.assert_eq(ervin.str, 30, "str 30")
	Assert.assert_eq(ervin.dex, 10, "dex 10")
	Assert.assert_eq(ervin.int_stat, 18, "int 18")
	Assert.assert_eq(ervin.vit, 45, "vit 45")
	Assert.assert_eq(ervin.luck, 21, "luck 21")
	Assert.assert_eq(ervin.free_stat_points, 0, "unspent 0 (auto)")
	Assert.assert_eq(ervin.get_melee_power(), 256, "melee 256 (P2)")
	Assert.end_case()


## Шаг 2: manual mode — 5 level-up с живым миром: окно открывается САМО,
## allocate 3 str + 2 vit, выбор перка карточкой, «Готово».
func _test_manual_flow_with_window() -> void:
	Assert.begin_case("playtest_p12: manual — окно само, allocate 3+2, перк карточкой")
	_set_mode("manual")
	Game.new_game(12346)
	Game.set_active(1)
	var world: Node = await _spawn_world()
	var ervin := Game.get_active_character()
	for i in range(5):
		Game.debug_levelup()
	await _frames(2)
	Assert.assert_eq(ervin.hero_level, 6, "уровень 6")
	Assert.assert_eq(ervin.free_stat_points, 5, "unspent 5 (manual копит)")
	# Окно открылось само (WorldRoot._on_level_up -> _open_level_up_window).
	Assert.assert_not_null(world._level_up_window, "LevelUpWindow открыт")
	Assert.assert_true(ModalStack.top() == world._level_up_window, "окно вверху стека")
	var win: Node = world._level_up_window
	Assert.assert_eq((win._perk_buttons as Dictionary).size(), 3, "3 карточки перков")
	# allocate 3 str + 2 vit.
	ervin.allocate_point("str")
	ervin.allocate_point("str")
	ervin.allocate_point("str")
	ervin.allocate_point("vit")
	ervin.allocate_point("vit")
	await _frames(1)
	Assert.assert_eq(ervin.str, 24, "str 24 (21+3)")
	Assert.assert_eq(ervin.vit, 43, "vit 43 (41+2)")
	Assert.assert_eq(ervin.free_stat_points, 0, "unspent 0 после распределения")
	# Melee/hp выросли против стартовых (recalc после allocate).
	Assert.assert_true(ervin.get_melee_power() > 0, "melee пересчитан")
	# Выбор перка ПЕРВОЙ предложенной карточкой (детерминированный trio).
	var offered: Array = win._offered_perks
	Assert.assert_eq(offered.size(), 3, "3 варианта предложено")
	(win._perk_buttons[String(offered[0])] as Button).emit_signal("pressed")
	await _frames(1)
	Assert.assert_eq(ervin.perks.size(), 1, "1 перк выбран")
	Assert.assert_eq(win._perk_chosen_id, String(offered[0]), "окно знает выбор")
	Assert.assert_true(win._done_btn.disabled == false, "Готово активна (unspent 0)")
	win._done_btn.emit_signal("pressed")
	await _frames(2)
	Assert.assert_null(world._level_up_window, "окно закрыто")
	# Спецификация промпта: sharp_edge -> melee ×1.1 (перок выбираем через API —
	# выбор при level-up остаётся доступным позже, решение P12).
	var melee_before := ervin.get_melee_power()
	Assert.assert_true(ervin.choose_perk("sharp_edge"), "sharp_edge выбран")
	Assert.assert_eq(ervin.get_melee_power(),
			int(round(float(melee_before) * 1.1)), "melee ×1.1 после sharp_edge")
	Assert.end_case()
	await _cleanup(world)


## Шаг 3: CareerWindow — открывается из StatsWindow, показывает текущий ранг.
func _test_career_step() -> void:
	Assert.begin_case("playtest_p12: CareerWindow из StatsWindow, ранг виден")
	Game.new_game(12347)
	Game.set_active(1)
	var stats: Node = (load("res://scripts/ui/StatsWindow.gd") as GDScript).new()
	Engine.get_main_loop().root.add_child(stats)
	ModalStack.push(stats)
	await _frames(2)
	stats._on_jobs_pressed()
	await _frames(2)
	var career: Node = stats._career_window
	Assert.assert_not_null(career, "CareerWindow открыт из StatsWindow")
	Assert.assert_true(ModalStack.top() == career, "CareerWindow вверху стека")
	Assert.assert_eq((career._job_columns as Array).size(), 2, "Ervin: 2 колонки")
	Assert.assert_eq(String(career._hero.job_fighter.get("rank")), "Adept",
			"текущий ранг Fighter Adept виден")
	career.close()
	await _frames(2)
	Assert.assert_true(ModalStack.top() == stats, "StatsWindow снова верхнее")
	stats.close()
	await _frames(2)
	Assert.assert_false(ModalStack.is_any_open(), "стек пуст")
	Assert.end_case()


## Шаг 4: сейв/лоад — manual unspent 2 + perks [sharp_edge] восстанавливаются.
func _test_save_load_step() -> void:
	Assert.begin_case("playtest_p12: сейв/лоад — unspent 2, perks [sharp_edge]")
	_set_mode("manual")
	Game.new_game(12348)
	Game.set_active(1)
	var ervin := Game.get_active_character()
	Game.debug_levelup()
	Game.debug_levelup()
	Assert.assert_eq(ervin.free_stat_points, 2, "unspent 2")
	Assert.assert_true(ervin.choose_perk("sharp_edge"), "sharp_edge выбран")
	SaveSystem.save_slot(SAVE_SLOT)
	Game.new_game(999)
	SaveSystem.load_slot(SAVE_SLOT)
	var loaded := Game.get_active_character()
	Game.set_active(1)
	loaded = Game.get_active_character()
	Assert.assert_eq(loaded.data.id, "ervin", "загружен Ervin")
	Assert.assert_eq(loaded.free_stat_points, 2, "unspent 2 восстановлен")
	Assert.assert_true(loaded.perks.has("sharp_edge"), "sharp_edge восстановлен")
	Assert.end_case()


## Шаг 5: регрессия — auto mode снова даёт калибровку P2 после всех шагов.
func _test_regression_calibration() -> void:
	Assert.begin_case("playtest_p12: регрессия — auto mode калибровка P2 цела")
	_set_mode("auto")
	Game.new_game(12349)
	Game.set_active(1)
	var ervin := Game.get_active_character()
	for i in range(13):
		Game.debug_levelup()
	Assert.assert_eq(ervin.get_melee_power(), 256, "melee 256 (P2, без перков)")
	Assert.assert_eq(ervin.max_hp, 183, "HP 183 (P2)")
	Assert.assert_eq(ervin.perks.size(), 0, "перков нет в auto-флоу")
	Assert.end_case()
