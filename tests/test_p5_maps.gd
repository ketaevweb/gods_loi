# test_p5_maps.gd — карты и компас (P5, блок 4): компас вращается по yaw,
# заметки локальной карты живут в world_flags и переносятся save/load,
# карта мира — открытые локации + unlock + сериализация.
extends RefCounted


func run_all() -> void:
        await _test_compass_rotation()
        await _test_local_map_notes()
        await _test_world_map_unlocked()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


## Компас: yaw=0 -> N в центре; yaw=+PI/2 (взгляд на запад) -> N уходит вправо.
func _test_compass_rotation() -> void:
        Assert.begin_case("p5_maps: компас — heading и смещение румбов")
        var compass := Compass.new()
        Engine.get_main_loop().root.add_child(compass)
        await _frames(1)
        compass.player_yaw = 0.0
        Assert.assert_approx(compass.heading(), 0.0, 0.0001, "yaw=0 -> heading 0 (север)")
        Assert.assert_approx(compass.marker_offset(0.0), 0.0, 0.0001, "N в центре")
        compass.player_yaw = PI * 0.5
        Assert.assert_approx(compass.heading(), -PI * 0.5, 0.0001, "yaw=+PI/2 -> взгляд на запад")
        Assert.assert_approx(compass.marker_offset(0.0), PI * 0.5, 0.0001,
                        "N сместился вправо (+PI/2)")
        Assert.assert_approx(compass.marker_offset(-PI * 0.5), 0.0, 0.0001,
                        "W в центре (мы смотрим на запад)")
        # Обёртка: yaw = 3*PI (эквивалент PI).
        compass.player_yaw = PI * 3.0
        Assert.assert_approx(compass.heading(), -PI, 0.0001, "heading обёрнут в -PI..PI")
        compass.queue_free()
        await _frames(1)
        Assert.end_case()


## Заметки (Alt+M): _add_note -> world_flags; save/load -> заметка на месте.
func _test_local_map_notes() -> void:
        Assert.begin_case("p5_maps: заметки локальной карты — world_flags + сейв")
        LocationManager.parent = Engine.get_main_loop().root
        Game.new_game(12345)
        LocationManager.enter_location("castle", false)
        await _frames(2)
        var window := LocalMapWindow.new()
        Engine.get_main_loop().root.add_child(window)
        ModalStack.push(window)
        await _frames(1)
        Assert.assert_true(ModalStack.top() == window, "LocalMapWindow — верх стека")
        window._add_note(Vector2(5.0, 7.0), "Treasure near gate")
        var notes: Variant = Game.world_flags.get("local_map_notes", {}).get("castle", [])
        Assert.assert_eq(notes.size(), 1, "заметка в world_flags")
        if notes.size() == 1:
                Assert.assert_eq(String(notes[0].get("text", "")), "Treasure near gate", "текст заметки")
        # Roundtrip через сейв/лоад.
        Assert.assert_true(SaveSystem.save_slot(2), "save_slot(2)")
        Game.world_flags = {}
        Assert.assert_true(SaveSystem.load_slot(2), "load_slot(2)")
        notes = Game.world_flags.get("local_map_notes", {}).get("castle", [])
        Assert.assert_eq(notes.size(), 1, "заметка пережила save/load")
        # Тумблер Traders/Persons не падает и меняет состояние.
        window._on_toggle_persons()
        window._on_toggle_persons()
        # Закрытие через _close() (тот же путь, что Esc).
        window._close()
        await _frames(1)
        Assert.assert_false(ModalStack.is_any_open(), "карта закрылась (стек пуст)")
        SaveSystem.delete_slot(2)
        LocationManager.current_scene = null
        LocationManager.parent = null
        for child in Engine.get_main_loop().root.get_children():
                if child is LocationScene or child is LocalMapWindow:
                        child.queue_free()
        await _frames(2)
        Assert.end_case()


## Карта мира: new_game -> castle/forest открыты; unlock добавляет id;
## сериализация через world_flags; клик по локации НЕ телепортирует (решение P5).
func _test_world_map_unlocked() -> void:
        Assert.begin_case("p5_maps: карта мира — open список и сериализация")
        LocationManager.parent = Engine.get_main_loop().root
        Game.new_game(12345)
        Assert.assert_true(LocationManager.is_unlocked("castle"), "castle открыт с New Game")
        Assert.assert_true(LocationManager.is_unlocked("forest"),
                        "forest открыт (решение P5: обе локации для тестирования)")
        LocationManager.unlock_location("dungeon_test")
        Assert.assert_true(LocationManager.is_unlocked("dungeon_test"), "unlock_location добавил id")
        # Сериализация через Game.serialize (world_flags).
        var saved := Game.serialize()
        var flags_copy: Variant = saved.get("world_flags", {}).get("unlocked_locations", [])
        Assert.assert_eq(flags_copy.size(), 3, "3 открытых локации в сейве")
        # Загрузка обратно.
        Game.deserialize(saved)
        Assert.assert_true(LocationManager.is_unlocked("dungeon_test"),
                        "список восстановился из world_flags")
        # enter_location синхронизирует список из флагов: мусор в manager-списке
        # (например, после сбоя) затирается источником истины.
        LocationManager.unlocked_locations.append("stale_id")
        LocationManager.enter_location("castle", false)
        await _frames(2)
        Assert.assert_false(LocationManager.is_unlocked("stale_id"),
                        "после enter список пересинхронизирован из world_flags (stale_id убран)")
        Assert.assert_true(LocationManager.is_unlocked("dungeon_test"),
                        "открытость из флагов сохранена")
        LocationManager.current_scene = null
        LocationManager.parent = null
        for child in Engine.get_main_loop().root.get_children():
                if child is LocationScene:
                        child.queue_free()
        await _frames(2)
        Assert.end_case()
