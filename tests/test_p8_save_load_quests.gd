# test_p8_save_load_quests.gd — сейв/лоад квестов и журнала (P8 BLOCK 6):
# состояние квеста и журнал переживают слот; старый сейв P7 без "quests" ->
# ровно один warning и пустое состояние.
extends RefCounted


func run_all() -> void:
        _test_save_load_roundtrip()
        _test_old_save_migration()


func _test_save_load_roundtrip() -> void:
        Assert.begin_case("p8_save_load_quests: quest state + journal через слот")
        Game.new_game(700)
        var ch := Game.get_active_character()
        QuestManager.start_quest("quest_rats_in_cellar")
        QuestManager.on_enemy_killed("rat")
        QuestManager.on_enemy_killed("rat")
        QuestManager.on_enemy_killed("rat")
        QuestManager.journal_add("Manual note for roundtrip.", "note")
        var saved := SaveSystem.save_slot(4)
        Assert.assert_true(saved, "слот 4 сохранён")
        # Мутации после сейва: квест завершён, журнал дополнен.
        for i in range(2):
                QuestManager.on_enemy_killed("rat")
        QuestManager.on_npc_talked("mira")
        QuestManager.journal_add("Post-save noise.", "note")
        Assert.assert_true(QuestManager.is_completed("quest_rats_in_cellar"), "мутация: квест завершён")
        Assert.assert_true(SaveSystem.load_slot(4), "слот 4 загружен")
        var state := QuestManager.get_state("quest_rats_in_cellar")
        Assert.assert_eq(String(state.get("state", "")), "in_progress", "state восстановлен (in_progress)")
        Assert.assert_eq(int(state.get("stage_index", -1)), 0, "stage 0 из сейва")
        var currents: Array = state.get("objectives_current", [])
        Assert.assert_eq(int((currents[0] as Array)[0]), 3, "kill 3/5 из сейва")
        Assert.assert_false(QuestManager.is_completed("quest_rats_in_cellar"), "завершение откатилось")
        var texts := []
        for entry in QuestManager.journal_entries():
                texts.append(String(entry.get("text", "")))
        Assert.assert_true(texts.has("Manual note for roundtrip."), "записи журнала из сейва")
        Assert.assert_false(texts.has("Post-save noise."), "мутация журнала откатилась")
        SaveSystem.delete_slot(4)
        Assert.end_case()


func _test_old_save_migration() -> void:
        Assert.begin_case("p8_save_load_quests: старый сейв P7 без ключа 'quests'")
        Game.new_game(701)
        QuestManager.start_quest("quest_guard_request")
        var data := Game.serialize()
        Assert.assert_true(data.has("quests"), "serialize содержит ключ 'quests'")
        data.erase("quests")  # имитация сейва P1-P7: без ключа "quests" и журнала
        (data.get("world_flags", {}) as Dictionary).erase("journal")
        QuestManager.reset()
        Game.deserialize(data)
        Assert.assert_true(QuestManager.get_active_quests().is_empty(),
                        "старый сейв: quests_state пуст")
        Assert.assert_true(QuestManager.journal_entries().is_empty(),
                        "старый сейв: журнал пуст")
        # Квесты начатые после миграции работают нормально.
        Assert.assert_true(QuestManager.start_quest("quest_guard_request"), "после миграции квесты стартуют")
        SaveSystem.delete_slot(4)
        Assert.end_case()
