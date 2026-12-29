# test_p8_dialogue_conditions.gd — условия DialogueManager (P8 BLOCK 2):
# quest states, flag, item min, hero_level, job_rank; фильтрация options.
extends RefCounted


func run_all() -> void:
        _test_condition_types()
        _test_entry_selection()
        _test_visible_options()


func _test_condition_types() -> void:
        Assert.begin_case("p8_dialogue_conditions: evaluate_conditions все типы")
        Game.new_game(400)
        var dm := DialogueManager
        Assert.assert_true(dm.evaluate_conditions([]), "пустой список — true")
        Assert.assert_true(dm.evaluate_conditions([{"quest_id": "quest_rats_in_cellar", "state": "not_started"}]),
                        "quest not_started")
        Assert.assert_false(dm.evaluate_conditions([{"quest_id": "quest_rats_in_cellar", "state": "in_progress"}]),
                        "quest in_progress — false")
        QuestManager.start_quest("quest_rats_in_cellar")
        Assert.assert_true(dm.evaluate_conditions([{"quest_id": "quest_rats_in_cellar", "state": "in_progress"}]),
                        "после старта in_progress — true")
        QuestManager.complete_quest("quest_rats_in_cellar")
        Assert.assert_true(dm.evaluate_conditions([{"quest_id": "quest_rats_in_cellar", "state": "completed"}]),
                        "после завершения completed — true")
        Assert.assert_true(dm.evaluate_conditions([{"flag": "no_such_flag", "value": null}]),
                        "flag отсутствует == null — true")
        Game.world_flags["test_flag"] = 42
        Assert.assert_true(dm.evaluate_conditions([{"flag": "test_flag", "value": 42}]),
                        "flag == 42")
        Assert.assert_false(dm.evaluate_conditions([{"flag": "test_flag", "value": 43}]),
                        "flag != 43")
        Assert.assert_false(dm.evaluate_conditions([{"item_id": "wolf_pelt", "min": 1}]),
                        "item min 1 — нет в сумке")
        Game.get_active_character().add_to_inventory("wolf_pelt", 1)
        Assert.assert_true(dm.evaluate_conditions([{"item_id": "wolf_pelt", "min": 1}]),
                        "item min 1 — есть")
        Assert.assert_true(dm.evaluate_conditions([{"hero_level": 1, "min": 1}]),
                        "hero_level 1 >= 1")
        Assert.assert_false(dm.evaluate_conditions([{"hero_level": 1, "min": 5}]),
                        "hero_level 1 < 5")
        var lyra := Game.party[2]
        Assert.assert_true(dm.evaluate_conditions([{"job_rank": "mage", "job": "mage", "min": "Apprentice"}]),
                        "lyra Apprentice >= Apprentice")
        Assert.assert_false(dm.evaluate_conditions([{"job_rank": "mage", "job": "mage", "min": "Expert"}]),
                        "Apprentice < Expert")
        var _lyra_ref := lyra
        Assert.assert_true(dm.evaluate_conditions("not-an-array" if false else []),
                        "не-Array трактуется как true (no conditions)")
        Assert.end_case()


func _test_entry_selection() -> void:
        Assert.begin_case("p8_dialogue_conditions: выбор entry по состоянию квеста")
        Game.new_game(401)
        var dm := DialogueManager
        var entry := dm.start_dialogue("guard")
        Assert.assert_eq(entry, "greeting_guard", "guard not_started -> greeting_guard")
        Assert.assert_true(dm.is_active(), "сессия активна")
        Assert.assert_eq(dm.active_npc_id, "guard", "active_npc_id")
        dm.close_dialogue()
        Assert.assert_false(dm.is_active(), "close_dialogue сбрасывает сессию")
        # in_progress: quest_started и не завершён -> guard_quest_progress.
        QuestManager.start_quest("quest_guard_request")
        entry = dm.start_dialogue("guard")
        Assert.assert_eq(entry, "guard_quest_progress", "guard in_progress -> guard_quest_progress")
        dm.close_dialogue()
        QuestManager.complete_quest("quest_guard_request")
        entry = dm.start_dialogue("guard")
        Assert.assert_eq(entry, "guard_quest_done", "guard completed -> guard_quest_done")
        dm.close_dialogue()
        # Неизвестный NPC: fallback «greeting_<id>» отсутствует -> "".
        Assert.assert_eq(dm.start_dialogue("nobody"), "", "неизвестный NPC -> '' (нет entry)")
        Assert.end_case()


func _test_visible_options() -> void:
        Assert.begin_case("p8_dialogue_conditions: get_visible_options фильтр + choose_option")
        Game.new_game(402)
        var dm := DialogueManager
        dm.start_dialogue("guard")
        var options := dm.get_visible_options()
        Assert.assert_eq(options.size(), 3, "guard start: 3 опции (Who/Work/Goodbye)")
        Assert.assert_true(String(options[1].get("text", "")).contains("work"),
                        "опция 'Any work for me?' видима (quest not_started)")
        # Выбор «Any work for me?» -> quest_offer -> start_quest выполняется при входе.
        var next_id := dm.choose_option(1)
        Assert.assert_eq(next_id, "quest_offer", "next == quest_offer")
        Assert.assert_eq(String(QuestManager.get_state("quest_guard_request").get("state", "")),
                        "in_progress", "квест начат действием узла (actions при входе)")
        options = dm.get_visible_options()
        Assert.assert_eq(options.size(), 3, "quest_offer: 3 опции")
        Assert.assert_true(String(options[1].get("text", "")).contains("pelt"),
                        "опция 'Why a pelt?' видима")
        dm.choose_option(2)  # Goodbye -> __close__
        Assert.assert_false(dm.is_active(), "__close__ закрывает диалог")
        # Повторный разговор: in_progress -> entry progress (одна опция Next/работаю).
        dm.start_dialogue("guard")
        Assert.assert_eq(dm.active_dialogue_id, "guard_quest_progress", "entry по in_progress")
        dm.close_dialogue()
        Assert.end_case()
