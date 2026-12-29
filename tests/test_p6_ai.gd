# test_p6_ai.gd — ИИ врагов по ролям (промпт 7.1): melee front/lowest-HP,
# caster кастует при мане / melee без неё, boss <30% HP кастует, archer любой ряд.
extends RefCounted


func run_all() -> void:
        _test_melee_targeting()
        _test_caster_spell_choice()
        _test_caster_fallback_melee()
        _test_boss_low_hp_spell()
        _test_archer_any_row()
        _test_determinism_tiebreak()


func _state(actor: BattleCombatant, party: Array[BattleCombatant]) -> Dictionary:
        return {"allies": [], "enemies": party, "round": 1}


func _party_from_game() -> Array[BattleCombatant]:
        var out: Array[BattleCombatant] = []
        var idx := 0
        for ch in Game.party:
                var c := BattleCombatant.from_character(ch, ch.data.default_row)
                c.enemy_index = idx  # для партий enemy_index не используется; хранится idx
                out.append(c)
                idx += 1
        return out


func _test_melee_targeting() -> void:
        Assert.begin_case("ai: melee бьёт наименьший HP переднего ряда; пуст front -> задний")
        Game.new_game(300)
        var party := _party_from_game()
        # vivien (front, hp ставим 50), ervin (front, hp 10), lyra (back, hp 5).
        party[0].current_hp = 50
        party[1].current_hp = 10
        party[2].current_hp = 5
        var rat := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("rat")), 0, 1)
        var action := EnemyAI.choose_action(rat, _state(rat, party))
        Assert.assert_eq(String(action["type"]), "attack", "тип attack")
        Assert.assert_eq(int(action["target_idx"]), 1, "front row: наименьший HP — ervin (idx 1)")
        # Убираем ВСЕХ front-бойцов (vivien/ervin/kael — row 0): ИИ бьёт задний ряд.
        party[0].current_hp = 0
        party[0].alive = false
        party[1].current_hp = 0
        party[1].alive = false
        party[3].current_hp = 0
        party[3].alive = false
        var action_back := EnemyAI.choose_action(rat, _state(rat, party))
        Assert.assert_eq(int(action_back["target_idx"]), 2, "front пуст -> задний ряд (lyra idx 2)")
        Assert.end_case()


func _test_caster_spell_choice() -> void:
        Assert.begin_case("ai: caster с маной кастует death_bolt по минимальной защите")
        Game.new_game(301)
        var party := _party_from_game()
        var cleric := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("mortagorn_cleric")), 0, 1)
        Assert.assert_true(cleric.current_mp >= 8, "мана на death_bolt (60)")
        var action := EnemyAI.choose_action(cleric, _state(cleric, party))
        Assert.assert_eq(String(action["type"]), "skill", "кастует")
        Assert.assert_eq(String(action["spell_id"]), "death_bolt", "заклинание из данных")
        Assert.assert_eq(int(action["target_idx"]), 1,
                        "цель — минимальная death-защита (все 0) + tiebreak по id -> ervin (idx 1)")
        Assert.end_case()


func _test_caster_fallback_melee() -> void:
        Assert.begin_case("ai: caster без маны — melee по наименьшему HP")
        Game.new_game(302)
        var party := _party_from_game()
        party[2].current_hp = 7
        var cleric := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("mortagorn_cleric")), 0, 1)
        cleric.current_mp = 0
        var action := EnemyAI.choose_action(cleric, _state(cleric, party))
        Assert.assert_eq(String(action["type"]), "attack", "без маны — attack")
        Assert.assert_eq(int(action["target_idx"]), 2, "низший HP (lyra idx 2)")
        Assert.end_case()


func _test_boss_low_hp_spell() -> void:
        Assert.begin_case("ai: boss при HP < 30% кастует, выше — melee")
        Game.new_game(303)
        var party := _party_from_game()
        # Мини-«босс»: возьмём клирика и переквалифицируем роль в boss (mirror of data).
        var boss := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("mortagorn_cleric")), 0, 1)
        boss.enemy_data.role = "boss"
        boss.current_hp = 10  # < 30% от 780 (P9 v6)
        var action := EnemyAI.choose_action(boss, _state(boss, party))
        Assert.assert_eq(String(action["type"]), "skill", "низкий HP -> каст")
        boss.current_hp = 700  # > 30% от 780 (P9 v6)
        var action_hi := EnemyAI.choose_action(boss, _state(boss, party))
        Assert.assert_eq(String(action_hi["type"]), "attack", "здоровый boss -> melee")
        Assert.end_case()


func _test_archer_any_row() -> void:
        Assert.begin_case("ai: archer бьёт наименьший HP в ЛЮБОМ ряду")
        Game.new_game(304)
        var party := _party_from_game()
        party[2].current_hp = 3  # lyra в заднем ряду — наименьший HP
        var wolf := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("wolf")), 0, 1)
        wolf.enemy_data.role = "archer"
        var action := EnemyAI.choose_action(wolf, _state(wolf, party))
        Assert.assert_eq(int(action["target_idx"]), 2, "низший HP независимо от ряда (lyra)")
        Assert.end_case()


func _test_determinism_tiebreak() -> void:
        Assert.begin_case("ai: равные HP/защиты — тай-брейк source_id (детерминизм)")
        Game.new_game(305)
        var party := _party_from_game()
        for c in party:
                c.current_hp = 50
        var rat := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("rat")), 0, 1)
        var a1 := EnemyAI.choose_action(rat, _state(rat, party))
        var a2 := EnemyAI.choose_action(rat, _state(rat, party))
        Assert.assert_eq(int(a1["target_idx"]), int(a2["target_idx"]),
                        "два вызова — одна цель (без случайности)")
        # Party source_id = vivien/ervin/lyra/kael: первый по алфавиту = ervin (idx 1).
        Assert.assert_eq(int(a1["target_idx"]), 1, "min HP + tiebreak по id -> ervin")
        Assert.end_case()
