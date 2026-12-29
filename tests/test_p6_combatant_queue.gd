# test_p6_combatant_queue.gd — BattleCombatant и TurnQueue (промпт 7.1).
extends RefCounted


func run_all() -> void:
        _test_combatant_wraps_character()
        _test_combatant_enemy_difficulty()
        _test_damage_heal_mana_clamps()
        _test_statuses()
        _test_turn_queue_order()
        _test_turn_queue_remove_dead()


func _test_combatant_wraps_character() -> void:
        Assert.begin_case("combatant: обёртка Character сохраняет статы")
        Game.new_game(100)
        var ervin: Character = null
        for ch in Game.party:
                if ch.data.id == "ervin":
                        ervin = ch
        Assert.assert_not_null(ervin, "Ervin в партии")
        var c := BattleCombatant.from_character(ervin, 0)
        Assert.assert_true(c.is_player_side, "is_player_side")
        Assert.assert_eq(c.current_hp, ervin.hp, "hp перенесён")
        Assert.assert_eq(c.current_melee_power, ervin.get_melee_power(), "melee_power перенесён")
        Assert.assert_eq(c.current_magic_power, ervin.get_magic_power(), "magic_power перенесён")
        Assert.assert_eq(c.current_defences.get("pierce", 0), ervin.get_defence("pierce"), "pierce перенесён")
        Assert.assert_eq(c.current_initiative, ervin.dex, "initiative = dex")
        Assert.assert_eq(c.row, 0, "ряд из аргумента")
        Assert.assert_true(c.is_alive(), "жив")
        Assert.end_case()


func _test_combatant_enemy_difficulty() -> void:
        Assert.begin_case("combatant: враг масштабируется difficulty при спавне")
        var rat_raw := DB.get_enemy("rat")
        var rat := EnemyData.from_dict(rat_raw)
        var easy := BattleCombatant.from_enemy(rat, 0, 0)
        var normal := BattleCombatant.from_enemy(rat, 0, 1)
        var hard := BattleCombatant.from_enemy(rat, 0, 2)
        # P9 (баланс v6): rat 130 -> Easy 91 / Normal 130 / Hard 169; melee 280 -> 196/280/364.
        Assert.assert_eq(easy.current_hp, 91, "Easy hp 91")
        Assert.assert_eq(normal.current_hp, 130, "Normal hp 130")
        Assert.assert_eq(hard.current_hp, 169, "Hard hp 169")
        Assert.assert_eq(easy.current_melee_power, 196, "Easy melee 196 (280*0.7)")
        Assert.assert_eq(hard.current_melee_power, 364, "Hard melee 364 (280*1.3)")
        Assert.assert_eq(normal.source_id, "rat#0", "source_id rat#0")
        Assert.assert_false(normal.is_player_side, "не player side")
        Assert.assert_eq(normal.current_initiative, rat.total_initiative(), "initiative из данных")
        Assert.end_case()


func _test_damage_heal_mana_clamps() -> void:
        Assert.begin_case("combatant: take_damage/heal/spend_mana с клампами")
        Game.new_game(101)
        var vivien: Character = Game.party[0]
        var c := BattleCombatant.from_character(vivien, 0)
        var max_hp := c.max_hp_of()
        var applied := c.take_damage(max_hp + 50)
        Assert.assert_eq(applied, max_hp, "урон не превышает max_hp")
        Assert.assert_false(c.is_alive(), "умер при полном уроне")
        Assert.assert_eq(c.current_hp, 0, "hp == 0")
        Assert.assert_eq(c.heal(10), 0, "мёртвый не лечится")
        c.current_hp = 5
        c.alive = true
        Assert.assert_eq(c.heal(999), max_hp - 5, "лечение клампится к max")
        Assert.assert_false(c.spend_mana(c.current_mp + 1), "маны не хватает -> false")
        var mp_before := c.current_mp
        Assert.assert_true(c.spend_mana(1), "трата маны ок")
        Assert.assert_eq(c.current_mp, mp_before - 1, "мана уменьшилась")
        Assert.assert_eq(c.hp_ratio(), 1.0, "ratio 1.0 после полного лечения")
        Assert.end_case()


