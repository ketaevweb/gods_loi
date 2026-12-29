# test_p9_camp.gd — лагерь (P9 BLOCK 2): гейты can_rest, расход/насыщение,
# полное восстановление, время до 06:00, журнал «Rested at ...», BlackBox.
extends RefCounted


func run_all() -> void:
        _test_can_rest_gates()
        _test_rest_flow()
        _test_journal_entry()


func _test_can_rest_gates() -> void:
        Assert.begin_case("p9_camp: can_rest — гейты еды/воды/живых")
        Game.new_game(9000)
        var camp: Node = (load("res://scripts/ui/CampWindow.gd") as GDScript).new()
        # Логика вызывается БЕЗ добавления в дерево (headless-ok).
        var alive: Array = camp._alive_characters()
        Assert.assert_true(alive.size() >= 1, "живые герои есть")
        var check: Dictionary = camp.can_rest()
        Assert.assert_true(bool(check.get("ok", false)),
                        "стартовые припасы достаточны: %s" % String(check.get("reason", "")))
        # Убираем всю еду из сумок — отдых должен запрещаться.
        for ch in Game.party:
                if ch == null or ch.inventory == null:
                        continue
                for stack in ch.inventory.get_all_stacks():
                        var item := DB.get_item_data(String(stack.get("item_id", "")))
                        if camp._is_food(item):
                                ch.inventory.remove_item(String(stack.get("item_id", "")),
                                                int(stack.get("count", 0)))
        var check2: Dictionary = camp.can_rest()
        Assert.assert_false(bool(check2.get("ok", false)), "без еды отдых запрещён")
        Assert.assert_true(String(check2.get("reason", "")).begins_with("Not enough food"),
                        "причина «Not enough food — need N, have M» (en)")
        Assert.end_case()
        camp.free()


func _test_rest_flow() -> void:
        Assert.begin_case("p9_camp: rest — расход 1+1, полное hp/mp, время до 06:00")
        Game.new_game(9001)
        var camp: Node = (load("res://scripts/ui/CampWindow.gd") as GDScript).new()
        var ch := Game.get_active_character()
        ch.hp = maxi(1, ch.max_hp / 3)
        ch.mp = 0
        ch.food = 100.0
        ch.water = 100.0
        var food_before: int = camp._pool_count(camp._is_food)
        var water_before: int = camp._pool_count(camp._is_water)
        var result: Dictionary = camp.rest()
        Assert.assert_true(bool(result.get("ok", false)), "rest() ok: %s" % String(result.get("reason", "")))
        Assert.assert_true(int(result.get("hours", 0)) >= 1, "часы до утра >= 1")
        Assert.assert_eq(ch.hp, ch.max_hp, "HP полное")
        Assert.assert_eq(ch.mp, ch.max_mp, "MP полное")
        Assert.assert_true(ch.food < 100.0, "food снизился (−25 + съеденное)")
        Assert.assert_true(ch.water < 100.0, "water снизился (−30 + выпитое)")
        Assert.assert_true(camp._pool_count(camp._is_food) <= food_before - 1, "1 еда израсходована")
        Assert.assert_true(camp._pool_count(camp._is_water) <= water_before - 1, "1 вода израсходована")
        Assert.assert_true(Game.time_minutes == Game.START_HOUR_MINUTES,
                        "утро 06:00 после отдыха")
        Assert.end_case()
        camp.free()


func _test_journal_entry() -> void:
        Assert.begin_case("p9_camp: журнал «Rested at ... until Day N, 06:00» (event)")
        Game.new_game(9002)
        var camp: Node = (load("res://scripts/ui/CampWindow.gd") as GDScript).new()
        var before: int = QuestManager.journal_entries().size()
        camp.rest()
        var entries: Array = QuestManager.journal_entries()
        # rest() может дать +2 (запись отдыха + «Day N begins» при переходе суток).
        Assert.assert_true(entries.size() >= before + 1, "+1..2 записи")
        var last: Dictionary = entries.back()
        Assert.assert_true(String(last.get("text", "")).begins_with("Rested at"),
                        "текст начинается с Rested at")
        Assert.assert_true(String(last.get("text", "")).contains("06:00"),
                        "timestamp утра в тексте")
        Assert.assert_eq(String(last.get("timestamp", "")), "Day 2, 06:00",
                        "P9: timestamp игрового времени")
        Assert.assert_eq(String(last.get("type", "")), "event", "тип event")
        Assert.end_case()
        camp.free()
