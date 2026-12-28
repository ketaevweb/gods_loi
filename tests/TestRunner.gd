# TestRunner — headless-раннер тестов P4.5 (реальный Godot 4.7.2).
# ЗАПУСК (зафиксировано в docs/TESTING.md):
#   godot --headless res://tests/TestRunner.tscn
# Почему сцена, а не --script: в режиме --script автозагрузки НЕ создаются
# (проверено зондом на 4.7.2: root пуст) — тестам нужны Events/DB/Game/Settings.
# Сцена запускается как стартовая — autoload в project.godot работают штатно.
# Exit code: 0 — все зелёные, 1 — есть провалы (для CI/скриптов).
extends Node

const MODULES: Array[String] = [
        "res://tests/test_modal_stack.gd",
        "res://tests/test_stats_formula.gd",
        "res://tests/test_items_data.gd",
        "res://tests/test_inventory.gd",
        "res://tests/test_equipment.gd",
        "res://tests/test_save_load.gd",
        "res://tests/test_time.gd",
        "res://tests/test_settings.gd",
        "res://tests/test_esc_hierarchy.gd",
]


func _ready() -> void:
        # Ждём конец setup дерева: в первый кадр root занят add_child'ом сцены —
        # прямые add_child в root из тестов падают (проверено на 4.7.2).
        await get_tree().process_frame
        print("[TestRunner] Godot %s, headless=%s" % [
                Engine.get_version_info()["string"], str(DisplayServer.get_name() == "headless"),
        ])
        _check_all_scripts_compile()
        for path in MODULES:
                var script: Variant = load(path)
                if script == null:
                        Assert.begin_case("module %s loads" % path)
                        Assert.fail("load() вернул null — скрипт не компилируется")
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
