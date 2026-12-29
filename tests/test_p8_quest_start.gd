# test_p8_quest_start.gd — start_quest (P8 BLOCK 3): условия старта,
# повторный запуск, journal entry, состояние по умолчанию.
extends RefCounted


func run_all() -> void:
        _test_start_basics()
        _test_start_conditions()


func _test_start_basics() -> void:
        Assert.begin_case("p8_quest_start: start_quest rats — состояние/журнал/повтор")
        Game.new_game(123)
        var journal_before: int = QuestManager.journal_entries().size()
        Assert.assert_true(QuestManager.start_quest("quest_rats_in_cellar"), "start_quest rats")
        var state := QuestManager.get_state("quest_rats_in_cellar")
        Assert.assert_eq(String(state.get("state", "")), "in_progress", "state in_progress")
        Assert.assert_eq(int(state.get("stage_index", -1)), 0, "stage 0")
        var currents: Array = state.get("objectives_current", [])
        Assert.assert_eq(currents.size(), 2, "objectives_current по стадиям")
        Assert.assert_eq((currents[0] as Array).size(), 1, "стадия 1: 1 objective")
        Assert.assert_eq(int((currents[0] as Array)[0]), 0, "kill rats 0/5")
        Assert.assert_true(QuestManager.journal_entries().size() == journal_before + 1,
                        "journal +1 (Quest started: ...)")
        var last: Dictionary = QuestManager.journal_entries().back()
        Assert.assert_eq(String(last.get("type", "")), "quest", "journal type quest")
        Assert.assert_true(String(last.get("text", "")).contains("Rats in the Cellar"),
                        "journal текст содержит имя квеста")
        Assert.assert_false(QuestManager.start_quest("quest_rats_in_cellar"),
                        "повторный start_quest -> false (уже in_progress)")
        Assert.assert_false(QuestManager.start_quest("no_such_quest"),
                        "неизвестный квест -> false")
        Assert.assert_eq(String(QuestManager.get_state("no_such_quest").get("state", "")),
                        "not_started", "неизвестный квест: not_started")
        var active := QuestManager.get_active_quests()
        Assert.assert_eq(active.size(), 1, "1 активный квест")
        Assert.assert_eq(String(active[0].get("id", "")), "quest_rats_in_cellar", "id активного")
        Assert.assert_false(String(active[0].get("stage_text", "")).is_empty(),
                        "активный квест даёт подсказку стадии (manual p.8)")
        Assert.end_case()


func _test_start_conditions() -> void:
        Assert.begin_case("p8_quest_start: start_conditions quest_before")
        Game.new_game(124)
        Assert.assert_false(QuestManager.start_conditions_met(QuestData.from_id("quest_ingredients_for_mira")),
                        "ingredients недоступен до завершения rats")
        Assert.assert_false(QuestManager.start_quest("quest_ingredients_for_mira"),
                        "start_quest ingredients -> false (quest_before)")
        Assert.assert_true(QuestManager.start_quest("quest_rats_in_cellar"), "rats начат")
        Assert.assert_false(QuestManager.start_conditions_met(QuestData.from_id("quest_ingredients_for_mira")),
                        "ingredients всё ещё закрыт (rats in_progress)")
        QuestManager.complete_quest("quest_rats_in_cellar")
        Assert.assert_true(QuestManager.start_conditions_met(QuestData.from_id("quest_ingredients_for_mira")),
                        "после завершения rats ingredients доступен")
        Assert.assert_true(QuestManager.start_quest("quest_ingredients_for_mira"), "ingredients начат")
        Assert.assert_eq(String(QuestManager.get_state("quest_ingredients_for_mira").get("state", "")),
                        "in_progress", "ingredients in_progress")
        Assert.end_case()
