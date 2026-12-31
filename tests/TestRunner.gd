# TestRunner — headless-раннер тестов P4.5 (реальный Godot 4.7.2).
# ЗАПУСК (зафиксировано в docs/TESTING.md):
#   godot --headless res://tests/TestRunner.tscn
# Почему сцена, а не --script: в режиме --script автозагрузки НЕ создаются
# (проверено зондом на 4.7.2: root пуст) — тестам нужны Events/DB/Game/Settings.
# Сцена запускается как стартовая — autoload в project.godot работают штатно.
# Exit code: 0 — все зелёные, 1 — есть провалы (для CI/скриптов).
extends Node

const MODULES: Array[String] = [
        "res://tests/test_determinism.gd",
        "res://tests/test_modal_stack.gd",
        "res://tests/test_stats_formula.gd",
        "res://tests/test_items_data.gd",
        "res://tests/test_inventory.gd",
        "res://tests/test_equipment.gd",
        "res://tests/test_save_load.gd",
        "res://tests/test_time.gd",
        "res://tests/test_settings.gd",
        "res://tests/test_esc_hierarchy.gd",
        "res://tests/test_blackbox.gd",
        "res://tests/test_fixtures.gd",
        # P5: локации/автосейв, день/ночь, карты/компас, NPC/животные, BLOCK 0 бары.
        "res://tests/test_p5_locations.gd",
        "res://tests/test_p5_daynight.gd",
        "res://tests/test_p5_maps.gd",
        "res://tests/test_p5_npc_animals.gd",
        "res://tests/test_stats_ui.gd",
        # P6: данные врагов/заклинаний, combatant/очередь, формулы, ИИ, бой, баланс.
        "res://tests/test_p6_enemy_data.gd",
        "res://tests/test_p6_combatant_queue.gd",
        "res://tests/test_p6_formulas.gd",
        "res://tests/test_p6_ai.gd",
        "res://tests/test_p6_battle.gd",
        # P7: заклинания/книга, алхимия, торговля, статусы, бой-заклинания,
        # изучение у мага, BLOCK 0 микрофиксы.
        "res://tests/test_p7_spells_data.gd",
        "res://tests/test_p7_spellbook.gd",
        "res://tests/test_p7_alchemy.gd",
        "res://tests/test_p7_trade.gd",
        "res://tests/test_p7_statuses.gd",
        "res://tests/test_p7_battle_spells.gd",
        "res://tests/test_p7_learn_spell.gd",
        "res://tests/test_p7_microfixes.gd",
        # P8: квесты/диалоги-ветвления/журнал (+ окна, метки, микрофиксы P7).
        "res://tests/test_p8_quests_data.gd",
        "res://tests/test_p8_dialogue_data.gd",
        "res://tests/test_p8_quest_start.gd",
        "res://tests/test_p8_quest_progress.gd",
        "res://tests/test_p8_quest_complete.gd",
        "res://tests/test_p8_dialogue_conditions.gd",
        "res://tests/test_p8_dialogue_actions.gd",
        "res://tests/test_p8_journal.gd",
        "res://tests/test_p8_save_load_quests.gd",
        "res://tests/test_p8_quest_hooks_battle.gd",
        "res://tests/test_p8_quest_hooks_dialogue.gd",
        "res://tests/test_p8_all_quests_completable.gd",
        "res://tests/test_p8_microfixes.gd",
        "res://tests/test_p8_windows.gd",
        # P9: лагерь/формация в бою/полировка (журнал-время, F1, меню, интро).
        "res://tests/test_p9_camp.gd",
        "res://tests/test_p9_formation.gd",
        "res://tests/test_p9_polish.gd",
        # P10: локализация (EN/RU) — английские ассерты старых модулей зелёны
        # за счёт locale=en ниже; русский покрывается test_p10_loc.gd.
        "res://tests/test_p10_loc.gd",
        # P11: боевые способности/статусы, ИИ+позиционирование, скорость/авто/UX.
        "res://tests/test_p11_abilities.gd",
        "res://tests/test_p11_ai_positioning.gd",
        "res://tests/test_p11_speed_auto_ux.gd",
        # P12: прокачка/перки (BLOCK 1 очки, BLOCK 2 перки, BLOCK 3 карьера).
        "res://tests/test_p12_points.gd",
        "res://tests/test_p12_perks.gd",
        "res://tests/test_p12_career.gd",
        # P13: QoL 2.0 — модули добавляются по мере блоков (каждый коммит зелёный).
        "res://tests/test_p13_block0.gd",
        "res://tests/test_p13_inventory_qol.gd",
        "res://tests/test_p13_fast_travel.gd",
        "res://tests/test_p13_auto_consume.gd",
        "res://tests/test_p13_keybinds.gd",
        "res://tests/test_p13_ui_scale.gd",
]


