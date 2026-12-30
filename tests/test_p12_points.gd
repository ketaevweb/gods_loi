# test_p12_points.gd — P12 BLOCK 1: очки характеристик при level-up.
# Auto mode (default): калибровка P2 сохранена (Ervin 14: 30/10/18/45/21,
# melee 256, unspent 0, окно не открывается). Manual mode: очки копятся,
# allocate_point растит стат, auto_allocate_all распределяет по growth_cycle,
# смена manual->auto не ретроактивна (накопленное — при следующем level-up),
# сейв/лоад несёт free_stat_points. LevelUpWindow: [+]/Готово/Esc-гейт.
extends RefCounted

const SAVE_SLOT: int = 3


func run_all() -> void:
        # Гигиена изоляции (P12): даём отработать отложенным queue_free миров из
        # предыдущих модулей (событийный(level_up) слушатель-зомби в manual mode
        # успел бы открыть LevelUpWindow за кадром).
        await _frames(2)
        _test_auto_calibration_preserved()
        _test_manual_allocate()
        _test_allocate_guards()
        _test_auto_allocate_all()
        _test_mode_switch_semantics()
        _test_save_load_unspent()
        await _test_levelup_window_ui()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _level_to(ervin: Character, target: int) -> void:
        while ervin.hero_level < target:
                ervin.add_hero_xp(ervin.xp_to_next())


func _set_mode(mode: String) -> void:
        Settings.values["level_up_mode"] = mode


func _test_auto_calibration_preserved() -> void:
        Assert.begin_case("p12_points: auto mode (default) — калибровка P2 сохранена")
        _set_mode("auto")
        Game.new_game(12000)
        var ervin := Game.party[1]
        Assert.assert_eq(ervin.hero_level, 1, "стартовый уровень 1")
        _level_to(ervin, 14)
        Assert.assert_eq(ervin.hero_level, 14, "Ervin lvl 14")
        Assert.assert_eq(ervin.str, 30, "str 30")
        Assert.assert_eq(ervin.dex, 10, "dex 10")
        Assert.assert_eq(ervin.int_stat, 18, "int 18")
        Assert.assert_eq(ervin.vit, 45, "vit 45")
        Assert.assert_eq(ervin.luck, 21, "luck 21")
        Assert.assert_eq(ervin.free_stat_points, 0, "unspent 0 (auto тратит сразу)")
        Assert.assert_eq(ervin.get_melee_power(), 256, "melee 256 (P2 калибровка)")
        Assert.assert_eq(ervin.max_hp, 183, "HP 183 (P2 калибровка)")
        Assert.end_case()


func _test_manual_allocate() -> void:
        Assert.begin_case("p12_points: manual mode — очки копятся, allocate_point растит стат")
        _set_mode("manual")
        Game.new_game(12001)
        var ervin := Game.party[1]
        var melee_before := ervin.get_melee_power()
        ervin.add_hero_xp(ervin.xp_to_next())
        Assert.assert_eq(ervin.hero_level, 2, "level 2 после первого XP")
        Assert.assert_eq(ervin.free_stat_points, 1, "unspent 1 в manual")
        Assert.assert_eq(ervin.str, 21, "str НЕ вырос автоматически")
        ervin.allocate_point("str")
        Assert.assert_eq(ervin.str, 22, "allocate str -> 22")
        Assert.assert_eq(ervin.free_stat_points, 0, "unspent 0 после allocate")
        Assert.assert_true(ervin.get_melee_power() > melee_before, "melee вырос после allocate")
        # HP: vit/int не менялись, но lvl-компонента формулы растёт (решение P12 —
        # ожидаемо: max_hp = f(lvl, vit) + base; проверяем согласованность формулы).
        Assert.assert_eq(ervin.max_hp, StatsFormula.calc_max_hp(2, ervin.vit) + ervin.data.base_hp \
                        + ervin.data.growth_hp_per_level * 1, "max_hp по формуле от lvl")
        Assert.end_case()


func _test_allocate_guards() -> void:
        Assert.begin_case("p12_points: allocate_point гейты — нет очков / неизвестный стат")
        _set_mode("manual")
        Game.new_game(12002)
        var ervin := Game.party[1]
        var str_before := ervin.str
        Assert.assert_false(ervin.allocate_point("str"), "без очков -> false")
        Assert.assert_eq(ervin.str, str_before, "стат не изменился")
        ervin.add_hero_xp(ervin.xp_to_next())
        Assert.assert_true(ervin.free_stat_points > 0, "очко накопилось")
        Assert.assert_false(ervin.allocate_point("magic"), "неизвестный стат -> false")
        Assert.assert_false(ervin.allocate_point(""), "пустой стат -> false")
        Assert.assert_eq(ervin.free_stat_points, 1, "неизвестный стат не съел очко")
        Assert.end_case()


