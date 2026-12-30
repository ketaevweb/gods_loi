# test_p7_microfixes.gd — БЛОК 0 (промпт 5.1 test_p7_microfixes):
# 0.1 геометрия баров (единая фиксированная ширина в StatsWindow, ratio 1.0),
# 0.3 HUD-текст 2 строки + status-line в PartyHUD (не перекрывает компас),
# 0.4 P4-предметы в сундуке (castle: 0 ground_items, сундук с лутом, открытие
#     с world_flags-персистентностью),
# 0.5 spawn_yaw/spawn_pitch применяются при смене локации,
# + данные торговли/локаций P7 (trader_id у NPC, spawn-поля в JSON).
extends RefCounted

var _world: Node = null


func run_all() -> void:
        _test_stats_window_bar_geometry()
        _test_hud_two_lines()
        _test_party_hud_status_line()
        _test_castle_items_in_chest()
        _test_chest_open_persists()
        _test_spawn_yaw_applied()
        # ФИКС P12: мир из _test_hud_two_lines/_test_spawn_yaw_applied жил до
        # конца ПРОГОНА и слушал Events.level_up — с P12 (manual mode) он открывал
        # LevelUpWindow «за кадром» и ломал изоляцию следующих модулей
        # (ModalStack не пуст). Освобождаем мир в конце модуля.
        if _world != null and is_instance_valid(_world):
                _world.queue_free()
                await _frames(2)
        _world = null


