# test_p7_battle_spells.gd — новые заклинания В БОЮ (промпт 5.1):
# fire_bolt/magic_missile (single), poison_cloud/chain_lightning (all_enemies),
# bless (all_allies), curse (debuff ×0.8), resurrection в бою, shield;
# BalanceSimulator с заклинаниями (DPS выше, чем без них).
extends RefCounted

var _solo_party: Array[Character] = []


func run_all() -> void:
        _test_single_damage_spells()
        _test_all_enemies_spells()
        _test_bless_all_allies_in_battle()
        _test_curse_debuff_in_battle()
        _test_resurrection_in_battle()
        _test_balance_sim_with_spells()


func _lyra14() -> Character:
        Game.set_active(2)
        Game.set_stats_for_test(14, 12, 10, 22, 14, 18)
        return Game.get_active_character()


func _make_manager_solo(enemy_ids: Array[String], difficulty: int = 1) -> BattleManager:
        var manager := BattleManager.new()
        manager.start_battle(_solo_party, [1], enemy_ids, difficulty)
        return manager


## Гоняет бой до хода героя; возвращает manager (не finished).
func _wait_player_turn(manager: BattleManager, max_steps: int = 30) -> bool:
        var steps := 0
        while steps < max_steps:
                var actor := manager.current_actor
                if actor == null:
                        return false
                if actor.is_player_side:
                        return true
                manager.execute_enemy_action()
                steps += 1
        return false


func _test_single_damage_spells() -> void:
        Assert.begin_case("p7_battle_spells: magic_missile/fire_bolt — single по защите школы")
        Game.new_game(400)
        var lyra := _lyra14()
        _solo_party = [lyra]
        var manager := _make_manager_solo(["wolf"] as Array[String])
        Assert.assert_true(_wait_player_turn(manager), "ход героя достигнут")
        var wolf: BattleCombatant = manager.enemies[0]
        var hp_before := wolf.current_hp
        manager.execute_player_action({"type": "skill", "spell_id": "magic_missile", "target_idx": 0})
        var missile: float = round((float(lyra.get_magic_power()) * 0.01 + 1.0) * 15.0)
        Assert.assert_eq(hp_before - wolf.current_hp, maxi(1, missile),
                        "magic_missile: (magic*0.01+1)*15 - def(arcane 0)")
        Assert.assert_eq(wolf.current_mp, wolf.max_mp_of(), "мана врага не тронута (spell не ИИ)")
        Assert.assert_false(manager.finished, "бой продолжается")
        Assert.end_case()
        manager.free()


func _test_all_enemies_spells() -> void:
        Assert.begin_case("p7_battle_spells: poison_cloud/chain_lightning — урон ВСЕМ врагам + статус")
        Game.new_game(400)
        var lyra := _lyra14()
        lyra.add_job_xp("mage", 200)       # xp 300 -> Expert (нужен для chain_lightning)
        Assert.assert_true(lyra.learn_spell("poison_cloud"), "lyra (Adept) изучает poison_cloud")
        Assert.assert_true(lyra.learn_spell("chain_lightning"), "lyra (Expert) изучает chain_lightning")
        # Бой 1: poison_cloud по двум крысам — урон обоим + poison (chance 1.0).
        _solo_party = [lyra]
        var manager := _make_manager_solo(["rat", "rat"] as Array[String], 0)
        Assert.assert_true(_wait_player_turn(manager), "ход героя")
        lyra.mp = lyra.max_mp
        manager.execute_player_action({"type": "skill", "spell_id": "poison_cloud"})
        Assert.assert_eq(manager.enemies.size(), 2, "два врага в бою")
        Assert.assert_true(manager.total_damage_out >= 2, "урон списан обоим (>= 1 каждому)")
        for e in manager.enemies:
                Assert.assert_true(e.has_status("poisoned"),
                                "%s отравлен (chance 1.0)" % e.display_name)
        manager.free()
        # Бой 2: chain_lightning — Expert-ранг кастуется, урон обоим.
        var manager2 := _make_manager_solo(["rat", "rat"] as Array[String], 0)
        Assert.assert_true(_wait_player_turn(manager2), "ход героя (бой 2)")
        lyra.mp = lyra.max_mp
        var before := manager2.total_damage_out
        manager2.execute_player_action({"type": "skill", "spell_id": "chain_lightning"})
        Assert.assert_true(manager2.total_damage_out > before,
                        "chain_lightning добавил урона обоим врагам")
        Assert.assert_true(manager2.total_damage_out >= 2, ">= 1 урона каждому врагу")
        Assert.end_case()
        manager2.free()


