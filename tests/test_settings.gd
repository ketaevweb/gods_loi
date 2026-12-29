# test_settings.gd — Settings (P9-версия): debounce 250 мс — 5 set_value подряд
# НЕ пишут файл; flush() пишет немедленно; повторный flush — false; значение
# в user://settings.json читается load_settings().
# P10: values.clear() возвращает locale к DEFAULTS — сохраняем входную locale
# в член класса и восстанавливаем ПОСЛЕ каждого clear() и в конце модуля
# (модули после бегут при той же locale, что выставил TestRunner).
extends RefCounted

var _saved_locale: String = "en"


func run_all() -> void:
        _saved_locale = String(Settings.get_value("locale"))
        _test_debounce_semantics()
        _test_settings_roundtrip()
        Settings.values["locale"] = _saved_locale


func _test_debounce_semantics() -> void:
        Assert.begin_case("settings: debounce — 5 set_value подряд -> файл не тронут, flush пишет")
        # Чистый старт: удалить файл настроек и восстановить DEFAULTS в памяти
        # (locale держим явно — clear() возвращает её к DEFAULTS "ru").
        if FileAccess.file_exists(Settings.SETTINGS_PATH):
                DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.SETTINGS_PATH))
        Settings.values.clear()
        Settings.values["locale"] = _saved_locale
        # 5 set_value подряд: файл НЕ появляется (debounce держит запись).
        for i in range(5):
                Settings.set_value("vol_music", 0.5)
        Assert.assert_false(FileAccess.file_exists(Settings.SETTINGS_PATH),
                        "файл не записан до flush (debounce)")
        # flush: немедленная запись; повторный flush — false (нечего писать).
        Assert.assert_true(Settings.flush(), "flush() записал отложенное")
        Assert.assert_true(FileAccess.file_exists(Settings.SETTINGS_PATH), "файл появился после flush")
        Assert.assert_false(Settings.flush(), "повторный flush — false")
        Assert.end_case()


func _test_settings_roundtrip() -> void:
        Assert.begin_case("settings: set_value -> файл -> load_settings -> значение прочитано")
        Settings.values.clear()
        Settings.values["locale"] = _saved_locale
        Settings.set_value("vol_music", 0.5)
        Settings.flush()
        Settings.values.clear()
        Assert.assert_true(Settings.load_settings(), "load_settings: файл существует и валиден")
        Settings.values["locale"] = _saved_locale
        Assert.assert_approx(float(Settings.get_value("vol_music")), 0.5, 0.001,
                        "после load_settings 0.5")
        Assert.end_case()
