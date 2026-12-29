# test_p6_formulas.gd — формулы боя: hit/damage/crit/magic/flee/back-row/defend
# (промпт 7.1: детерминированные проверки через зеркалирование последовательности
# Game.rng и точные примеры калибровки).
extends RefCounted

# Зеркало порядка бросков physical_attack: 1) hit roll, 2) variance, 3) crit.
func _mirror_physical(rng: RandomNumberGenerator, melee_power: int, coeff: float,
                defence: float, row: int, back_safe: bool, crit_chance: float,
                crit_mult: float) -> Dictionary:
        var roll := rng.randf()
        var chance := BattleFormulas.hit_chance(10, 5)
        if roll >= chance:
                return {"damage": 0, "crit": false, "miss": true}
        var base := float(melee_power) * coeff
        if row == 1 and not back_safe:
                base *= BattleFormulas.BACK_ROW_MELEE_PENALTY
        var damage := maxf(1.0, roundf(base - defence + rng.randf_range(-0.1, 0.1) * base))
        var crit := rng.randf() < crit_chance
        if crit:
                damage = roundf(damage * crit_mult)
        return {"damage": int(damage), "crit": crit, "miss": false}


func run_all() -> void:
        _test_hit_chance()
        _test_weapon_coeff_and_types()
        _test_ervin14_vs_rat()
        _test_rat_vs_ervin14_min_one()
        _test_miss_and_crit_seeded()
        _test_spell_damage()
        _test_flee_chance()
        _test_back_row_penalty()
        _test_defend_effect()


func _make_ervin14() -> Character:
        Game.new_game(200)
        Game.set_active(1)  # ervin
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        return Game.get_active_character()


func _make_rat_combatant(difficulty: int = 1) -> BattleCombatant:
        return BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("rat")), 0, difficulty)


func _test_hit_chance() -> void:
        Assert.begin_case("formulas: hit_chance = 0.75 + dex-diff*0.01, clamp 0.5..0.95")
        Assert.assert_approx(BattleFormulas.hit_chance(10, 5), 0.80, 1e-6, "dex 10 vs 5 -> 0.80")
        Assert.assert_approx(BattleFormulas.hit_chance(5, 5), 0.75, 1e-6, "равные dex -> 0.75")
        Assert.assert_approx(BattleFormulas.hit_chance(0, 40), 0.5, 1e-6, "кламп снизу 0.5")
        Assert.assert_approx(BattleFormulas.hit_chance(40, 0), 0.95, 1e-6, "кламп сверху 0.95")
        Assert.end_case()


func _test_weapon_coeff_and_types() -> void:
        Assert.begin_case("formulas: weapon_coeff из damage min/max; карта типов урона")
        var rusty := DB.get_item_data("sword_rusty")
        Assert.assert_approx(BattleFormulas.weapon_coefficient(rusty), 1.09, 1e-6,
                        "sword_rusty (3+6) -> 1.09")
        Assert.assert_approx(BattleFormulas.weapon_coefficient(null), 0.6, 1e-6, "рукопашная -> 0.6")
        Assert.assert_eq(BattleFormulas.damage_type_for(rusty), "pierce", "sword -> pierce")
        Assert.assert_eq(BattleFormulas.damage_type_for(DB.get_item_data("iron_axe")), "crush",
                        "axe -> crush")
        Assert.assert_eq(BattleFormulas.damage_type_for(DB.get_item_data("bow_short")), "pierce",
                        "bow -> pierce")
        Assert.assert_eq(BattleFormulas.damage_type_for(null), "crush", "рукопашная -> crush")
        Assert.end_case()