func _test_statuses() -> void:
        Assert.begin_case("combatant: статусы — defend/poisoned/burning тики")
        Game.new_game(102)
        var ch: Character = Game.party[0]
        var c := BattleCombatant.from_character(ch, 0)
        Assert.assert_false(c.has_status("defending"), "статусов нет")
        c.add_status("defending", 2)
        Assert.assert_true(c.has_status("defending"), "defending добавлен")
        Assert.assert_true(BattleFormulas.effective_defence(c, "pierce") \
                        > c.get_defence("pierce"), "defend повышает эффективную защиту")
        c.remove_status("defending")
        Assert.assert_false(c.has_status("defending"), "defending снят")
        Assert.assert_eq(BattleFormulas.effective_defence(c, "pierce"), c.get_defence("pierce"),
                        "без defend защита базовая")
        # Яд: тик жжёт, но не убивает (останавливается на 1 HP).
        c.current_hp = c.max_hp_of()
        c.add_status("poisoned", 3)
        var tick := c.tick_round_statuses()
        Assert.assert_true(int(tick["poison"]) > 0, "яд нанёс урон")
        Assert.assert_true(c.is_alive(), "яд не убил")
        Assert.assert_eq(int(tick["poison"]) + c.current_hp, c.max_hp_of(), "яд уронил до 1 HP минимум")
        Assert.assert_true(c.has_status("poisoned"), "ещё 2 тика срока")
        c.tick_round_statuses()
        c.tick_round_statuses()
        Assert.assert_false(c.has_status("poisoned"), "срок вышел — статус снят")
        # Горение: убивает (take_damage, не stop-at-1).
        var weak := BattleCombatant.from_character(ch, 0)
        weak.current_hp = 3
        weak.add_status("burning", 2)
        var burn_tick := weak.tick_round_statuses()
        Assert.assert_true(int(burn_tick["burning"]) >= 3, "горение сняло 3+ HP")
        Assert.assert_false(weak.is_alive(), "горение убивает")
        Assert.end_case()


func _test_turn_queue_order() -> void:
        Assert.begin_case("turn_queue: сортировка по initiative desc, тай-брейк source_id")
        Game.new_game(103)
        var combatants: Array[BattleCombatant] = []
        var idx := 0
        for ch in Game.party:
                var c := BattleCombatant.from_character(ch, 0)
                c.current_initiative = 10 - idx  # 10, 9, 8, 7
                combatants.append(c)
                idx += 1
        var queue := TurnQueue.build(combatants)
        var order: Array[String] = []
        while not queue.is_empty():
                var actor := queue.next()
                order.append(actor.source_id)
        Assert.assert_eq(order.size(), 4, "все 4 в очереди")
        Assert.assert_true(order[0] != order[1], "порядок различается")
        # Проверка сортировки по убыванию инициативы: пересобираем и сверяем.
        var again := TurnQueue.build(combatants)
        var prev := 100
        var sorted_desc := true
        while not again.is_empty():
                var actor := again.next()
                if actor.current_initiative > prev:
                        sorted_desc = false
                prev = actor.current_initiative
        Assert.assert_true(sorted_desc, "initiative не возрастает")
        # Тай-брейк: одинаковая инициатива — по source_id asc.
        var tied: Array[BattleCombatant] = []
        for ch in Game.party:
                var c := BattleCombatant.from_character(ch, 0)
                c.current_initiative = 5
                tied.append(c)
        var tie_queue := TurnQueue.build(tied)
        var first := tie_queue.next()
        var second := tie_queue.next()
        Assert.assert_true(String(first.source_id) < String(second.source_id),
                        "тай-брейк: '%s' < '%s' (asc)" % [first.source_id, second.source_id])
        Assert.end_case()


func _test_turn_queue_remove_dead() -> void:
        Assert.begin_case("turn_queue: remove_dead убирает павших из остатка")
        Game.new_game(104)
        var combatants: Array[BattleCombatant] = []
        var i := 0
        for ch in Game.party:
                var c := BattleCombatant.from_character(ch, 0)
                c.current_initiative = 20 - i
                if i == 1:
                        c.take_damage(c.current_hp)  # второй в очереди мёртв
                combatants.append(c)
                i += 1
        var queue := TurnQueue.build(combatants)
        var first := queue.next()
        Assert.assert_not_null(first, "первый жив")
        queue.remove_dead()
        Assert.assert_eq(queue.size(), 3, "павший удалён (4 -> 3)")
        var second := queue.next()
        Assert.assert_not_null(second, "второй (после мёртвого) вернулся")
        Assert.assert_true(second.is_alive(), "вернулся живой")
        var left := queue.remaining()
        Assert.assert_eq(left.size(), 1, "в остатке 1 живой (инициатива 17; 18 уже походил)")
        for c in left:
                Assert.assert_true(c.is_alive(), "в остатке только живые")
        Assert.end_case()
