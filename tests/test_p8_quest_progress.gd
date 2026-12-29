# test_p8_quest_progress.gd — kill/collect/talk прогресс (P8 BLOCK 3):
# on_enemy_killed, пересчёт collect по живому инвентарю (продажа откатывает),
# advance_stage, journal стадии.
extends RefCounted


func run_all() -> void:
        _test_kill_progress()
        _test_collect_recount()
        _test_talk_progress_and_stage_advance()


func _test_kill_progress() -> void:
        Assert.begin_case("p8_quest_progress: kill rats x5 -> advance to stage talk")
        Game.new_game(200)
        QuestManager.start_quest("quest_rats_in_cellar")
        for i in range(4):
                QuestManager.on_enemy_killed("rat")
        var state := QuestManager.get_state("quest_rats_in_cellar")
        Assert.assert_eq(int(state.get("stage_index", 0)), 0, "4/5 — стадия ещё 0")
        var currents: Array = state.get("objectives_current", [])
        Assert.assert_eq(int((currents[0] as Array)[0]), 4, "kill 4/5")
        QuestManager.on_enemy_killed("rat")
        state = QuestManager.get_state("quest_rats_in_cellar")
        Assert.assert_eq(int(state.get("stage_index", 0)), 1, "5/5 — стадия 1 (talk Mira)")
        var journal := QuestManager.journal_entries()
        var stage_entry: Dictionary = journal.back()
        Assert.assert_true(String(stage_entry.get("text", "")).contains("quiet"),
                        "journal стадии: 'The storage is quiet now.'")
        QuestManager.on_enemy_killed("wolf")  # чужой враг — прогресс не растёт
        Assert.assert_eq(int(state.get("stage_index", 0)), 1, "wolf не влияет на rat-objective")
        Assert.end_case()


func _test_collect_recount() -> void:
        Assert.begin_case("p8_quest_progress: collect по живому инвентарю (продажа откатывает)")
        Game.new_game(201)
        var ch := Game.get_active_character()
        ch.inventory.clear()
        QuestManager.start_quest("quest_guard_request")
        var state := QuestManager.get_state("quest_guard_request")
        var currents: Array = state.get("objectives_current", [])
        Assert.assert_eq(int((currents[0] as Array)[0]), 0, "0/1 pelt")
        ch.add_to_inventory("wolf_pelt", 1)  # inventory_changed -> recount
        state = QuestManager.get_state("quest_guard_request")
        currents = state.get("objectives_current", [])
        Assert.assert_eq(int((currents[0] as Array)[0]), 1, "pelt в сумке — 1/1")
        Assert.assert_eq(int(state.get("stage_index", 0)), 1, "стадия 1 (talk Marcus)")
        # Предмет убран ПОСЛЕ перехода стадии: прогресс стадии зафиксирован
        # (recount смотрит только ТЕКУЩУЮ стадию — collect уже выполнен).
        ch.drop_from_inventory("wolf_pelt", 1)
        state = QuestManager.get_state("quest_guard_request")
        currents = state.get("objectives_current", [])
        Assert.assert_eq(int(state.get("stage_index", 0)), 1,
                        "стадия НЕ откатывается (прогресс стадии фиксируется)")
        # Анти-преждевременный переход: collect откат ДО полного набора.
        QuestManager.start_quest("quest_ingredients_for_mira")
        ch.add_to_inventory("herb_bloodroot", 3)  # 1/2 collect-целей стадии 0
        state = QuestManager.get_state("quest_ingredients_for_mira")
        Assert.assert_eq(int(state.get("stage_index", 0)), 0,
                        "3 bloodroot без glowcaps — стадия 0 (не перейти)")
        ch.drop_from_inventory("herb_bloodroot", 3)
        state = QuestManager.get_state("quest_ingredients_for_mira")
        currents = state.get("objectives_current", [])
        Assert.assert_eq(int((currents[0] as Array)[0]), 0,
                        "продажа трав откатила collect 0/3 (живой инвентарь)")
        Assert.assert_eq(int(state.get("stage_index", 0)), 0, "стадия не перейдёт без предметов")
        Assert.end_case()


func _test_talk_progress_and_stage_advance() -> void:
        Assert.begin_case("p8_quest_progress: talk objective + on_npc_talked")
        Game.new_game(202)
        QuestManager.start_quest("quest_rats_in_cellar")
        for i in range(5):
                QuestManager.on_enemy_killed("rat")
        QuestManager.on_npc_talked("orlof")  # чужой NPC — не прогрессирует talk mira
        var state := QuestManager.get_state("quest_rats_in_cellar")
        Assert.assert_eq(String(state.get("state", "")), "in_progress", "talk orlof не завершает квест")
        QuestManager.on_npc_talked("mira")
        Assert.assert_eq(String(QuestManager.get_state("quest_rats_in_cellar").get("state", "")),
                        "completed", "talk mira завершает квест (последняя стадия)")
        Assert.end_case()
