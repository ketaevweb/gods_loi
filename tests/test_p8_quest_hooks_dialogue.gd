# test_p8_quest_hooks_dialogue.gd — hook диалога (P8 BLOCK 6): start_dialogue
# выполняет on_npc_talked ДО выбора entry; диалог Mira стартует квест и сдаёт.
extends RefCounted


func run_all() -> void:
        _test_dialogue_starts_quest()
        _test_dialogue_turn_in_order()


func _test_dialogue_starts_quest() -> void:
        Assert.begin_case("p8_quest_hooks_dialogue: start_dialogue(mira) -> узел стартует квест")
        Game.new_game(900)
        var dm := DialogueManager
        Assert.assert_false(QuestManager.quests_state.has("quest_rats_in_cellar"), "квест не начат")
        var entry := dm.start_dialogue("mira")
        Assert.assert_eq(entry, "mira_rats_offer", "entry offer (not_started)")
        Assert.assert_eq(String(QuestManager.get_state("quest_rats_in_cellar").get("state", "")),
                        "in_progress", "квест начат actions start-узла")
        Assert.assert_true(dm.get_visible_options().size() == 3, "offer: 3 опции (Done/Why/Goodbye)")
        dm.choose_option(0)  # "Consider it done." -> __close__
        Assert.assert_false(dm.is_active(), "диалог закрыт")
        Assert.end_case()


func _test_dialogue_turn_in_order() -> void:
        Assert.begin_case("p8_quest_hooks_dialogue: порядок on_npc_talked -> entry по НОВОМУ состоянию")
        Game.new_game(901)
        var dm := DialogueManager
        QuestManager.start_quest("quest_rats_in_cellar")
        for i in range(5):
                QuestManager.on_enemy_killed("rat")
        Assert.assert_eq(int(QuestManager.get_state("quest_rats_in_cellar").get("stage_index", -1)), 1,
                        "стадия 1: talk Mira")
        # Разговор с Mira: talk objective завершает квест ДО выбора entry ->
        # показывается offer следующего квеста (ingredients), не «working on it».
        var entry := dm.start_dialogue("mira")
        Assert.assert_true(QuestManager.is_completed("quest_rats_in_cellar"),
                        "talk objective завершён в start_dialogue")
        Assert.assert_eq(entry, "mira_ingredients_offer",
                        "entry по НОВОМУ состоянию: offer ingredients")
        Assert.assert_eq(String(QuestManager.get_state("quest_ingredients_for_mira").get("state", "")),
                        "in_progress", "ingredients начат цепочкой диалогов")
        dm.close_dialogue()
        Assert.end_case()
