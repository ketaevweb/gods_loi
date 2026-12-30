# test_p8_windows.gd — окна квестов/журнала на РЕАЛЬНОМ WorldRoot (P8 BLOCK 4/5):
# Alt+Q/Alt+J реальным вводом, иерархия Esc, компас-стрелка, метки NPC, тост.
extends RefCounted


var _world: Node = null


func run_all() -> void:
        await _test_windows_and_esc()
        await _test_compass_and_markers()
        await _test_toast()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _send_action(action_name: String) -> void:
        var ev := InputEventAction.new()
        ev.action = action_name
        ev.pressed = true
        Input.parse_input_event(ev)


func _spawn_world() -> void:
        Game.new_game(1200)
        _world = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(_world)
        await _frames(4)


func _cleanup() -> void:
        if _world != null and is_instance_valid(_world):
                _world.queue_free()
        await _frames(2)
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
        _world = null


func _test_windows_and_esc() -> void:
        Assert.begin_case("p8_windows: Alt+Q -> QuestWindow, Alt+J -> JournalWindow, Esc по одному")
        await _spawn_world()
        Assert.assert_false(ModalStack.is_any_open(), "стек пуст перед окнами")
        _send_action("quests")
        await _frames(3)
        Assert.assert_true(ModalStack.top() is QuestWindow, "Alt+Q открыл QuestWindow (реальный ввод)")
        # Вкладки: In Progress (пусто) -> Completed (пусто).
        var quest_window: QuestWindow = ModalStack.top()
        Assert.assert_true(String(quest_window._result_label.text).contains("0 in progress"),
                        "активных квестов 0")
        quest_window._on_tab_pressed(true)
        Assert.assert_true(String(quest_window._result_label.text).contains("completed"),
                        "вкладка Completed открыта")
        _send_action("pause")  # Esc закрывает ВЕРХНЕЕ окно (QuestWindow)
        await _frames(3)
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл QuestWindow, мир снова жив")
        _send_action("journal")
        await _frames(3)
        Assert.assert_true(ModalStack.top() is JournalWindow, "Alt+J открыл JournalWindow")
        var journal_window: JournalWindow = ModalStack.top()
        Assert.assert_true(String(journal_window._result_label.text).contains("entries."),
                        "JournalWindow показывает счётчик записей")
        _send_action("pause")
        await _frames(3)
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл JournalWindow")
        # ФИКС P12: мир освобождается (раньше жил до конца прогона — зомби-
        # слушатель Events.level_up; в P12 manual mode открывал окна за кадром).
        await _cleanup()
        Assert.end_case()


func _test_compass_and_markers() -> void:
        Assert.begin_case("p8_windows: компас-стрелка к крысам, метки «!»/«?» в сцене")
        await _spawn_world()
        QuestManager.start_quest("quest_rats_in_cellar")
        await _frames(3)
        # kill-objective: compass_target_position -> ближайшая крыса (не null).
        var target: Variant = QuestManager.compass_target_position()
        Assert.assert_true(target is Vector3, "цель квеста найдена в текущей локации")
        # _process мира ставит угол стрелки (kill-цель есть — не NaN).
        Assert.assert_true(not is_nan(_world._compass.quest_angle),
                        "компас: угол стрелки квеста установлен")
        # Метки: квест начат у Mira -> «!» скрыта; kill-стадия — меток нет.
        var scene := LocationManager.current_scene
        var mira: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "mira":
                        mira = npc
        Assert.assert_false(mira._quest_marker.visible, "mira: «!» скрыта (квест взят)")
        # Завершаем kill-стадию -> talk-стадия: Mira получает «?».
        for i in range(5):
                QuestManager.on_enemy_killed("rat")
        await _frames(3)
        Assert.assert_true(mira._quest_marker.visible, "mira: «?» видима (пора сдавать)")
        Assert.assert_eq(String(mira._quest_marker.text), "?", "текст метки '?'")
        await _cleanup()
        Assert.end_case()


func _test_toast() -> void:
        Assert.begin_case("p8_windows: тост 'Quest completed' в HUD мира")
        await _spawn_world()
        Assert.assert_false(_world._toast_label.visible, "тост скрыт до завершения")
        QuestManager.start_quest("quest_guard_request")
        var ch := Game.get_active_character()
        ch.add_to_inventory("wolf_pelt", 1)  # collect -> стадия talk
        QuestManager.on_npc_talked("guard")  # завершение -> Events.quest_completed -> тост
        await _frames(2)
        Assert.assert_true(_world._toast_label.visible, "тост виден")
        Assert.assert_true(String(_world._toast_label.text).contains("The Guard's Request"),
                        "тост содержит имя квеста")
        await _cleanup()
        Assert.end_case()
