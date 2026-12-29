# test_p8_dialogue_actions.gd — apply_actions (P8 BLOCK 2): start/complete/
# give_item/take_item/give_gold/unlock_location/learn_spell/journal/set_flag.
extends RefCounted


func run_all() -> void:
        _test_actions()
        _test_take_item_flow()


func _test_actions() -> void:
        Assert.begin_case("p8_dialogue_actions: apply_actions — все типы")
        Game.new_game(500)
        var dm := DialogueManager
        var ch := Game.get_active_character()
        ch.inventory.clear()
        var gold_before := Game.gold
        var result := dm.apply_actions([
                {"type": "start_quest", "quest_id": "quest_guard_request"},
                {"type": "give_item", "item_id": "wolf_pelt", "count": 1},
                {"type": "give_gold", "amount": 10},
                {"type": "set_flag", "flag": "p8_test_flag", "value": "yes"},
                {"type": "journal", "text": "Test journal line."},
        ])
        Assert.assert_true(bool(result.get("ok", false)), "apply_actions ok")
        Assert.assert_true((result.get("errors", []) as Array).is_empty(), "ошибок нет")
        Assert.assert_eq(String(QuestManager.get_state("quest_guard_request").get("state", "")),
                        "in_progress", "start_quest выполнен")
        Assert.assert_true(ch.inventory.count_item("wolf_pelt") == 1, "give_item")
        Assert.assert_eq(Game.gold, gold_before + 10, "give_gold")
        Assert.assert_eq(Game.world_flags.get("p8_test_flag", ""), "yes", "set_flag")
        Assert.assert_true(String(QuestManager.journal_entries().back().get("text", "")) == "Test journal line.",
                        "journal-действие добавляет запись типа dialogue")
        Assert.assert_true(LocationManager.is_unlocked("forest"), "unlock_location forest (уже открыт — no-op)")
        # Неизвестный тип — ошибка в списке, остальные выполняются.
        var bad := dm.apply_actions([{"type": "no_such_action"}, {"type": "give_gold", "amount": 5}])
        Assert.assert_false(bool(bad.get("ok", true)), "unknown action -> ok=false")
        Assert.assert_eq(Game.gold, gold_before + 15, "give_gold после ошибки выполнился")
        Assert.end_case()


func _test_take_item_flow() -> void:
        Assert.begin_case("p8_dialogue_actions: take_item успех/отказ + complete_quest действие")
        Game.new_game(501)
        var dm := DialogueManager
        var ch := Game.get_active_character()
        ch.inventory.clear()
        ch.add_to_inventory("wolf_pelt", 1)
        var ok_result := dm.apply_actions([{"type": "take_item", "item_id": "wolf_pelt", "count": 1}])
        Assert.assert_true(bool(ok_result.get("ok", false)), "take_item есть — ok")
        Assert.assert_true(ch.inventory.count_item("wolf_pelt") == 0, "pelt забран")
        var fail_result := dm.apply_actions([{"type": "take_item", "item_id": "wolf_pelt", "count": 1}])
        Assert.assert_false(bool(fail_result.get("ok", true)), "take_item без предмета — отказ")
        Assert.assert_true(String((fail_result.get("errors", []) as Array)[0]).contains("not in inventory"),
                        "причина not in inventory")
        # complete_quest действием диалога.
        QuestManager.start_quest("quest_rats_in_cellar")
        dm.apply_actions([{"type": "complete_quest", "quest_id": "quest_rats_in_cellar"}])
        Assert.assert_eq(String(QuestManager.get_state("quest_rats_in_cellar").get("state", "")),
                        "completed", "complete_quest действием")
        # learn_spell: отказ без золота (fire_bolt 100, золота мало).
        Game.add_gold(-Game.gold)
        var learn := dm.apply_actions([{"type": "learn_spell", "spell_id": "fire_bolt"}])
        Assert.assert_false(bool(learn.get("ok", true)), "learn_spell без золота — отказ")
        Assert.end_case()
