# test_p7_statuses.gd — статусы боя P7 (промпт 5.1): bless (melee/magic ×1.2),
# shield (защиты ×1.5), curse (защиты ×0.8), тик poison, баффы вне боя едут
# в бой (from_character) и снимаются на конце боя (until_battle_end).
extends RefCounted

var _solo_party: Array[Character] = []


func run_all() -> void:
        _test_bless_melee_magic()
        _test_shield_and_curse_defences()
        _test_poison_tick_floor()
        _test_out_of_battle_buff_enters_battle()
        _test_buff_removed_after_battle()


func _ervin14() -> Character:
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        return Game.get_active_character()


func _make_manager_solo(enemy_ids: Array[String], difficulty: int = 1) -> BattleManager:
        var manager := BattleManager.new()
        manager.start_battle(_solo_party, [0], enemy_ids, difficulty)
        return manager


func _test_bless_melee_magic() -> void:
        Assert.begin_case("p7_statuses: bless — melee/magic ×1.2 у combatant")
        Game.new_game(400)
        var ervin := _ervin14()
        var combatant := BattleCombatant.from_character(ervin, 0)
        var melee_base := combatant.get_melee_power()   # 256
        var magic_base := combatant.get_magic_power()   # 154
        combatant.add_status("bless", 3, {"stat_bonus": {"melee": 0.2, "magic": 0.2}})
        Assert.assert_eq(combatant.get_melee_power(), int(round(float(melee_base) * 1.2)),
                        "melee ×1.2 (256 -> 307)")
        Assert.assert_eq(combatant.get_magic_power(), int(round(float(magic_base) * 1.2)),
                        "magic ×1.2")
        # Два bless не суммируются (тот же статус обновляет срок — решение P7).
        combatant.add_status("bless", 5, {})
        Assert.assert_eq(combatant.get_melee_power(), int(round(float(melee_base) * 1.2)),
                        "повторный bless не усиливает (тот же статус)")
        # Тик раунда гасит срок (5-1=4 после обновления до 5).
        combatant.tick_round_statuses()
        var turns := 99
        for entry in combatant.statuses:
                if String(entry.get("name", "")) == "bless":
                        turns = int(entry.get("turns", 0))
        Assert.assert_eq(turns, 4, "тик раунда уменьшил срок (5-1=4)")
        Assert.end_case()


func _test_shield_and_curse_defences() -> void:
        Assert.begin_case("p7_statuses: shield ×1.5 и curse ×0.8 (сумма модификаторов)")
        Game.new_game(400)
        var ervin := _ervin14()
        var combatant := BattleCombatant.from_character(ervin, 0)
        var pierce_base := int(combatant.current_defences.get("pierce", 0))  # 298
        combatant.add_status("shield", 3, {"defence_bonus": 0.5})
        Assert.assert_eq(combatant.get_defence("pierce"), int(round(float(pierce_base) * 1.5)),
                        "shield: pierce ×1.5")
        combatant.add_status("curse", 3, {"defence_penalty": 0.2})
        Assert.assert_eq(combatant.get_defence("pierce"), int(round(float(pierce_base) * 1.3)),
                        "shield+curse: множитель 1.5-0.2=1.3")
        combatant.remove_status("shield")
        Assert.assert_eq(combatant.get_defence("pierce"), int(round(float(pierce_base) * 0.8)),
                        "curse alone: pierce ×0.8")
        Assert.assert_eq(combatant.get_defence("fire"), int(round(
                        float(int(combatant.current_defences.get("fire", 0))) * 0.8)),
                        "curse действует на все 7 защит")
        Assert.end_case()


func _test_poison_tick_floor() -> void:
        Assert.begin_case("p7_statuses: poison тик не убивает (пол 1 HP), burning убивает")
        Game.new_game(400)
        var ervin := _ervin14()
        var combatant := BattleCombatant.from_character(ervin, 0)
        combatant.current_hp = 2
        combatant.add_status("poisoned", 3)
        var result := combatant.tick_round_statuses()
        Assert.assert_true(int(result.get("poison", 0)) > 0, "poison нанёс урон")
        Assert.assert_eq(combatant.current_hp, 1, "poison оставил 1 HP (не убивает)")
        Assert.assert_true(combatant.is_alive(), "жив после яда")
        # Poison повторно: урон 0 (уже 1 HP), статус истёк (turns 2-1=1? нет —
        # тик декрементит до 2: было 3, после тика 2 — статус ещё жив).
        var result2 := combatant.tick_round_statuses()
        Assert.assert_eq(int(result2.get("poison", 0)), 0, "на 1 HP яд не наносит урон")
        # Burning убивает.
        combatant.current_hp = 5
        combatant.add_status("burning", 2)
        combatant.tick_round_statuses()
        Assert.assert_false(combatant.is_alive(), "burning убил (hp 0)")
        Assert.end_case()


func _test_out_of_battle_buff_enters_battle() -> void:
        Assert.begin_case("p7_statuses: бафф вне боя (bless) входит в бой через from_character")
        Game.new_game(400)
        var lyra: Character = Game.party[2]
        Assert.assert_true(lyra.learn_spell("bless"), "lyra изучает bless")
        Assert.assert_true(bool(lyra.cast_spell("bless").get("ok", false)),
                        "lyra (Adept) кастует bless вне боя")
        Assert.assert_eq(lyra.statuses.size(), 1, "статус на Character")
        var combatant := BattleCombatant.from_character(lyra, 1)
        Assert.assert_true(combatant.has_status("bless"), "combatant получил bless из Character")
        var melee_base := combatant.current_melee_power
        Assert.assert_eq(combatant.get_melee_power(), int(round(float(melee_base) * 1.2)),
                        "melee усилен в бою")
        # Не-баффовые статусы Character (например item-cure записи) НЕ копируются.
        lyra.statuses.append({"name": "poisoned", "turns": 2})
        var combatant2 := BattleCombatant.from_character(lyra, 1)
        Assert.assert_false(combatant2.has_status("poisoned"),
                        "обычные статусы не переносятся (только until_battle_end)")
        Assert.end_case()


func _test_buff_removed_after_battle() -> void:
        Assert.begin_case("p7_statuses: после боя until_battle_end-бафф снят с Character")
        Game.new_game(400)
        var lyra: Character = Game.party[2]
        Assert.assert_true(lyra.learn_spell("bless"), "lyra изучает bless")
        Assert.assert_true(bool(lyra.cast_spell("bless").get("ok", false)), "bless перед боем")
        _solo_party = [lyra]
        var manager := _make_manager_solo(["rat"] as Array[String])
        var steps := 0
        while not manager.finished and steps < 40:
                steps += 1
                var actor := manager.current_actor
                if actor == null:
                        break
                if actor.is_player_side:
                        manager.execute_player_action({"type": "attack", "target_idx": 0})
                else:
                        manager.execute_enemy_action()
        Assert.assert_true(manager.finished, "бой с крысой завершён")
        Assert.assert_eq(manager.result, "victory", "victory")
        Assert.assert_eq(lyra.statuses.size(), 0,
                        "bless снят с Character после боя (решение P7)")
        Assert.end_case()
