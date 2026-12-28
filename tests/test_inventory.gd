# test_inventory.gd — реальная Inventory: add/remove/count/split/вес-лимит/
# переполнение (замена зеркал check_p4 секций Inventory).
extends RefCounted


func run_all() -> void:
        _test_weight_limit_formula()
        _test_add_remove_count()
        _test_stackable_and_split()
        _test_weight_overflow()


func _make_ch(str_v: int) -> Character:
        # vivien: стартовое снаряжение без бонусов — eff_str == str после recalc.
        var ch := Game.make_character("vivien", 1)
        ch.str = str_v
        ch.recalc_stats()  # обновляет _stat_bonuses для get_effective_str()
        return ch


func _test_weight_limit_formula() -> void:
        Assert.begin_case("inventory: вес-лимит limit = 20 + str*1.5 (мануал p.12)")
        var ch10 := _make_ch(10)
        Assert.assert_approx(ch10.get_weight_limit(), 35.0, 0.01, "str 10 -> 35.0 kg")
        var ch30 := _make_ch(30)
        Assert.assert_approx(ch30.get_weight_limit(), 65.0, 0.01, "str 30 -> 65.0 kg (Ervin lvl 14)")
        var ch50 := _make_ch(50)
        Assert.assert_approx(ch50.get_weight_limit(), 95.0, 0.01, "str 50 -> 95.0 kg")
        Assert.assert_true(Inventory.get_weight_limit(null) == INF, "owner null -> INF (INF не проходит через abs-допуск)")
        # Бонус снаряжения усиливает переносимость (BALANCE.md: str 32 -> 68).
        ch30.inventory.clear()
        ch30.equipment.slots["artifact1"] = "ring_of_strength"
        ch30.recalc_stats()
        Assert.assert_approx(ch30.get_weight_limit(), 68.0, 0.01, "str 30 + ring_of_strength -> 68.0")
        Assert.end_case()


func _test_add_remove_count() -> void:
        Assert.begin_case("inventory: add/remove/count/get_all_stacks")
        var ch := _make_ch(30)
        var inv := ch.inventory
        inv.clear()
        Assert.assert_true(inv.add_item("iron_dagger", 1, ch), "add iron_dagger")
        Assert.assert_true(inv.add_item("iron_dagger", 2, ch), "add ещё 2 (не стакуемое -> отдельные стаки)")
        Assert.assert_eq(inv.count_item("iron_dagger"), 3, "count = 3")
        Assert.assert_eq(inv.get_all_stacks().size(), 3, "не-стакуемое -> 3 отдельных стака")
        Assert.assert_approx(inv.get_total_weight(), 1.5, 0.001, "вес 3x0.5 = 1.5 kg")
        Assert.assert_true(inv.remove_item("iron_dagger", 2), "remove 2")
        Assert.assert_eq(inv.count_item("iron_dagger"), 1, "остался 1")
        Assert.assert_false(inv.remove_item("iron_dagger", 5), "remove больше, чем есть -> false")
        Assert.assert_false(inv.remove_item("no_such_item", 1), "неизвестный id -> false")
        Assert.assert_false(inv.add_item("no_such_item", 1, ch), "add неизвестного -> false")
        Assert.assert_eq(inv.count_item("iron_dagger"), 1, "после неудачных операций count не изменился")
        Assert.end_case()


func _test_stackable_and_split() -> void:
        Assert.begin_case("inventory: стаки и split 5 -> 3+2 (пример промпта P4)")
        var ch := _make_ch(30)
        var inv := ch.inventory
        inv.clear()
        Assert.assert_true(inv.add_item("bread", 5, ch), "add 5 bread")
        var stacks := inv.get_all_stacks()
        Assert.assert_eq(stacks.size(), 1, "5 bread -> один стак")
        Assert.assert_eq(int(stacks[0]["count"]), 5, "размер стака 5")
        Assert.assert_true(inv.split_stack("bread", 2), "split 2 от стака")
        stacks = inv.get_all_stacks()
        Assert.assert_eq(stacks.size(), 2, "после split два стака")
        var counts := [int(stacks[0]["count"]), int(stacks[1]["count"])]
        counts.sort()
        Assert.assert_true(counts[0] == 2 and counts[1] == 3, "стаки 3 + 2")
        Assert.assert_false(inv.split_stack("bread", 10), "split больше размера -> false")
        Assert.assert_false(inv.split_stack("iron_dagger", 1), "split отсутствующего -> false")
        # Суммарный вес не меняется при split.
        Assert.assert_approx(inv.get_total_weight(), 1.5, 0.001, "вес после split тот же")
        # Раскладка по max_stack: bread max_stack? добавляем сверх — новый стак.
        inv.clear()
        Assert.assert_true(inv.add_item("bread", 51, ch), "add 51 bread")
        var total_stacks := inv.get_all_stacks()
        var bread_stack_size := DB.get_item_data("bread").max_stack
        Assert.assert_eq(int(total_stacks[0]["count"]), bread_stack_size, "первый стак до max_stack")
        Assert.end_case()


func _test_weight_overflow() -> void:
        Assert.begin_case("inventory: переполнение по весу — false, предмет не потерян")
        var ch := _make_ch(10)  # лимит 35 kg
        var inv := ch.inventory
        inv.clear()
        var load_before := ch.get_total_load()
        # chain_mail 12 kg: 2 шт = 24 kg — влезает (load ~24 < 35).
        Assert.assert_true(inv.add_item("chain_mail", 2, ch), "2x chain_mail (24 kg) влезают")
        # plate_armor 15 kg: 24 + 15 = 39 > 35 — не влезает.
        Assert.assert_false(inv.add_item("plate_armor", 1, ch), "plate_armor поверх 24 kg -> false (перегруз)")
        Assert.assert_eq(inv.count_item("plate_armor"), 0, "plate_armor не попал в сумку")
        Assert.assert_eq(inv.count_item("chain_mail"), 2, "chain_mail не потерян")
        Assert.assert_approx(ch.get_total_load() - load_before, 24.0, 0.001, "Load вырос ровно на 24 kg")
        # Пограничный случай: суммарно ровно до лимита (базовый Load vivien 9.0 kg
        # + 26.0 kg предметов = 35.0 kg при str 10) — допускается (<= limit + 0.001).
        inv.clear()
        Assert.assert_true(inv.add_item("chain_mail", 1, ch), "9+12=21")
        Assert.assert_true(inv.add_item("iron_shield", 1, ch), "21+5=26")
        Assert.assert_true(inv.add_item("iron_helmet", 1, ch), "26+3.5=29.5")
        Assert.assert_true(inv.add_item("war_hammer", 1, ch), "29.5+5.5=35.0 — ровно лимит")
        Assert.assert_false(inv.add_item("key_rusty", 1, ch), "35.05 > 35 — даже 0.05 кг не влезает")
        Assert.assert_approx(ch.get_total_load(), 35.0, 0.001, "Load ровно 35.0")
        Assert.end_case()
