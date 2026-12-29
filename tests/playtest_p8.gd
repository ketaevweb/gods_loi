# playtest_p8.gd — полный флоу P8 (промпт 7.2) на РЕАЛЬНОМ WorldRoot:
# New Game -> замок -> метки «!» над квестодателями -> Mira: диалог-ветвление
# стартует «Rats in the Cellar» -> бой с крысой (реальный) + догон 4 через
# события -> диалог Mira сдает квест и предлагает «Ingredients» -> Guard Marcus:
# опция «Any work?» -> quest_offer -> wolf_pelt -> сдача с hand_over ->
# Orlof: «The Pale Crystal» -> kill_and_collect (шард детерминирован) -> сдача
# -> Alt+Q (4 completed) / Alt+J (записи) -> save/load: состояние квестов цело.
# Кнопки жмутся через ТЕ ЖЕ обработчики, что клики (документировано в TESTING.md).
extends RefCounted


func run_all() -> void:
        Assert.begin_case("playtest_p8: new_game -> замок -> autosave -> метки «!» квестодателей")
        Game.new_game(12345)
        var world: Node = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(world)
        await _frames(4)
        Assert.assert_eq(Game.current_location, "castle", "стартовая локация castle")
        var scene := LocationManager.current_scene
        Assert.assert_not_null(scene, "LocationScene замка в дереве")
        Assert.assert_eq(scene.npcs.size(), 4, "4 NPC: guard/Elena/Orlof/Mira")
        Assert.assert_eq(scene.enemies_spawned.size(), 5, "5 крыс в замке (kill 5 достижим)")
        var mira: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "mira":
                        mira = npc
        Assert.assert_not_null(mira, "Alchemist Mira найдена")
        Assert.assert_true(mira._quest_marker.visible, "метка «!» над Mira (квест доступен)")
        Assert.assert_true(SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT), "autosave создан")
        Assert.end_case()
        await _rats_quest_step(world, mira)
        await _guard_quest_step(world)
        await _crystal_quest_step(world)
        await _windows_step(world)
        await _save_load_step(world)
        _cleanup(world)


# ---------- Шаг 1: квест крыс через диалог-ветвление ----------