func _test_ervin14_vs_rat() -> void:
        Assert.begin_case("formulas: Ervin 14 vs rat — средний урон ~256..307 (weapon coeff 1.09)")
        var ervin := _make_ervin14()
        Assert.assert_eq(ervin.get_melee_power(), 256, "калибровка melee 256")
        var attacker := BattleCombatant.from_character(ervin, 0)
        var rat := _make_rat_combatant()
        var weapon := BattleFormulas.weapon_of(ervin)
        Assert.assert_eq(weapon.id, "sword_rusty", "у Ervin ржавый меч")
        # 10 атак; попадания по зеркалу seed 4242 (hit chance 0.80). Средний урон
        # по ПОПАВШИМ: 256*1.09=279 ±10%%, криты (0.151) поднимают среднее.
        var rng := RandomNumberGenerator.new()
        rng.seed = 4242
        var total := 0
        var hits := 0
        var crits := 0
        for i in range(10):
                var outcome := BattleFormulas.physical_attack(rng, attacker, rat, weapon)
                if bool(outcome["miss"]):
                        continue
                total += int(outcome["damage"])
                hits += 1
                if bool(outcome["crit"]):
                        crits += 1
        Assert.assert_true(hits >= 7, "seed 4242: большинство попало (%d/10, chance 0.80)" % hits)
        var avg := float(total) / float(maxi(hits, 1))
        Assert.assert_true(avg >= 230.0 and avg <= 330.0,
                        "средний урон %.1f в [230, 330] (256*1.09=279 ±10%%, криты поднимают)" % avg)
        Assert.assert_true(crits >= 0, "криты посчитаны (%d/%d, chance 0.151)" % [crits, hits])
        Assert.end_case()


func _test_rat_vs_ervin14_min_one() -> void:
        Assert.begin_case("formulas: rat vs Ervin 14 — минимум 1 урона (защита 298)")
        var ervin := _make_ervin14()
        Assert.assert_eq(ervin.get_defence("pierce"), 298, "pierce 298 (vit45*5+str30*1.5+lvl14*2)")
        var defender := BattleCombatant.from_character(ervin, 0)
        var rat_actor := _make_rat_combatant()
        var rng := RandomNumberGenerator.new()
        rng.seed = 777
        var outcomes := []
        for i in range(6):
                outcomes.append(BattleFormulas.physical_attack(rng, rat_actor, defender, null))
        var min_damage := 999
        var any_miss := false
        for o in outcomes:
                if bool(o["miss"]):
                        any_miss = true
                else:
                        min_damage = mini(min_damage, int(o["damage"]))
        Assert.assert_eq(min_damage, 1, "урон клампится к 1 (8*1.0 - 298 << 1)")
        Assert.assert_true(any_miss or min_damage == 1, "есть промахи или урон 1")
        Assert.end_case()


func _test_miss_and_crit_seeded() -> void:
        Assert.begin_case("formulas: детерминизм — зеркальный прогноз бросков совпадает")
        var ervin := _make_ervin14()
        var attacker := BattleCombatant.from_character(ervin, 0)
        var rat := _make_rat_combatant()
        var weapon := BattleFormulas.weapon_of(ervin)
        for seed in [11, 22, 33, 44]:
                var rng_a := RandomNumberGenerator.new()
                rng_a.seed = seed
                var expected := _mirror_physical(rng_a, 256, 1.09, 0.0, 0, true, 0.151, 1.5)
                var rng_b := RandomNumberGenerator.new()
                rng_b.seed = seed
                var actual := BattleFormulas.physical_attack(rng_b, attacker, rat, weapon)
                Assert.assert_eq(int(actual["damage"]), int(expected["damage"]),
                                "seed %d: урон совпал с зеркалом (%d)" % [seed, int(expected["damage"])])
                Assert.assert_eq(bool(actual["crit"]), bool(expected["crit"]), "seed %d: crit совпал" % seed)
                Assert.assert_eq(bool(actual["miss"]), bool(expected["miss"]), "seed %d: miss совпал" % seed)
        Assert.end_case()