func _test_auto_allocate_all() -> void:
        Assert.begin_case("p12_points: auto_allocate_all — growth_cycle по кругу")
        _set_mode("manual")
        Game.new_game(12003)
        var ervin := Game.party[1]
        _level_to(ervin, 4)
        Assert.assert_eq(ervin.free_stat_points, 3, "3 level-up в manual -> unspent 3")
        Assert.assert_eq(ervin.str, 21, "статы не тронуты до распределения")
        ervin.auto_allocate_all()
        Assert.assert_eq(ervin.free_stat_points, 0, "unspent 0 после авто")
        # growth_cycle Ervin: [str, str, str, vit, ...] — первые 3 шага все в str.
        Assert.assert_eq(ervin.str, 24, "3 шага цикла -> str 24")
        Assert.end_case()


func _test_mode_switch_semantics() -> void:
        Assert.begin_case("p12_points: manual->auto — накопленное распределяется при следующем level-up")
        _set_mode("manual")
        Game.new_game(12004)
        var ervin := Game.party[1]
        _level_to(ervin, 3)
        Assert.assert_eq(ervin.free_stat_points, 2, "unspent 2 в manual")
        Assert.assert_eq(ervin.str, 21, "str 21")
        _set_mode("auto")
        # Переключение НЕ ретроактивно: очки на месте, пока не пришёл level-up.
        Assert.assert_eq(ervin.free_stat_points, 2, "смена режима не ретроактивна")
        ervin.add_hero_xp(ervin.xp_to_next())
        Assert.assert_eq(ervin.hero_level, 4, "level 4")
        Assert.assert_eq(ervin.free_stat_points, 0, "auto потратил всё (2 + 1 нового уровня)")
        Assert.assert_eq(ervin.str, 24, "2 накопленных (str,str) + 1 уровня (str) -> str 24")
        Assert.end_case()


func _test_save_load_unspent() -> void:
        Assert.begin_case("p12_points: сейв/лоад несёт unspent")
        _set_mode("manual")
        Game.new_game(12005)
        var ervin := Game.party[1]
        _level_to(ervin, 3)
        Assert.assert_eq(ervin.free_stat_points, 2, "unspent 2 перед сейвом")
        ervin.str = 25  # произвольная правка для проверки полного круга
        SaveSystem.save_slot(SAVE_SLOT)
        Game.new_game(999)
        SaveSystem.load_slot(SAVE_SLOT)
        var loaded := Game.party[1]
        Assert.assert_eq(loaded.data.id, "ervin", "загрузили Ervin")
        Assert.assert_eq(loaded.hero_level, 3, "уровень восстановлен")
        Assert.assert_eq(loaded.free_stat_points, 2, "unspent восстановлен")
        Assert.assert_eq(loaded.str, 25, "str восстановлен")
        SaveSystem.delete_slot(SAVE_SLOT)
        _set_mode("auto")
        Assert.end_case()


func _test_levelup_window_ui() -> void:
        Assert.begin_case("p12_points: LevelUpWindow — [+], Готово-гейт, Esc при unspent>0")
        _set_mode("manual")
        Game.new_game(12006)
        var ervin := Game.party[1]
        ervin.add_hero_xp(ervin.xp_to_next())
        Assert.assert_eq(ervin.free_stat_points, 1, "unspent 1")
        var win: Node = (load("res://scripts/ui/LevelUpWindow.gd") as GDScript).new()
        win.setup(ervin)
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(2)
        var done_btn: Button = win._done_btn
        var plus_str: Button = win._plus_buttons["str"]
        Assert.assert_true(done_btn.disabled, "Готово disabled при unspent>0")
        Assert.assert_false(plus_str.disabled, "[+] активен при unspent>0")
        # Esc при непотраченных очках не закрывает (решение P12).
        _send_action("pause")
        await _frames(2)
        Assert.assert_true(is_instance_valid(win), "Esc при unspent>0 не закрыл окно")
        Assert.assert_eq(String(win._warning_label.text), "Distribute all points first.",
                        "предупреждение показано")
        # [+]: очко потрачено, кнопки обновились.
        win._on_plus_pressed("str")
        await _frames(1)
        Assert.assert_eq(ervin.free_stat_points, 0, "unspent 0 после [+]")
        Assert.assert_eq(ervin.str, 22, "str 22 после [+]")
        Assert.assert_false(done_btn.disabled, "Готово активен при unspent=0")
        Assert.assert_true(plus_str.disabled, "[+] disabled при unspent=0")
        Assert.assert_eq(String(win._points_label.text), "Attribute points: 0",
                        "счётчик очков обновлён (locale=en)")
        # Закрытие: «Готово» -> close -> ModalStack очищен.
        done_btn.emit_signal("pressed")
        await _frames(2)
        Assert.assert_false(is_instance_valid(win) and win.is_inside_tree(), "окно закрыто и удалено")
        Assert.assert_false(ModalStack.is_any_open(), "ModalStack пуст после закрытия")
        Assert.end_case()
        _set_mode("auto")


func _send_action(action_name: String) -> void:
        var ev := InputEventAction.new()
        ev.action = action_name
        ev.pressed = true
        Input.parse_input_event(ev)
