# test_p5_daynight.gd — формулы дня/ночи (P5, блок 3) и time_locked.
# Формулы чистые — проверяем конкретные часы из документации DayNight.
extends RefCounted


func run_all() -> void:
        await _test_formulas()
        await _test_advance_time_locked()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _test_formulas() -> void:
        Assert.begin_case("p5_daynight: формулы (06:00 рассвет / 12:00 полдень / 23:00 ночь)")
        # Прогресс светового дня.
        Assert.assert_approx(DayNight.day_progress(360), 0.0, 0.0001, "06:00 -> day_p 0")
        Assert.assert_approx(DayNight.day_progress(720), 0.5, 0.0001, "12:00 -> day_p 0.5")
        Assert.assert_approx(DayNight.day_progress(1080), 1.0, 0.0001, "18:00 -> day_p 1.0")
        # Солнце: рассвет -20°, полдень -90° (зенит).
        Assert.assert_approx(DayNight.sun_rotation_x(360), deg_to_rad(-20.0), 0.001,
                        "06:00 -> sun.rotation.x -20°")
        Assert.assert_approx(DayNight.sun_rotation_x(720), deg_to_rad(-90.0), 0.001,
                        "12:00 -> sun.rotation.x -90° (зенит)")
        # Энергия: рассвет 0.8, полдень 1.0, ночь 0.15.
        Assert.assert_approx(DayNight.sun_energy(360), 0.8, 0.001, "06:00 -> energy 0.8")
        Assert.assert_approx(DayNight.sun_energy(720), 1.0, 0.001, "12:00 -> energy 1.0")
        Assert.assert_approx(DayNight.sun_energy(1380), 0.15, 0.001, "23:00 -> energy 0.15 (ночь)")
        # Цвета: рассвет тёплый оранжевый, ночь тёмно-синяя.
        var dawn := DayNight.sun_color(360)
        Assert.assert_true(dawn.r > 0.9 and dawn.g < 0.8, "06:00 солнце оранжевое (g<0.8)")
        var noon := DayNight.sun_color(720)
        Assert.assert_approx(noon.r, 1.0, 0.001, "полдень: r=1.0")
        var night := DayNight.sun_color(1380)
        Assert.assert_true(night.b > night.r, "ночь: синий доминирует")
        # Ambient: день ярче, ночь темно-синяя с энергией 0.3.
        Assert.assert_approx(DayNight.ambient_energy(720), 1.0, 0.001, "полдень ambient 1.0")
        Assert.assert_approx(DayNight.ambient_energy(1380), 0.3, 0.001, "ночь ambient 0.3")
        var ambient_night := DayNight.ambient_color(1380)
        Assert.assert_true(ambient_night.b > ambient_night.r, "ночь: ambient синий")
        Assert.end_case()

        Assert.begin_case("p5_daynight: apply() ставит значения на реальные узлы")
        # Чистые DirectionalLight3D/Environment/OmniLight3D без сцены — apply не требует дерева.
        var sun := DirectionalLight3D.new()
        var env := Environment.new()
        var lamp := OmniLight3D.new()
        var lamps: Array[OmniLight3D] = [lamp]
        # Полдень: energy 1.0, лампы выключены (день).
        DayNight.apply(sun, env, lamps, 720)
        Assert.assert_approx(sun.light_energy, 1.0, 0.001, "apply 12:00: energy 1.0")
        Assert.assert_false(lamp.visible, "apply день: фонарь выключен")
        # 23:00: energy 0.15, лампы включены.
        DayNight.apply(sun, env, lamps, 1380)
        Assert.assert_approx(sun.light_energy, 0.15, 0.001, "apply 23:00: energy 0.15")
        Assert.assert_true(lamp.visible, "apply ночь: фонарь включён")
        Assert.assert_approx(env.ambient_light_energy, 0.3, 0.001, "apply ночь: ambient 0.3")
        sun.free()
        env.free()
        lamp.free()
        Assert.end_case()


## time_locked (решение P5): на закрытой локации advance_time не двигает время.
func _test_advance_time_locked() -> void:
        Assert.begin_case("p5_daynight: time_locked локация останавливает время")
        Game.new_game(12345)
        var before := Game.time_minutes
        var before_day := Game.day
        # Ручная сцена без builder-геометрии — только флаг time_locked.
        var scene := LocationScene.new()
        var data := LocationData.new()
        data.id = "dungeon_test"
        data.time_locked = true
        scene.location_data = data
        Engine.get_main_loop().root.add_child(scene)
        await _frames(1)
        LocationManager.current_scene = scene
        Game.advance_time(60)
        Assert.assert_eq(Game.time_minutes, before, "время не двигается (time_locked)")
        Assert.assert_eq(Game.day, before_day, "день не меняется")
        # Обычная сцена — время идёт.
        LocationManager.current_scene = null
        scene.queue_free()
        await _frames(1)
        Game.advance_time(60)
        Assert.assert_true(Game.time_minutes != before, "без сцены время идёт")
        Assert.end_case()
