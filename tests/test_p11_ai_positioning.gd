# test_p11_ai_positioning.gd — ИИ 2.0 + позиционирование (P11 BLOCK 3-4):
# taunt обязателен для melee, stun skip, silence fallback, back-row dodge.
extends RefCounted


func _party_from_game() -> Array[BattleCombatant]:
        var out: Array[BattleCombatant] = []
        for i in range(Game.party.size()):
                out.append(BattleCombatant.from_character(Game.party[i], 0 if i != 2 else 1))
        return out


func _state(actor: BattleCombatant, party: Array[BattleCombatant]) -> Dictionary:
        return {"allies": [], "enemies": party, "round": 1}


func run_all() -> void:
        _test_taunt_target()
        _test_silence_fallback()
        _test_stun_skip_in_manager()
        _test_back_row_dodge()


func _test_taunt_target() -> void:
        Assert.begin_case("p11_ai: taunt — melee обязана атаковать носителя в front row")
        Game.new_game(11300)
        var party := _party_from_game()
        var wolf := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("wolf")), 0, 1)
        party[1].add_status("taunt", 2)  # Ervin (front row) — носитель
        var action := EnemyAI.choose_action(wolf, _state(wolf, party))
        Assert.assert_eq(int(action.get("target_idx", -1)), 1,
                        "melee атакует носителя taunt, а не слабейшего")
        # Taunt в BACK row — melee не обязан (обычный выбор).
        party[1].row = 1
        var action2 := EnemyAI.choose_action(wolf, _state(wolf, party))
        Assert.assert_true(action2.get("type", "") == "attack", "taunt в заднем ряду — обычная атака")
        Assert.end_case()


func _test_silence_fallback() -> void:
        Assert.begin_case("p11_ai: silence — кастер фолбэк на melee")
        Game.new_game(11301)
        var party := _party_from_game()
        var cleric := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("mortagorn_cleric")), 0, 1)
        cleric.add_status("silenced", 2)
        var action := EnemyAI.choose_action(cleric, _state(cleric, party))
        Assert.assert_eq(String(action.get("type", "")), "attack", "немой кастер бьёт оружием")
        Assert.end_case()


func _test_stun_skip_in_manager() -> void:
        Assert.begin_case("p11_ai: stun — ход пропускается в BattleManager")
        Game.new_game(11302)
        var manager := BattleManager.new()
        manager.start_battle(Game.party, [0, 0, 1, 0], ["rat"], 1)
        var stunned: BattleCombatant = manager.player_party[0]
        stunned.add_status("stunned", 1)
        var actor_before: BattleCombatant = manager.current_actor
        manager._begin_turn()
        Assert.assert_false(manager.current_actor == actor_before,
                        "оглушённый пропущен — ход перешёл другому")
        Assert.assert_false(manager.current_actor.is_stunned(), "текущий не оглушён")
        manager.free()
        Assert.end_case()


func _test_back_row_dodge() -> void:
        Assert.begin_case("p11_ai/positioning: back-row dodge — archer по 2-му ряду -0.15")
        # Точная формула: база vs второй ряд с прикрытием — меньше базы; клампы.
        var base: float = BattleFormulas.hit_chance(10, 10)
        var tactical: float = BattleFormulas.hit_chance_tactical(10, 10, true, 1, true, false)
        Assert.assert_true(tactical < base, "dodge уменьшил шанс (прикрытие)")
        Assert.assert_true(absf((base - tactical) - 0.15) < 0.001, "-0.15 ровно")
        # Без прикрытия — без штрафа.
        var no_cover: float = BattleFormulas.hit_chance_tactical(10, 10, true, 1, false, false)
        Assert.assert_true(absf(no_cover - base) < 0.001, "front пуст — штрафа нет")
        # Melee против back при живом front — нельзя (P6-логика сохранена в ИИ/
        # менеджере; формула не проверяет ряд melee — проверяем evasion clamp).
        var evasive: float = BattleFormulas.hit_chance_tactical(10, 10, false, 0, false, true)
        Assert.assert_true(evasive <= base - 0.30 + 0.001, "evasion -0.30")
        var clamped: float = BattleFormulas.hit_chance_tactical(10, 60, true, 1, true, true)
        Assert.assert_true(absf(clamped - 0.2) < 0.001, "clamp min 0.2")
        Assert.end_case()
