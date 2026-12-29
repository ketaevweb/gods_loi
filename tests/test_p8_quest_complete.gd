# test_p8_quest_complete.gd — завершение квеста (P8 BLOCK 3): награды
# (xp/gold/items/job_xp), journal, Events.quest_completed, повтор безопасен.
extends RefCounted


func run_all() -> void:
        _test_complete_rewards()
        _test_completed_lists()


func _test_complete_rewards() -> void:
        Assert.begin_case("p8_quest_complete: rats — награды xp/gold/items/job_xp + journal")
        Game.new_game(300)
        var gold_before := Game.gold
        var xp_before := Game.party[0].xp
        var fighter_before := int(Game.party[0].job_fighter.get("xp", 0))
        var potions_before: int = Game.get_active_character().inventory.count_item("minor_mana_potion")
        var completed_seen := [false, ""]
        Events.quest_completed.connect(func(qid: String, name_text: String) -> void:
                completed_seen[0] = true
                completed_seen[1] = name_text)
        QuestManager.start_quest("quest_rats_in_cellar")
        for i in range(5):
                QuestManager.on_enemy_killed("rat")
        QuestManager.on_npc_talked("mira")
        var state := QuestManager.get_state("quest_rats_in_cellar")
        Assert.assert_eq(String(state.get("state", "")), "completed", "квест completed")
        Assert.assert_true(String(state.get("completed_at", "")).contains("Day"),
                        "completed_at содержит день")
        Assert.assert_eq(Game.gold, gold_before + 25, "gold +25")
        Assert.assert_true(Game.party[0].xp > xp_before, "xp начислен всем живым")
        Assert.assert_true(int(Game.party[0].job_fighter.get("xp", 0)) > fighter_before,
                        "job_xp fighter > 0")
        Assert.assert_eq(Game.get_active_character().inventory.count_item("minor_mana_potion"),
                        potions_before + 2, "minor_mana_potion x2 активному герою")
        Assert.assert_true(completed_seen[0], "Events.quest_completed")
        Assert.assert_eq(String(completed_seen[1]), "Rats in the Cellar", "имя квеста в сигнале")
        var journal := QuestManager.journal_entries()
        Assert.assert_true(String(journal.back().get("text", "")).contains("quiet"),
                        "journal: завершениеrats содержит текст")
        # Повторное завершение безопасно (guard on in_progress).
        QuestManager.complete_quest("quest_rats_in_cellar")
        Assert.assert_eq(Game.gold, gold_before + 25, "повторный complete_quest: награды не задвоены")
        Assert.end_case()


func _test_completed_lists() -> void:
        Assert.begin_case("p8_quest_complete: get_active/get_completed списки")
        Game.new_game(301)
        Assert.assert_true(QuestManager.get_active_quests().is_empty(), "новая игра: 0 активных")
        Assert.assert_true(QuestManager.get_completed_quests().is_empty(), "новая игра: 0 завершённых")
        QuestManager.start_quest("quest_guard_request")
        QuestManager.complete_quest("quest_guard_request")
        Assert.assert_true(QuestManager.get_active_quests().is_empty(), "активных 0 после завершения")
        var completed := QuestManager.get_completed_quests()
        Assert.assert_eq(completed.size(), 1, "1 завершённый")
        Assert.assert_eq(String(completed[0].get("display_name", "")), "The Guard's Request",
                        "имя завершённого")
        Assert.assert_false(QuestManager.start_quest("quest_guard_request"),
                        "завершённый квест нельзя начать заново (not repeatable)")
        Assert.assert_false(QuestManager.is_completed("quest_rats_in_cellar"),
                        "rats ещё не завершён")
        Assert.end_case()