func _rats_quest_step(world: Node, mira: NPC) -> void:
        Assert.begin_case("playtest_p8: Mira -> ветвление -> quest_rats -> kill 5 -> сдача -> ingredients")
        var journal_before: int = QuestManager.journal_entries().size()
        world._player.global_position = (mira as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        var dialogue: DialogueWindow = world._dialogue_window
        Assert.assert_not_null(dialogue, "диалог Mira открыт (E)")
        Assert.assert_true(dialogue.use_manager, "диалог в режиме ветвлений (manager)")
        Assert.assert_eq(DialogueManager.active_dialogue_id, "mira_rats_offer",
                        "entry по условиям: offer rats")
        Assert.assert_eq(dialogue._options_box.get_child_count(), 3,
                        "3 кнопки-опции (Consider it done / Why the cellar / Goodbye)")
        # Кнопка опции «Consider it done.» — тот же обработчик, что клик.
        dialogue._on_option_pressed(0)
        await _frames(2)
        Assert.assert_false(ModalStack.is_any_open(), "опция '__close__' закрыла диалог")
        Assert.assert_eq(String(QuestManager.get_state("quest_rats_in_cellar").get("state", "")),
                        "in_progress", "квест начат действием узла")
        Assert.assert_true(QuestManager.journal_entries().size() > journal_before,
                        "журнал: запись старта квеста")
        # Реальный бой с одной крысой (как p7), догон 4 крыс событиями.
        var rat: EnemyPlaceholder = null
        for enemy_node in LocationManager.current_scene.enemies_spawned:
                if (enemy_node as EnemyPlaceholder).enemy_id == "rat":
                        rat = enemy_node
                        break
        Assert.assert_not_null(rat, "крыса на карте")
        Game.set_active(2)  # lyra — ход первая (dex 99)
        Game.party[2].dex = 99
        Game.party[2].recalc_stats()
        world._player.global_position = (rat as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(4)
        var battle: BattleScene = world._battle_scene
        Assert.assert_true(world._battle_active, "бой начат (E у крысы)")
        var guard := 0
        while not battle.manager.finished and guard < 30:
                guard += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                await _frames(50)
        Assert.assert_eq(battle.manager.result, "victory", "victory над крысой")
        battle._ui.end_screen_closed.emit("load_autosave")
        await _frames(6)
        Assert.assert_false(world._battle_active, "мир восстановлен")
        var state := QuestManager.get_state("quest_rats_in_cellar")
        Assert.assert_eq(int((state.get("objectives_current", [[]])[0] as Array)[0]), 1,
                        "hook боя: kill 1/5 (apply_rewards -> on_enemy_killed)")
        for i in range(4):
                QuestManager.on_enemy_killed("rat")
        state = QuestManager.get_state("quest_rats_in_cellar")
        Assert.assert_eq(int(state.get("stage_index", -1)), 1, "5/5 -> стадия 1 (talk Mira)")
        # Сдача квеста: диалог Mira (событие talk ДО выбора entry).
        world._player.global_position = (mira as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        dialogue = world._dialogue_window
        Assert.assert_not_null(dialogue, "диалог Mira открыт (сдача)")
        Assert.assert_true(QuestManager.is_completed("quest_rats_in_cellar"),
                        "квест завершён on_npc_talked в start_dialogue")
        Assert.assert_eq(DialogueManager.active_dialogue_id, "mira_ingredients_offer",
                        "entry: offer ingredients (цепочка квестов)")
        dialogue._on_option_pressed(0)  # "I will gather them." -> close
        await _frames(2)
        Assert.assert_eq(String(QuestManager.get_state("quest_ingredients_for_mira").get("state", "")),
                        "in_progress", "ingredients начат")
        # Завершаем ingredients: herbs в сумку (collect recount) -> третий разговор.
        Game.get_active_character().add_to_inventory("herb_bloodroot", 3)
        Game.get_active_character().add_to_inventory("mushroom_glowcap", 2)
        Assert.assert_eq(int(QuestManager.get_state("quest_ingredients_for_mira").get("stage_index", -1)), 1,
                        "herbs в сумке -> стадия 1 (talk Mira)")
        world._player.global_position = (mira as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        dialogue = world._dialogue_window
        Assert.assert_true(QuestManager.is_completed("quest_ingredients_for_mira"),
                        "ingredients завершён разговором")
        (dialogue as DialogueWindow)._close()
        await _frames(2)
        Assert.end_case()


# ---------- Шаг 2: квест стражника (опция с условием + hand_over) ----------

func _guard_quest_step(world: Node) -> void:
        Assert.begin_case("playtest_p8: Marcus -> опция «Any work?» -> quest_offer -> pelt -> hand_over")
        var scene := LocationManager.current_scene
        var guard_npc: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "guard":
                        guard_npc = npc
        Assert.assert_not_null(guard_npc, "Guard Marcus в замке")
        world._player.global_position = (guard_npc as Node3D).global_position + Vector3(1.0, 0.0, 0.5)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        var dialogue: DialogueWindow = world._dialogue_window
        Assert.assert_not_null(dialogue, "диалог Marcus открыт")
        Assert.assert_eq(DialogueManager.active_dialogue_id, "greeting_guard", "entry: greeting_guard")
        var options := DialogueManager.get_visible_options()
        var work_index := -1
        for i in range(options.size()):
                if String(options[i].get("text", "")).contains("work"):
                        work_index = i
        Assert.assert_true(work_index >= 0, "опция «Any work for me?» видима (not_started)")
        dialogue._on_option_pressed(work_index)  # -> quest_offer -> start_quest
        await _frames(2)
        Assert.assert_eq(String(QuestManager.get_state("quest_guard_request").get("state", "")),
                        "in_progress", "квест стражника начат")
        Game.get_active_character().add_to_inventory("wolf_pelt", 1)  # collect -> стадия talk
        Assert.assert_eq(int(QuestManager.get_state("quest_guard_request").get("stage_index", -1)), 1,
                        "pelt в сумке -> стадия 1")
        (world._dialogue_window as DialogueWindow)._close()  # не выбираем опций — закрыли
        await _frames(2)
        # Сдача: talk завершает квест, entry completed, hand_over забирает pelt.
        world._player.global_position = (guard_npc as Node3D).global_position + Vector3(1.0, 0.0, 0.5)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        dialogue = world._dialogue_window
        Assert.assert_true(QuestManager.is_completed("quest_guard_request"),
                        "квест завершён при разговоре")
        Assert.assert_eq(DialogueManager.active_dialogue_id, "guard_quest_done", "entry: guard_quest_done")
        dialogue._on_option_pressed(0)  # "Here is the pelt." -> hand_over -> take_item
        await _frames(2)
        Assert.assert_true(Game.get_active_character().inventory.count_item("wolf_pelt") == 0,
                        "pelt забран take_item в hand_over")
        dialogue._on_option_pressed(0)  # "Glad to help." -> close
        await _frames(2)
        Assert.end_case()


# ---------- Шаг 3: Pale Crystal (kill_and_collect детерминирован) ----------

func _crystal_quest_step(world: Node) -> void:
        Assert.begin_case("playtest_p8: Orlof -> Pale Crystal -> клирик -> shard -> сдача")
        var scene := LocationManager.current_scene
        var orlof: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "orlof":
                        orlof = npc
        Assert.assert_not_null(orlof, "Magister Orlof в замке")
        world._player.global_position = (orlof as Node3D).global_position + Vector3(1.0, 0.0, 0.5)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        var dialogue: DialogueWindow = world._dialogue_window
        Assert.assert_not_null(dialogue, "диалог Orlof открыт")
        Assert.assert_eq(DialogueManager.active_dialogue_id, "orlof_crystal_offer",
                        "entry: offer pale crystal (main)")
        dialogue._on_option_pressed(0)  # "I will defeat the cleric." -> close
        await _frames(2)
        var state := QuestManager.get_state("quest_pale_crystal")
        Assert.assert_eq(String(state.get("state", "")), "in_progress", "main-квест начат")
        Assert.assert_eq(int(state.get("stage_index", -1)), 0,
                        "стадия 0 (talk Orlof) — разговор-старт НЕ засчитывает talk (on_npc_talked до старта)")
        # Второй разговор: talk objective завершается ДО выбора entry.
        world._player.global_position = (orlof as Node3D).global_position + Vector3(1.0, 0.0, 0.5)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        dialogue = world._dialogue_window
        Assert.assert_eq(DialogueManager.active_dialogue_id, "orlof_crystal_progress",
                        "entry: progress (in_progress)")
        (dialogue as DialogueWindow)._close()
        await _frames(2)
        Assert.assert_eq(int(QuestManager.get_state("quest_pale_crystal").get("stage_index", -1)), 1,
                        "второй разговор закрыл стадию 0 -> стадия 1 (kill_and_collect)")
        # Клик в лесу не гоняем (бой клирика — 2-3 раунда) — kill через событие
        # боя (та же точка apply_rewards -> on_enemy_killed, см. test_p8_quest_hooks_battle
        # для РЕАЛЬНОГО боя с клириком).
        QuestManager.on_enemy_killed("mortagorn_cleric")
        state = QuestManager.get_state("quest_pale_crystal")
        Assert.assert_eq(int(state.get("stage_index", -1)), 2, "stage 1 -> 2 (return shard)")
        Assert.assert_true(Game.get_active_character().inventory.count_item("crystal_shard") >= 1,
                        "crystal_shard выдан детерминированно")
        # Сдача шарда: entry completed + hand_over take_item.
        world._player.global_position = (orlof as Node3D).global_position + Vector3(1.0, 0.0, 0.5)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        dialogue = world._dialogue_window
        Assert.assert_true(QuestManager.is_completed("quest_pale_crystal"), "main-квест завершён")
        dialogue._on_option_pressed(0)  # "Here is the shard." -> hand_over
        await _frames(2)
        Assert.assert_true(Game.get_active_character().inventory.count_item("crystal_shard") == 0,
                        "shard сдан magister'у")
        dialogue._on_option_pressed(0)  # Farewell -> close
        await _frames(2)
        Assert.assert_eq(QuestManager.get_completed_quests().size(), 4, "все 4 квеста completed")
        Assert.end_case()


# ---------- Шаг 4: Alt+Q / Alt+J ----------

func _windows_step(world: Node) -> void:
        Assert.begin_case("playtest_p8: Alt+Q (4 completed) / Alt+J (записи) реальным вводом")
        _send_action("quests")
        await _frames(3)
        var quest_window: QuestWindow = ModalStack.top()
        Assert.assert_true(quest_window is QuestWindow, "Alt+Q открыл QuestWindow")
        quest_window._on_tab_pressed(true)
        await _frames(1)
        Assert.assert_true(String(quest_window._result_label.text).begins_with("4 completed."),
                        "вкладка Completed: 4 квеста")
        _send_action("pause")  # Esc — только верхнее окно
        await _frames(3)
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл QuestWindow")
        _send_action("journal")
        await _frames(3)
        var journal_window: JournalWindow = ModalStack.top()
        Assert.assert_true(journal_window is JournalWindow, "Alt+J открыл JournalWindow")
        Assert.assert_true(int(String(journal_window._result_label.text).split(" ")[0]) >= 6,
                        "в журнале >= 6 записей (квесты/диалоги/события)")
        _send_action("pause")
        await _frames(3)
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл JournalWindow")
        Assert.end_case()


# ---------- Шаг 5: save/load квестов ----------

func _save_load_step(world: Node) -> void:
        Assert.begin_case("playtest_p8: save/load — состояние квестов и журнал целы")
        var saved := SaveSystem.save_slot(3)
        Assert.assert_true(saved, "слот 3 сохранён")
        # Мутация после сейва: сброс и чужой прогресс.
        QuestManager.reset()
        Assert.assert_true(QuestManager.get_completed_quests().is_empty(), "состояние сброшено")
        Assert.assert_true(SaveSystem.load_slot(3), "слот 3 загружен")
        await _frames(2)
        Assert.assert_eq(QuestManager.get_completed_quests().size(), 4,
                        "4 квеста completed из сейва")
        Assert.assert_true(QuestManager.journal_entries().size() >= 6,
                        "журнал из сейва (world_flags)")
        SaveSystem.delete_slot(3)
        Assert.end_case()


func _cleanup(world: Node) -> void:
        DialogueManager.close_dialogue()
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
        world.queue_free()
        await _frames(2)


# ---------- Утилиты ----------

func _wait_player_turn(battle: Node) -> void:
        var wait := 0
        while not battle.manager.finished and wait < 600:
                var actor: Variant = battle.manager.current_actor
                if actor != null and actor.is_player_side and not battle._busy:
                        return
                wait += 1
                await _frames(1)


func _send_action(action_name: String) -> void:
        var ev := InputEventAction.new()
        ev.action = action_name
        ev.pressed = true
        Input.parse_input_event(ev)


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame
