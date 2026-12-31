# test_p13_auto_consume.gd — P13 BLOCK 3: AUTO-CONSUME FOOD/WATER.
# Пассивный дренаж (1%/час еда, 1.5%/час вода — мануал p.35), авто-подкрепление
# при food/water < threshold (приоритет bread -> dried_meat -> trail_ration,
# waterskin_small -> full), все живые герои партии, гейт Settings.auto_consume_food,
# лагерь (P9) не дублирует дренаж (advance_time(..., false)), fast_travel (4 ч)
# тоже расходует припасы.
extends RefCounted


func run_all() -> void:
        await _frames(2)
        _test_passive_drain()
        _test_auto_consume_priority_and_threshold()
        _test_no_food_and_disabled()
        _test_all_party_members()
        _test_camp_no_double_drain()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _clean_active() -> Character:
        # Чистая сцена: сумка без припасов — тесты кладут свои (гигиена от
        # стартовых bread/waterskin героев).
        Game.new_game(13030)
        var ch := Game.party[0]
        for slot in ch.equipment.slots.keys():
                ch.equipment.slots[String(slot)] = ""
        ch.inventory.clear()
        return ch


## 3а: пассивный дренаж 1%/ч еда, 1.5%/ч вода; drain_supplies=false не трогает.
func _test_passive_drain() -> void:
        Assert.begin_case("p13_auto_consume: дренаж 600 мин = -10%/-15%, выключаемый")
        var ch := _clean_active()
        var food_before := ch.food
        var water_before := ch.water
        Game.advance_time(600)  # 10 часов
        Assert.assert_true(absf(ch.food - (food_before - 10.0)) < 0.001, "еда -10% за 10 ч (%.2f)" % ch.food)
        Assert.assert_true(absf(ch.water - (water_before - 15.0)) < 0.001, "вода -15% за 10 ч (%.2f)" % ch.water)
        # drain_supplies=false — расхода нет (ветка лагеря).
        var food2 := ch.food
        var water2 := ch.water
        Game.advance_time(600, false)
        Assert.assert_true(absf(ch.food - food2) < 0.001, "drain_supplies=false: еда не меняется")
        Assert.assert_true(absf(ch.water - water2) < 0.001, "drain_supplies=false: вода не меняется")
        Assert.end_case()


## 3б: порог и приоритет (bread первым), вода waterskin_small первым.
func _test_auto_consume_priority_and_threshold() -> void:
        Assert.begin_case("p13_auto_consume: порог 25% — при 20 ест, при 30 нет; приоритет bread")
        var ch := _clean_active()
        # threshold default 25; food 30 > 25 — при +10 мин дренажа НЕ ест.
        Settings.values["auto_consume_food"] = true
        Settings.values["auto_consume_threshold"] = 25
        ch.food = 30.0
        ch.add_to_inventory("bread", 2)
        ch.add_to_inventory("dried_meat")
        Game.advance_time(10)  # -0.17%
        Assert.assert_eq(ch.inventory.count_item("bread"), 2, "30% > 25%: хлеб не тронут")
        Assert.assert_eq(ch.inventory.count_item("dried_meat"), 1, "мясо не тронуто")
        # Ниже порога — ест ХЛЕБ (приоритет), потом мясо если всё ещё голоден.
        ch.food = 20.0
        Game.advance_time(10)
        Assert.assert_eq(ch.inventory.count_item("bread"), 1, "ниже порога: 1 хлеб съеден")
        Assert.assert_true(absf(ch.food - (20.0 - 0.17 + 15.0)) < 1.0,
                        "food = 20 - дренаж + 15 (%.2f)" % ch.food)
        # Приоритет: хлеб кончился — сушёное мясо (хлеб поднял до ~24.8 < 25 —
        # едим ДО порога, мясо тоже уходит).
        ch.food = 10.0
        Game.advance_time(10)
        Assert.assert_eq(ch.inventory.count_item("bread"), 0, "второй хлеб съеден")
        Assert.assert_true(ch.food > 25.0, "food выше порога после двух приёмов (%.2f)" % ch.food)
        Assert.assert_eq(ch.inventory.count_item("dried_meat"), 0,
                        "мясо съедено (хлеб поднял до ~24.8 < 25 — едим до порога)")
        # Вода: waterskin_small (+25) раньше waterskin_full (+50).
        ch.water = 10.0
        ch.add_to_inventory("waterskin_small")
        ch.add_to_inventory("waterskin_full")
        Game.advance_time(10)
        Assert.assert_eq(ch.inventory.count_item("waterskin_small"), 0, "малая фляга выпита первой")
        Assert.assert_eq(ch.inventory.count_item("waterskin_full"), 1, "полная фляга не тронута")
        Assert.assert_true(ch.water > 25.0, "вода поднялась (+25 - дренаж)")
        Assert.end_case()


