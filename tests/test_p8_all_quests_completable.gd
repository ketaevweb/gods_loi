# test_p8_all_quests_completable.gd — полное прохождение 4 квестов через
# программные события (промпт 7.1): все completed, no softlock, метки NPC.
extends RefCounted


func run_all() -> void:
        _test_full_walkthrough()
        _test_markers()


func _test_full_walkthrough() -> void:
        Assert.begin_case("p8_all_quests: все 4 квеста завершаемы end-to-end")
        Game.new_game(1000)
        var ch := Game.get_active_character()
        ch.inventory.clear()
        var gold_before := Game.gold
        # 1) Rats in the Cellar: kill 5 -> talk Mira.
        QuestManager.start_quest("quest_rats_in_cellar")
        for i in range(5):
                QuestManager.on_enemy_killed("rat")
        QuestManager.on_npc_talked("mira")
        Assert.assert_true(QuestManager.is_completed("quest_rats_in_cellar"), "rats completed")
        # 2) Ingredients for the Alchemist: collect 3+2 -> talk Mira.
        Assert.assert_true(QuestManager.start_quest("quest_ingredients_for_mira"),
                        "ingredients стартует (quest_before выполнен)")
        ch.add_to_inventory("herb_bloodroot", 3)
        ch.add_to_inventory("mushroom_glowcap", 2)
        Assert.assert_eq(int(QuestManager.get_state("quest_ingredients_for_mira").get("stage_index", -1)), 1,
                        "collect recount -> стадия 1 (talk)")
        QuestManager.on_npc_talked("mira")
        Assert.assert_true(QuestManager.is_completed("quest_ingredients_for_mira"), "ingredients completed")
        # 3) The Guard's Request: collect wolf_pelt -> talk Marcus (+ hand_over через диалог).
        QuestManager.start_quest("quest_guard_request")
        ch.add_to_inventory("wolf_pelt", 1)
        QuestManager.on_npc_talked("guard")
        Assert.assert_true(QuestManager.is_completed("quest_guard_request"), "guard completed")
        # Hand-over через ветвление: entry completed -> опция при item min 1.
        var dm := DialogueManager
        var entry := dm.start_dialogue("guard")
        Assert.assert_eq(entry, "guard_quest_done", "guard entry completed")
        var options := dm.get_visible_options()
        Assert.assert_eq(options.size(), 2, "опции: Here is the pelt + Goodbye")
        var next_id := dm.choose_option(0)
        Assert.assert_eq(next_id, "hand_over", "переход в hand_over")
        Assert.assert_true(ch.inventory.count_item("wolf_pelt") == 0, "pelt забран take_item")
        dm.choose_option(0)  # Glad to help -> close
        Assert.assert_false(dm.is_active(), "hand_over диалог закрыт")
        # 4) The Pale Crystal: talk Orlof -> kill_and_collect cleric -> talk Orlof (+ shard hand_over).
        QuestManager.start_quest("quest_pale_crystal")
        Assert.assert_eq(int(QuestManager.get_state("quest_pale_crystal").get("stage_index", -1)), 0,
                        "pale crystal: стадия 0 (talk Orlof)")
        QuestManager.on_npc_talked("orlof")
        Assert.assert_eq(int(QuestManager.get_state("quest_pale_crystal").get("stage_index", -1)), 1,
                        "stage 1 talk закрыл on_npc_talked")
        QuestManager.on_enemy_killed("mortagorn_cleric")  # kill_and_collect: item выдаётся
        Assert.assert_true(ch.inventory.count_item("crystal_shard") >= 1, "shard выдан")
        QuestManager.on_npc_talked("orlof")
        Assert.assert_true(QuestManager.is_completed("quest_pale_crystal"), "pale crystal completed")
        entry = dm.start_dialogue("orlof")
        Assert.assert_eq(entry, "orlof_crystal_done", "orlof entry completed")
        dm.choose_option(0)  # Here is the shard -> hand_over -> take_item crystal_shard
        Assert.assert_true(ch.inventory.count_item("crystal_shard") == 0, "shard сдан")
        dm.close_dialogue()
        # Итоги: 0 активных, 4 завершённых, награды суммированы.
        Assert.assert_true(QuestManager.get_active_quests().is_empty(), "нет активных (no softlock)")
        Assert.assert_eq(QuestManager.get_completed_quests().size(), 4, "4 завершённых квеста")
        Assert.assert_true(Game.gold >= gold_before, "золото выросло (награды квестов)")
        var journal_texts := []
        for journal_entry in QuestManager.journal_entries():
                journal_texts.append(String(journal_entry.get("text", "")))
        Assert.assert_true(journal_texts.any(func(t) -> bool: return t.contains("Pale Crystal")),
                        "журнал содержит main-квест")
        Assert.end_case()


func _test_markers() -> void:
        Assert.begin_case("p8_all_quests: метки NPC offer/turn_in по прогрессу")
        Game.new_game(1001)
        Assert.assert_eq(QuestManager.marker_for_npc("mira"), "offer", "mira: «!» (rats доступен)")
        Assert.assert_eq(QuestManager.marker_for_npc("guard"), "offer", "guard: «!»")
        Assert.assert_eq(QuestManager.marker_for_npc("orlof"), "offer", "orlof: «!»")
        Assert.assert_eq(QuestManager.marker_for_npc("hermit"), "none", "hermit: нет квестов")
        QuestManager.start_quest("quest_rats_in_cellar")
        Assert.assert_eq(QuestManager.marker_for_npc("mira"), "none", "rats in_progress (kill): нет метки")
        for i in range(5):
                QuestManager.on_enemy_killed("rat")
        Assert.assert_eq(QuestManager.marker_for_npc("mira"), "turn_in", "стадия talk Mira: «?»")
        QuestManager.on_npc_talked("mira")
        Assert.assert_eq(QuestManager.marker_for_npc("mira"), "offer",
                        "rats завершён: «!» для ingredients")
        Assert.end_case()
