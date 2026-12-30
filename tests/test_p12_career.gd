# test_p12_career.gd — P12 BLOCK 3: карьерное дерево (CareerWindow).
# 3 колонки по job_defs героя (Ervin: mage+fighter, Kael: +archer), текущий
# ранг выделен, способности по рангам (открытые/будущие), XP-бар по порогам,
# кнопка «Jobs» в StatsWindow открывает окно поверх (ModalStack).
extends RefCounted


func run_all() -> void:
        await Engine.get_main_loop().process_frame
        await _test_career_columns_ervin()
        await _test_career_columns_kael()
        await _test_progress_bar()
        await _test_stats_window_button()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _open_career(hero_index: int) -> Node:
        Game.set_active(hero_index)
        var win: Node = (load("res://scripts/ui/CareerWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(2)
        return win


func _test_career_columns_ervin() -> void:
        Assert.begin_case("p12_career: Ervin — 2 колонки, Fighter Adept, способности по рангам")
        Game.new_game(12200)
        var win: Node = await _open_career(1)  # Ervin
        # Колонки: только профессии из job_defs (mage+fighter; archer нет).
        Assert.assert_eq((win._job_columns as Array).size(), 2, "2 колонки (mage+fighter)")
        Assert.assert_true(win._hero.data.job_defs.has("fighter"), "job_defs fighter есть")
        Assert.assert_false(win._hero.data.job_defs.has("archer"), "job_defs archer нет")
        # Текущий ранг: Fighter Adept (start_xp 100, пороги [0,100,300,700]).
        Assert.assert_eq(win._hero.job_fighter.get("rank"), "Adept", "Fighter Adept")
        Assert.assert_eq(win._hero.mage_rank(), "Apprentice", "Mage Apprentice")
        # Способности по рангам (data-driven из abilities.json).
        Assert.assert_eq(win._abilities_for_rank("fighter", "Apprentice"), ["power_strike"] as Array[String],
                        "Fighter Apprentice: power_strike")
        Assert.assert_eq(win._abilities_for_rank("fighter", "Adept"), ["cleave", "taunt"] as Array[String],
                        "Fighter Adept: cleave+taunt")
        Assert.assert_eq(win._abilities_for_rank("fighter", "Expert"), ["shield_wall", "second_wind"] as Array[String],
                        "Fighter Expert: shield_wall+second_wind (будущие)")
        Assert.assert_eq(win._abilities_for_rank("mage", "Apprentice"), ["arcane_surge"] as Array[String],
                        "Mage Apprentice: arcane_surge")
        # Прогресс: fighter xp 100 -> порог Adept 100 -> к Expert 300: 0.0.
        Assert.assert_true(absf(float(win._progress_to_next(100, [0, 100, 300, 700], 1))) < 0.0001,
                        "прогресс Adept->Expert при xp=100: 0.0")
        win.close()
        await _frames(2)
        Assert.assert_false(ModalStack.is_any_open(), "окно закрыто, стек пуст")
        Assert.end_case()


func _test_career_columns_kael() -> void:
        Assert.begin_case("p12_career: Kael — 3 колонки, Archer Adept")
        Game.new_game(12201)
        var win: Node = await _open_career(3)  # Kael
        Assert.assert_eq((win._job_columns as Array).size(), 3, "3 колонки (mage+fighter+archer)")
        Assert.assert_eq(win._hero.archer_rank(), "Adept", "Archer Adept (start_xp 100)")
        Assert.assert_eq(win._abilities_for_rank("archer", "Apprentice"), ["aimed_shot"] as Array[String],
                        "Archer Apprentice: aimed_shot")
        Assert.assert_eq(win._abilities_for_rank("archer", "Expert"), ["evasion"] as Array[String],
                        "Archer Expert: evasion (будущая)")
        win.close()
        await _frames(2)
        Assert.end_case()


func _test_progress_bar() -> void:
        Assert.begin_case("p12_career: XP-бар — прогресс к следующему рангу, Master = 1.0")
        Game.new_game(12202)
        var win: Node = await _open_career(1)
        Assert.assert_true(absf(float(win._progress_to_next(150, [0, 100, 300, 700], 1)) - 0.25) < 0.0001,
                        "150 xp между 100 и 300: 0.25")
        Assert.assert_true(absf(float(win._progress_to_next(500, [0, 100, 300, 700], 2)) - (200.0 / 400.0)) < 0.0001,
                        "500 xp между 300 и 700: 0.5")
        Assert.assert_true(absf(float(win._progress_to_next(900, [0, 100, 300, 700], 3)) - 1.0) < 0.0001,
                        "Master: бар полный")
        Assert.assert_true(absf(float(win._progress_to_next(50, [0, 100, 300, 700], 0)) - 0.5) < 0.0001,
                        "50 xp между 0 и 100: 0.5")
        win.close()
        await _frames(2)
        Assert.end_case()


func _test_stats_window_button() -> void:
        Assert.begin_case("p12_career: StatsWindow «Jobs» открывает CareerWindow поверх")
        Game.new_game(12203)
        var stats: Node = (load("res://scripts/ui/StatsWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(stats)
        ModalStack.push(stats)
        await _frames(2)
        stats._on_jobs_pressed()
        await _frames(2)
        var top: Node = ModalStack.top()
        var is_career := top != null and top.get_script() != null \
                        and String((top.get_script() as GDScript).resource_path).ends_with("CareerWindow.gd")
        Assert.assert_true(is_career, "CareerWindow вверху стека")
        Assert.assert_false(ModalStack.is_any_open() and ModalStack.top() == stats,
                        "StatsWindow под окном")
        # Закрытие карьерного окна возвращает статистику.
        (ModalStack.top() as Node).close()
        await _frames(2)
        Assert.assert_true(ModalStack.top() == stats, "StatsWindow снова верхнее")
        stats.close()
        await _frames(2)
        Assert.assert_false(ModalStack.is_any_open(), "стек пуст после закрытия обоих")
        Assert.end_case()