func _ready() -> void:
        # Ждём конец setup дерева: в первый кадр root занят add_child'ом сцены —
        # прямые add_child в root из тестов падают (проверено на 4.7.2).
        await get_tree().process_frame
        print("[TestRunner] Godot %s, headless=%s" % [
                Engine.get_version_info()["string"], str(DisplayServer.get_name() == "headless"),
        ])
        # Инструмент перегенерации фикстур (P4.6): прогон с "-- --regen-fixtures"
        # пишет res://tests/fixtures/*.json и выходит. Сцена, а не --script:
        # в режиме --script autoload НЕ грузятся — FixtureTool не скомпилируется
        # (Identifier not found: Game, проверено P4.5/P5).
        # P10: тесты (и перегенерация фикстур) гоняются при locale=en — 200+
        # существующих ассертов с английскими строками остаются зелёными БЕЗ
        # правок. Прямая запись в values (без emit/save — Settings-тесты и
        # debounce не задеты). ДО ветки regen-fixtures: фикстуры — английский канон.
        Settings.values["locale"] = "en"
        if OS.get_cmdline_user_args().has("--regen-fixtures"):
                var generated: Array = FixtureTool.generate_all(true)
                print("[TestRunner] --regen-fixtures: перегенерировано %d фикстур" % generated.size())
                await get_tree().process_frame
                get_tree().quit(0)
                return
        _check_all_scripts_compile()
        _test_cli_seed_if_present()
        for path in MODULES:
                var script: Variant = load(path)
                # can_instantiate(): load() может вернуть ресурс даже при parse error —
                # .new() на таком скрипте ломает корутину и прогон зависает (P4.6).
                if script == null or not (script is GDScript and (script as GDScript).can_instantiate()):
                        Assert.begin_case("module %s loads" % path)
                        Assert.fail("load() вернул null или неинстанцируемый GDScript — скрипт не компилируется")
                        Assert.end_case()
                        continue
                # Изоляция: свежее состояние игры перед каждым модулем (требование промпта).
                Game.new_game()
                var module: Variant = script.new()
                await module.run_all()
                module = null  # модули RefCounted — free() запрещён, отпускаем ссылку
        _print_summary()
        # Финальный кадр, чтобы очередь queue_free из модулей отработала без шума.
        await get_tree().process_frame
        get_tree().quit(1 if Assert.total_failed > 0 else 0)


## CLI-детерминизм (P4.6): прогон с "-- --seed=777" проверяет, что Game применил
## seed из OS.get_cmdline_user_args(). Первый randf печатается в известном
## формате — агент/CI сравнивает значения ДВУХ прогонов между собой.
## Без --seed кейс пропускается (обычный прогон не должен требовать аргументов).
func _test_cli_seed_if_present() -> void:
        var expected := -1
        for arg in OS.get_cmdline_user_args():
                var text := String(arg)
                if text.begins_with("--seed=") and text.trim_prefix("--seed=").is_valid_int():
                        expected = int(text.trim_prefix("--seed="))
        if expected < 0:
                return
        Assert.begin_case("determinism: CLI --seed=%d применён Game.new_game()" % expected)
        Game.new_game()  # без аргумента — seed обязан прийти из командной строки
        Assert.assert_eq(Game._seed_applied, expected, "_seed_applied == %d" % expected)
        var first: float = Game.rng.randf()
        print("[CLI_SEED] first_randf=%.12f (seed %d)" % [first, expected])
        # Стабильность внутри одного прогона: повторная new_game с тем же CLI-seed
        # даёт то же первое значение.
        Game.new_game()
        var second: float = Game.rng.randf()
        Assert.assert_approx(second, first, 1e-9, "повторный new_game() с тем же CLI-seed — то же первое randf")
        Assert.end_case()


## Обёртка фикстур для читаемости кейсов (реальная логика — tests/FixtureTool.gd).
func load_fixture(name: String) -> bool:
        return FixtureTool.load_fixture(name)


## Все .gd проекта (scripts + tests) обязаны грузиться в контексте проекта —
## это полный аналог «27 скриптов парсятся реальным Godot» из промпта.
func _check_all_scripts_compile() -> void:
        Assert.begin_case("all_project_scripts_compile_in_real_godot")
        var bad: Array[String] = []
        for dir_path in ["res://scripts", "res://tests"]:
                _scan_gd(dir_path, bad)
        Assert.assert_true(bad.is_empty(), "не компилируются: %s" % ", ".join(bad))
        print("[TestRunner] сканирование scripts/ + tests/ — всего .gd: %d, сломанных: %d" % [
                _scanned_count, bad.size(),
        ])
        Assert.end_case()


var _scanned_count: int = 0


func _scan_gd(dir_path: String, bad: Array[String]) -> void:
        var dir := DirAccess.open(dir_path)
        if dir == null:
                Assert.fail("каталог не открыт: %s" % dir_path)
                return
        dir.list_dir_begin()
        var name := dir.get_next()
        while name != "":
                var full := dir_path.path_join(name)
                if dir.current_is_dir():
                        _scan_gd(full, bad)
                elif name.get_extension() == "gd":
                        _scanned_count += 1
                        var loaded: Variant = load(full)
                        var broken := loaded == null
                        # load() может вернуть ресурс даже при parse error — проверяем валидность:
                        # у сломанного скрипта can_instantiate() == false (поймано на esc-модуле).
                        if loaded is GDScript and not (loaded as GDScript).can_instantiate():
                                broken = true
                        if broken:
                                bad.append(full)
                name = dir.get_next()
        dir.list_dir_end()


func _print_summary() -> void:
        print("")
        print("SUMMARY: %d/%d passed, %d failed" % [
                Assert.total_passed, Assert.total_passed + Assert.total_failed, Assert.total_failed,
        ])
        if not Assert.all_failure_lines.is_empty():
                print("----- провалы -----")
                for line in Assert.all_failure_lines:
                        print("  * %s" % line)