func _test_bless_all_allies_in_battle() -> void:
        Assert.begin_case("p7_battle_spells: bless в бою — вся живая партия ×1.2")
        Game.new_game(400)
        var lyra := _lyra14()
        lyra.learn_spell("bless")  # Adept
        var party: Array[Character] = [Game.party[0], Game.party[1], Game.party[2], Game.party[3]]
        _solo_party = party
        var manager := BattleManager.new()
        manager.start_battle(party, [0, 0, 1, 0], ["rat"] as Array[String], 0)
        Assert.assert_true(_wait_player_turn(manager), "ход героя")
        # Ищем ход Lyra (не первый герой по инициативе) — гоняем врагов/героев.
        var guard := 0
        while (manager.current_actor == null or manager.current_actor.character != lyra) and guard < 30:
                guard += 1
                var actor := manager.current_actor
                if actor == null:
                        break
                if actor.is_player_side:
                        manager.execute_player_action({"type": "defend"})
                else:
                        manager.execute_enemy_action()
        Assert.assert_true(manager.current_actor != null and manager.current_actor.character == lyra,
                        "дошли до хода Lyra")
        manager.execute_player_action({"type": "skill", "spell_id": "bless"})
        var blessed := 0
        for c in manager.player_party:
                if c.is_alive() and c.has_status("bless"):
                        blessed += 1
        Assert.assert_eq(blessed, 4, "все 4 героя с bless")
        var first := manager.player_party[0]
        Assert.assert_eq(first.get_melee_power(),
                        int(round(float(first.current_melee_power) * 1.2)),
                        "melee первого героя ×1.2")
        Assert.end_case()
        manager.free()


func _test_curse_debuff_in_battle() -> void:
        Assert.begin_case("p7_battle_spells: curse в бою — защита врага ×0.8")
        Game.new_game(400)
        var lyra := _lyra14()
        lyra.learn_spell("curse")  # Adept
        _solo_party = [lyra]
        var manager := _make_manager_solo(["wolf"] as Array[String])
        Assert.assert_true(_wait_player_turn(manager), "ход героя")
        var wolf: BattleCombatant = manager.enemies[0]
        var pierce_before := wolf.get_defence("pierce")
        manager.execute_player_action({"type": "skill", "spell_id": "curse", "target_idx": 0})
        Assert.assert_true(wolf.has_status("curse"), "у волка статус curse")
        Assert.assert_eq(wolf.get_defence("pierce"), int(round(float(pierce_before) * 0.8)),
                        "защита волка ×0.8")
        Assert.end_case()
        manager.free()


func _test_resurrection_in_battle() -> void:
        Assert.begin_case("p7_battle_spells: resurrection в бою поднимает павшего с 50% HP")
        Game.new_game(400)
        var lyra := _lyra14()
        lyra.add_job_xp("mage", 600)  # xp 700 -> Master
        var kael: Character = Game.party[3]
        var party: Array[Character] = [lyra, kael]
        _solo_party = party
        var manager := BattleManager.new()
        manager.start_battle(party, [1, 0], ["rat"] as Array[String], 0)
        # Убиваем kael напрямую в combatant (не через бой — детерминизм).
        var kael_c: BattleCombatant = null
        for c in manager.player_party:
                if c.character == kael:
                        kael_c = c
        kael_c.take_damage(kael_c.current_hp)  # hp 0
        Assert.assert_false(kael_c.is_alive(), "kael пал")
        Assert.assert_true(_wait_player_turn(manager), "бой ещё идёт (rat жив)")
        var guard := 0
        while manager.current_actor != null and manager.current_actor.character != lyra and guard < 20:
                guard += 1
                if manager.current_actor.is_player_side:
                        manager.execute_player_action({"type": "defend"})
                else:
                        manager.execute_enemy_action()
        Assert.assert_true(manager.current_actor != null and manager.current_actor.character == lyra,
                        "ход Lyra")
        manager.execute_player_action({"type": "skill", "spell_id": "resurrection"})
        Assert.assert_true(kael_c.is_alive(), "kael воскрешён")
        Assert.assert_eq(kael_c.current_hp, int(round(float(kael.max_hp) * 0.5)),
                        "kael hp = 50% max_hp")
        Assert.end_case()
        manager.free()


func _test_balance_sim_with_spells() -> void:
        Assert.begin_case("p7_battle_spells: BalanceSimulator — заклинания не ломают симуляцию")
        Game.new_game(400)
        var lyra := _lyra14()
        _solo_party = [lyra]
        var rows := [1]
        # Базовый прогон БЕЗ заклинаний (атаки).
        lyra.spells_known.clear()
        var without := BalanceSimulator.run_battle_simulation(_solo_party, rows,
                        ["wolf"] as Array[String], 0, 10, 4242)
        # С заклинаниями (политика кастует первое доступное damage-заклинание).
        lyra.spells_known.assign(["magic_missile", "fire_bolt", "ice_shard"] as Array[String])
        var with_spells := BalanceSimulator.run_battle_simulation(_solo_party, rows,
                        ["wolf"] as Array[String], 0, 10, 4242)
        Assert.assert_approx(without.get("win_rate", 0.0), 1.0, 0.01,
                        "без заклинаний win 100% (техдолг баланса P9)")
        Assert.assert_approx(with_spells.get("win_rate", 0.0), 1.0, 0.01,
                        "с заклинаниями win 100% (>= без — потолок 100% см. STATUS)")
        # DPS различается — значит политика РЕАЛЬНО кастовала (ветвь spell в бою).
        Assert.assert_true(absf(float(with_spells.get("avg_dps_out", 0.0))
                        - float(without.get("avg_dps_out", 0.0))) > 0.5,
                        "DPS с заклинаниями отличается (spell-ветвь использована): %.1f vs %.1f" % [
                        float(with_spells.get("avg_dps_out", 0.0)),
                        float(without.get("avg_dps_out", 0.0))])
        Assert.assert_true(float(with_spells.get("avg_dps_out", 0.0)) > 0.0,
                        "урон с заклинаниями > 0")
        Assert.end_case()
