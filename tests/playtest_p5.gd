# playtest_p5.gd — полный флоу P5 (блок 7.2 промпта): New Game -> замок
# (autosave) -> NPC/диалог -> выход в лес (переход + autosave) -> Alt+M ->
# Alt+W -> F12×13 (19:00, ночное освещение) -> животное -> save/load.
# Ввод — РЕАЛЬНЫЕ InputEventAction через Input.parse_input_event (P4.5 probe).
# Мир — настоящий WorldRoot (как после New Game в Main).
extends RefCounted


func run_all() -> void:
        Assert.begin_case("playtest_p5: new_game + enter castle + autosave создан")
        Game.new_game(12345)
        var world: Node = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(world)
        await _frames(4)
        Assert.assert_eq(Game.current_location, "castle", "стартовая локация castle")
        var scene := LocationManager.current_scene
        Assert.assert_not_null(scene, "LocationScene замка в дереве")
        Assert.assert_true(scene.is_inside_tree(), "сцена внутри дерева")
        Assert.assert_true(SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT),
                        "автосейв slot_0 создан (мануал p.7)")
        Assert.end_case()

        await _npc_dialogue_step(world)
        await _exit_transition_step(world)
        await _local_map_step(world)
        await _world_map_step(world)
        await _day_night_step(world, scene)
        await _animal_step(world)
        await _save_load_roundtrip_step(world)
        _cleanup(world)


# ---------- Шаги ----------

## 3. E рядом со стражником -> DialogueWindow; Esc закрывает (реальный ввод).
func _npc_dialogue_step(world: Node) -> void:
        Assert.begin_case("playtest_p5: interact со стражником -> диалог -> Esc")
        var scene := LocationManager.current_scene
        var guard: NPC = scene.npcs[0]
        world._player.global_position = guard.global_position + Vector3(1.0, 0.0, 0.5)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        Assert.assert_true(ModalStack.is_any_open(), "диалог открыт (стек не пуст)")
        var top := ModalStack.top()
        Assert.assert_true(top is DialogueWindow, "верх стека — DialogueWindow")
        Assert.assert_eq(String(top.npc_display_name), "Guard Marcus", "имя NPC в окне")
        _send_action("pause")  # Esc — реальный путь закрытия
        await _frames(3)
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл диалог")
        Assert.end_case()


## 4. E у выхода -> переход в лес + autosave обновлён.
func _exit_transition_step(_world: Node) -> void:
        Assert.begin_case("playtest_p5: exit в лес -> переход + autosave обновлён")
        var scene := LocationManager.current_scene
        var exit_def: Dictionary = scene.exits[0]
        var exit_pos: Vector3 = (exit_def["area"] as Area3D).global_position
        LocationManager.current_scene.player.global_position = exit_pos + Vector3(0.5, 0.0, 0.5)
        await _frames(2)
        var slot_before := _slot0_text()
        _send_action("interact")
        await _frames(4)
        Assert.assert_eq(Game.current_location, "forest", "перешли в лес")
        Assert.assert_eq(LocationManager.current_scene.location_data.id, "forest", "сцена леса")
        Assert.assert_true(_slot0_text() != slot_before, "autosave перезаписан при переходе")
        Assert.end_case()


## 5. Alt+M -> LocalMapWindow -> Esc.
func _local_map_step(_world: Node) -> void:
        Assert.begin_case("playtest_p5: Alt+M открывает локальную карту, Esc закрывает")
        _send_action("local_map")
        await _frames(3)
        var top := ModalStack.top()
        Assert.assert_true(top is LocalMapWindow, "верх стека — LocalMapWindow")
        _send_action("pause")
        await _frames(3)
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл локальную карту")
        Assert.end_case()


## 6. Alt+W -> WorldMapWindow -> Esc.
func _world_map_step(_world: Node) -> void:
        Assert.begin_case("playtest_p5: Alt+W открывает карту мира, Esc закрывает")
        _send_action("world_map")
        await _frames(3)
        var top := ModalStack.top()
        Assert.assert_true(top is WorldMapWindow, "верх стека — WorldMapWindow")
        Assert.assert_true(LocationManager.is_unlocked("forest"), "forest виден на карте мира")
        _send_action("pause")
        await _frames(3)
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл карту мира")
        Assert.end_case()