func _test_stats_window_bar_geometry() -> void:
        Assert.begin_case("p7_microfixes: бары StatsWindow — единая ширина 200px, ratio 1.0 при full HP")
        Game.new_game(12345)
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        var window: Node = (load("res://scripts/ui/StatsWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(window)
        ModalStack.push(window)
        await _frames(3)
        Assert.assert_eq(float(window.BAR_WIDTH), 200.0, "константа BAR_WIDTH == 200")
        var bars: Array[ProgressBar] = [window._xp_bar, window._hp_bar, window._mp_bar,
                        window._food_bar, window._water_bar]
        var widths := {}
        for bar in bars:
                Assert.assert_false((bar.size_flags_horizontal & Control.SIZE_EXPAND) != 0,
                                "бар не растягивается контейнером (SHRINK_BEGIN)")
                widths[bar] = bar.size.x
                Assert.assert_approx(bar.size.x, 200.0, 2.0, "ширина бара 200px (фактическая после layout)")
        Assert.assert_approx(window._hp_bar.value, 1.0, 0.0001,
                        "полный HP -> ratio 1.0 (Ervin 183/183)")
        Assert.assert_approx(window._mp_bar.value, 1.0, 0.0001, "полная мана -> ratio 1.0")
        Assert.assert_approx(window._food_bar.value, 0.65, 0.001, "Food 65% -> 0.65")
        Assert.assert_approx(window._water_bar.value, 0.88, 0.001, "Water 88% -> 0.88")
        # Одна x-координата начала (подпись 100px + 8px у всех строк).
        var x_first: float = (window._xp_bar.get_parent() as Control).position.x + (window._xp_bar as ProgressBar).position.x
        for bar in [window._hp_bar, window._mp_bar, window._food_bar, window._water_bar]:
                var row := bar.get_parent() as Control
                var col := row.get_parent() as Control
                var x: float = col.position.x + row.position.x + bar.position.x
                Assert.assert_approx(x, x_first, 2.0, "все бары начинаются на одной x")
        ModalStack.pop()
        await _frames(2)
        Assert.end_case()


func _test_hud_two_lines() -> void:
        Assert.begin_case("p7_microfixes: HUD — ровно 2 строки, не достаёт до компаса")
        Game.new_game(12345)
        _world = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(_world)
        await _frames(4)
        var label: Label = _world._hud_label
        Assert.assert_not_null(label, "HUD label существует")
        var lines := label.text.split("\n")
        Assert.assert_eq(lines.size(), 2, "ровно 2 строки HUD")
        var compass: Compass = _world._compass
        Assert.assert_not_null(compass, "компас существует")
        # Компас — правый верх (layer 2). Ширина строки подсказок должна быть
        # меньше расстояния до x-начала компаса (1280 - ширина компаса).
        var font: Font = label.get_theme_font("font")
        var longest := 0.0
        for line in lines:
                longest = maxf(longest, font.get_string_size(String(line),
                                HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
        var compass_left: float = 1280.0 - float(Compass.PANEL_SIZE.x)
        Assert.assert_true(16.0 + longest < compass_left,
                        "строки HUD (%.0fpx) короче x компаса (%.0fpx) — не перекрывают" % [
                                        16.0 + longest, compass_left])
        Assert.end_case()


func _test_party_hud_status_line() -> void:
        Assert.begin_case("p7_microfixes: PartyHUD — строка «локация | время | золото»")
        var hud: Node = (load("res://scripts/ui/PartyHUD.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(hud)
        await _frames(2)
        var text := String(hud._gold_label.text)
        Assert.assert_true(text.contains("Castle"), "строка содержит локацию Castle")
        Assert.assert_true(text.contains("Gold"), "строка содержит Gold")
        Assert.assert_true(text.contains("день"), "строка содержит время/день")
        hud.queue_free()
        await _frames(1)
        Assert.end_case()


func _test_castle_items_in_chest() -> void:
        Assert.begin_case("p7_microfixes: BLOCK 0.4 — P4-предметы в сундуке, земля чиста")
        var castle := DB.get_location("castle")
        Assert.assert_true((castle.get("ground_items", []) as Array).is_empty(),
                        "castle: ground_items пуст (P4-набор убран)")
        var chests: Array = castle.get("chests", [])
        Assert.assert_eq(chests.size(), 1, "castle: 1 сундук в данных")
        if chests.size() > 0:
                var loot: Array = chests[0].get("items", [])
                var ids: Array[String] = []
                for entry in loot:
                        ids.append(String(entry.get("item_id", "")))
                Assert.assert_true(ids.has("iron_dagger"), "в сундуке iron_dagger")
                Assert.assert_true(ids.has("minor_heal_potion"), "в сундуке minor_heal_potion")
                Assert.assert_true(ids.has("bread"), "в сундуке bread")
        var scene := LocationManager.current_scene
        Assert.assert_not_null(scene, "локация замка построена")
        Assert.assert_eq(scene.chests_spawned.size(), 1, "сундук заспавнен в сцене")
        var ground_count: int = Engine.get_main_loop().root.get_tree().get_nodes_in_group("ground_items").size()
        Assert.assert_eq(ground_count, 0, "0 GroundItem в сцене")
        Assert.end_case()


func _test_chest_open_persists() -> void:
        Assert.begin_case("p7_microfixes: сундук — открытие, лут, world_flags персистентность")
        Game.world_flags.erase("chests_opened")
        var scene := LocationManager.current_scene
        Assert.assert_not_null(scene, "сцена замка")
        var chest: Chest = scene.chests_spawned[0]
        Assert.assert_false(chest.opened, "сундук закрыт")
        var ch := Game.get_active_character()
        var dagger_before := ch.inventory.count_item("iron_dagger")
        var lost := chest.open_for(ch)
        Assert.assert_eq(lost.size(), 0, "весь лут поместился")
        Assert.assert_true(chest.opened, "сундук открыт")
        Assert.assert_eq(ch.inventory.count_item("iron_dagger"), dagger_before + 1, "dagger в сумке")
        var flags: Array = Game.world_flags.get("chests_opened", [])
        Assert.assert_true(flags.has("castle#castle_storage"), "флаг chests_opened записан")
        # Персистентность через serialize/deserialize.
        var snapshot := Game.serialize()
        Game.deserialize(snapshot)
        Assert.assert_true((Game.world_flags.get("chests_opened", []) as Array).has("castle#castle_storage"),
                        "флаг пережил serialize/deserialize")
        var scene2 := LocationManager.enter_location("castle", true)
        Assert.assert_true(scene2, "enter_location (без автосейва)")
        await _frames(2)
        var chest2 := LocationManager.current_scene.chests_spawned[0]
        Assert.assert_true(chest2.opened, "перестроенный сундук остаётся открытым (по флагу)")
        var bread_before := Game.get_active_character().inventory.count_item("bread")
        chest2.open_for(Game.get_active_character())
        Assert.assert_eq(Game.get_active_character().inventory.count_item("bread"), bread_before,
                        "повторное открытие НЕ даёт лут")
        Game.world_flags.erase("chests_opened")
        Assert.end_case()


func _test_spawn_yaw_applied() -> void:
        Assert.begin_case("p7_microfixes: BLOCK 0.5 — spawn_yaw/spawn_pitch применяются при входе")
        var castle := DB.get_location("castle")
        Assert.assert_true(castle.has("spawn_yaw") and castle.has("spawn_pitch"),
                "locations.json содержит spawn_yaw/spawn_pitch")
        Assert.assert_approx(float(castle.get("spawn_yaw", 99.0)), 0.0, 0.001,
                        "castle yaw 0 (вид на ворота/фонари)")
        Assert.assert_approx(float(castle.get("spawn_pitch", 99.0)), -0.06, 0.001,
                        "castle pitch -0.06 (лёгкий наклон вниз)")
        # Повернуть мир в лес и обратно: yaw применяется из данных локации.
        _world._yaw = 2.5
        _world._pitch = 0.5
        LocationManager.enter_location("forest", true)
        await _frames(3)
        Assert.assert_approx(_world._yaw, 0.0, 0.001, "лес: yaw сброшен на spawn_yaw (0.0)")
        Assert.assert_approx(_world._pitch, -0.06, 0.001, "лес: pitch из данных")
        LocationManager.enter_location("castle", true)
        await _frames(2)
        Assert.end_case()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().root.get_tree().process_frame