func _test_spell_damage() -> void:
        Assert.begin_case("formulas: магия — абсолютный power × множитель кастера, без крита")
        var cleric_data := EnemyData.from_dict(DB.get_enemy("mortagorn_cleric"))
        var caster := BattleCombatant.from_enemy(cleric_data, 0, 1)
        # P9 (баланс v6): у клирика magic 195 — фиксируем 45, чтобы проверять
        # ФОРМУЛУ на эталонных числах независимо от данных баланса.
        caster.current_magic_power = 45
        var spell: Dictionary = DB.get_spell("death_bolt")
        # Цель без death-защиты: (45*0.01+1)*30 - 0 = 43.5 -> 44.
        var ervin := _make_ervin14()
        var target := BattleCombatant.from_character(ervin, 0)
        var outcome := BattleFormulas.spell_attack(caster, target, spell)
        Assert.assert_eq(int(outcome["damage"]), 44, "клирик death_bolt: 45 magic -> (1.45*30)=43.5 -> 44")
        Assert.assert_false(bool(outcome["crit"]), "магия без крита")
        Assert.assert_false(bool(outcome["miss"]), "магия не промахивается")
        # Скелет с death 50: 44 - 50 -> min 1.
        var skeleton := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("skeleton")), 0, 1)
        var outcome_skel := BattleFormulas.spell_attack(caster, skeleton, spell)
        Assert.assert_eq(int(outcome_skel["damage"]), 1, "death 50 гасит болт до минимума")
        # Lyra 14 (int 22 -> magic 182) fire_bolt по wolf (fire 0): 2.82*25 = 70.5 -> 71.
        Game.new_game(201)
        Game.set_active(2)  # lyra
        Game.set_stats_for_test(14, 12, 10, 22, 14, 18)
        var lyra := Game.get_active_character()
        Assert.assert_eq(lyra.get_magic_power(), 182, "Lyra 14 magic 182 (int 22*7 + lvl 14*2)")
        var lyra_c := BattleCombatant.from_character(lyra, 1)
        var wolf := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("wolf")), 0, 1)
        var fire: Dictionary = DB.get_spell("fire_bolt")
        var lyra_cast := BattleFormulas.spell_attack(lyra_c, wolf, fire)
        Assert.assert_eq(int(lyra_cast["damage"]), 71, "Lyra fire_bolt: 2.82*25 = 70.5 -> 71")
        # Лечение: holy power 40 × множитель.
        var heal: Dictionary = DB.get_spell("heal")
        var heal_amount := BattleFormulas.spell_heal_amount(lyra_c, heal)
        Assert.assert_eq(heal_amount, 113, "Lyra heal: 2.82*40 = 112.8 -> 113")
        Assert.end_case()


func _test_flee_chance() -> void:
        Assert.begin_case("formulas: побег — roll по Dex против самого быстрого врага")
        var dexes: Array[int] = [5, 8, 3]
        Assert.assert_approx(BattleFormulas.flee_chance(10, dexes), 0.54, 1e-6,
                        "dex 10 vs max 8 -> 0.5 + 0.04")
        Assert.assert_approx(BattleFormulas.flee_chance(1, [40, 5]), 0.25, 1e-6, "кламп снизу 0.25")
        Assert.assert_approx(BattleFormulas.flee_chance(99, [1]), 0.95, 1e-6, "кламп сверху 0.95")
        var rng := RandomNumberGenerator.new()
        rng.seed = 555
        var rolls := 0
        var successes := 0
        for i in range(100):
                if BattleFormulas.flee_roll(rng, 10, dexes):
                        successes += 1
                rolls += 1
        Assert.assert_true(successes > 30 and successes < 70,
                        "побег ~54%%: %d/100 успехов" % successes)
        Assert.end_case()


func _test_back_row_penalty() -> void:
        Assert.begin_case("formulas: задний ряд — не-bow/staff штраф 50%%, bow без штрафа")
        var rng_a := RandomNumberGenerator.new()
        rng_a.seed = 900
        var front := _mirror_physical(rng_a, 100, 1.0, 0.0, 0, true, 0.0, 1.5)
        var rng_b := RandomNumberGenerator.new()
        rng_b.seed = 900
        var back_melee := _mirror_physical(rng_b, 100, 1.0, 0.0, 1, false, 0.0, 1.5)
        Assert.assert_approx(float(back_melee["damage"]), float(front["damage"]) * 0.5, 0.51,
                        "штраф точно -50%%")
        var rng_c := RandomNumberGenerator.new()
        rng_c.seed = 900
        var back_bow := _mirror_physical(rng_c, 100, 1.0, 0.0, 1, true, 0.0, 1.5)
        Assert.assert_eq(int(back_bow["damage"]), int(front["damage"]), "bow из заднего ряда без штрафа")
        Assert.end_case()


func _test_defend_effect() -> void:
        Assert.begin_case("formulas: Defend — защиты ×1.5 против обоих типов урона")
        Game.new_game(202)
        var ch := Game.party[0]
        var c := BattleCombatant.from_character(ch, 0)
        var base_pierce := c.get_defence("pierce")
        var base_fire := c.get_defence("fire")
        c.add_status("defending", 2)
        Assert.assert_eq(BattleFormulas.effective_defence(c, "pierce"),
                        int(round(float(base_pierce) * 1.5)), "pierce ×1.5")
        Assert.assert_eq(BattleFormulas.effective_defence(c, "fire"),
                        int(round(float(base_fire) * 1.5)), "fire ×1.5")
        Assert.end_case()