## 7. F12 ×13 -> 19:00+ -> ночь: солнце погасло; в замке фонари горят.
## (В лесу фонарей нет по locations.json — проверка фонарей после возврата
## в замок, попутно тестируем обратный переход.)
func _day_night_step(world: Node, _scene: Variant) -> void:
        Assert.begin_case("playtest_p5: F12 ×13 -> 19:00+, ночь, фонари замка горят")
        for i in range(13):
                _send_action("debug_add_hour")
                await _frames(1)
        await _frames(2)
        Assert.assert_true(Game.get_hour() >= 19 or Game.get_hour() < 6, "время ушло в ночь (%02d:%02d)" % [
                        Game.get_hour(), Game.get_minute()])
        Assert.assert_true(Game.is_night(), "Game.is_night() == true")
        var forest := LocationManager.current_scene
        Assert.assert_true(forest.sun.light_energy < 0.2, "солнце погасло (%.2f)" % forest.sun.light_energy)
        Assert.assert_true(forest.sun.rotation.x != 0.0, "солнце повёрнуто формулой")
        Assert.assert_approx(forest.env.ambient_light_energy, DayNight.ambient_energy(Game.time_minutes),
                        0.001, "ambient энергия = формуле")
        # Возврат в замок (реальный переход) — там есть фонари.
        LocationManager.enter_location("castle", false)
        await _frames(4)
        var castle := LocationManager.current_scene
        Assert.assert_eq(castle.location_data.id, "castle", "вернулись в замок")
        Assert.assert_true(Game.is_night(), "переход не вывел из ночи")
        var lamp_on := false
        for lamp in castle.lamps:
                if lamp.visible:
                        lamp_on = true
        Assert.assert_true(lamp_on, "фонари замка включены ночью")
        Assert.end_case()


## 8. Interact с животным — без UI, только подсказка/журнал (атмосфера SE).
func _animal_step(world: Node) -> void:
        Assert.begin_case("playtest_p5: interact с животным не открывает UI")
        var scene := LocationManager.current_scene
        Assert.assert_true(scene.animals.size() > 0, "в лесу есть животные")
        var animal: Animal = scene.animals[0]
        world._player.global_position = animal.global_position + Vector3(0.8, 0.0, 0.0)
        await _frames(2)
        BlackBox.clear()
        _send_action("interact")
        await _frames(3)
        Assert.assert_false(ModalStack.is_any_open(), "никакого окна не открылось")
        Assert.assert_true(BlackBox.dump_tail(5).contains("animal.interact"),
                        "animal.interact в журнале BlackBox")
        Assert.end_case()


## 9. Save/load roundtrip в собранном мире (слот 2, как F10/F11).
func _save_load_roundtrip_step(_world: Node) -> void:
        Assert.begin_case("playtest_p5: save/load roundtrip в мире")
        var pre_location := Game.current_location
        var pre_time := Game.time_minutes
        Assert.assert_true(SaveSystem.save_slot(2), "F10-путь: save_slot(2)")
        Game.advance_time(120)
        Assert.assert_true(SaveSystem.load_slot(2), "F11-путь: load_slot(2)")
        LocationManager.enter_location(Game.current_location, true)
        await _frames(3)
        Assert.assert_eq(Game.current_location, pre_location, "локация восстановлена")
        # Тайм-скейл идёт (1 мин/сек реальных) — допускаем дрейф 3 минут вокруг
        # значения из сейва (переход при is_from_load=true время не двигает).
        Assert.assert_true(abs(Game.time_minutes - pre_time) <= 3,
                        "время восстановлено (дрейф тайм-скейла <= 3 мин: %d vs %d)" % [Game.time_minutes, pre_time])
        Assert.assert_false(ModalStack.is_any_open(), "стек модалок пуст после загрузки")
        SaveSystem.delete_slot(2)
        Assert.end_case()


func _cleanup(world: Node) -> void:
        # Чистим мир и пользовательский автосейв теста.
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
        world.queue_free()
        await _frames(2)


# ---------- Утилиты ----------

## Реальная доставка ввода: InputEventAction -> Input.parse_input_event
## (путь доказан зондом P4.5 в headless).
func _send_action(action_name: String) -> void:
        var ev := InputEventAction.new()
        ev.action = action_name
        ev.pressed = true
        Input.parse_input_event(ev)


func _slot0_text() -> String:
        if not SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                return ""
        return FileAccess.get_file_as_string("user://saves/slot_0.json")


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame
