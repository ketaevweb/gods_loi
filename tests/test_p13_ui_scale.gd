# test_p13_ui_scale.gd — P13 BLOCK 5: UI SCALE (accessibility).
# ui_scale 0.75/1.0/1.25/1.5 — Window.content_scale_factor применяется через
# Settings.apply_all(); невалидное значение (2.0) — отказ: сброс к 1.0
# (решение P13); save/load переживает; регрессия: 1.0 — как было.
extends RefCounted


func run_all() -> void:
        await _frames(2)
        _test_scale_values()
        _test_invalid_rejected()
        _test_save_load()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _test_scale_values() -> void:
        Assert.begin_case("p13_ui_scale: 0.75/1.0/1.25/1.5 — content_scale_factor меняется")
        for value in Settings.UI_SCALE_VALUES:
                Settings.set_value("ui_scale", float(value))
                Settings.apply_all()
                Assert.assert_true(absf(Engine.get_main_loop().root.content_scale_factor - float(value)) < 0.001,
                                "ui_scale %.2f -> content_scale_factor %.2f" % [float(value), Engine.get_main_loop().root.content_scale_factor])
        # Регрессия: возврат к 1.0 — как было.
        Settings.set_value("ui_scale", 1.0)
        Settings.apply_all()
        Assert.assert_true(absf(Engine.get_main_loop().root.content_scale_factor - 1.0) < 0.001, "1.0 — как было")
        Assert.end_case()


func _test_invalid_rejected() -> void:
        Assert.begin_case("p13_ui_scale: невалидное 2.0 -> отказ, сброс к 1.0 (решение P13)")
        Settings.set_value("ui_scale", 2.0)
        Settings.apply_all()
        Assert.assert_true(absf(Engine.get_main_loop().root.content_scale_factor - 1.0) < 0.001,
                        "content_scale_factor = 1.0 (отказ, не clamp)")
        Assert.assert_eq(float(Settings.get_value("ui_scale")), 1.0, "values сброшено к 1.0")
        Assert.end_case()


func _test_save_load() -> void:
        Assert.begin_case("p13_ui_scale: save/load — 1.25 переживает")
        Settings.set_value("ui_scale", 1.25)
        Assert.assert_true(Settings.save_settings(), "settings.json записан")
        Assert.assert_true(Settings.load_settings(), "settings.json прочитан")
        Settings.apply_all()
        Assert.assert_true(absf(Engine.get_main_loop().root.content_scale_factor - 1.25) < 0.001,
                        "1.25 применён после «перезапуска»")
        Settings.set_value("ui_scale", 1.0)
        Settings.apply_all()
        Settings.save_settings()
        Assert.end_case()