## 3в: нет припасов — пропуск с reason; выключенная опция не ест даже при 10%.
func _test_no_food_and_disabled() -> void:
        Assert.begin_case("p13_auto_consume: нет еды -> skipped; опция off -> не ест")
        var ch := _clean_active()
        Settings.values["auto_consume_food"] = true
        ch.food = 10.0
        var result: Dictionary = ch.try_auto_consume(25.0)
        Assert.assert_true((result.get("consumed", []) as Array).is_empty(), "consumed пуст")
        var skipped: Array = result.get("skipped", [])
        Assert.assert_true(skipped.size() >= 1, "skipped содержит запись")
        Assert.assert_eq(String((skipped[0] as Dictionary).get("reason", "")), "no_food_items",
                        "reason = no_food_items")
        Assert.assert_true(absf(ch.food - 10.0) < 0.001, "food остался 10 (нечего есть)")
        # Опция выключена — advance_time не ест даже при голоде и хлебе в сумке.
        Settings.values["auto_consume_food"] = false
        ch.add_to_inventory("bread", 1)
        ch.food = 10.0
        Game.advance_time(60)
        Assert.assert_eq(ch.inventory.count_item("bread"), 1, "опция off: хлеб не съеден")
        Assert.assert_true(absf(ch.food - 9.0) < 0.01, "опция off: дренаж работает, еды нет (-1% за час)")
        Settings.values["auto_consume_food"] = true
        Assert.end_case()


## 3г: ВСЕ живые герои партии едят (решение P13: не только активный).
func _test_all_party_members() -> void:
        Assert.begin_case("p13_auto_consume: вся партия — у каждого хлеб съеден при голоде")
        Game.new_game(13031)
        for ch in Game.party:
                for slot in ch.equipment.slots.keys():
                        ch.equipment.slots[String(slot)] = ""
                ch.inventory.clear()
                ch.add_to_inventory("bread", 2)
                ch.food = 10.0
                ch.hp = ch.max_hp  # все живы
        Settings.values["auto_consume_threshold"] = 20  # один хлеб (+15) достаточен
        Game.advance_time(10)
        Settings.values["auto_consume_threshold"] = 25
        for ch in Game.party:
                Assert.assert_eq(ch.inventory.count_item("bread"), 1,
                                "%s: 1 из 2 хлебов съеден (до порога 20)" % ch.data.id)
                Assert.assert_true(ch.food > 20.0, "%s: food поднялся (%.1f)" % [ch.data.id, ch.food])
        Assert.end_case()


## 3д: лагерь P9 не дублирует пассивный дренаж (advance_time(..., false)).
func _test_camp_no_double_drain() -> void:
        Assert.begin_case("p13_auto_consume: лагерь — только свой FOOD_DRAIN/WATER_DRAIN")
        var ch := _clean_active()
        Settings.values["auto_consume_food"] = true
        Settings.values["auto_consume_threshold"] = 10
        ch.food = 60.0
        ch.water = 90.0
        # Лагерь списывает -25 food / -30 water и зовёт advance_time(until_morning, false):
        # эмулируем РОВНО этот контракт (без UI): ручной дренаж + advance без дренажа.
        ch.food = clampf(ch.food - 25.0, 0.0, 100.0)
        ch.water = clampf(ch.water - 30.0, 0.0, 100.0)
        Game.advance_time(480, false)  # 8 часов до утра — дренаж ВЫКЛЮЧЕН
        Assert.assert_true(absf(ch.food - 35.0) < 0.001, "food = 35 (только лагерный -25, без пассивного)")
        Assert.assert_true(absf(ch.water - 60.0) < 0.001, "water = 60 (только лагерный -30)")
        Assert.end_case()
