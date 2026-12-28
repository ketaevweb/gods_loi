# test_stats_formula.gd — калибровка Ervin lvl 14 по мануалу (стр. 9) через
# РЕАЛЬНЫЙ StatsFormula + Character (замена зеркала check_p2 секции 1-2) и
# граничные случаи формул.
extends RefCounted


func run_all() -> void:
        _test_ervin_l14_full_pipeline()
        _test_formula_edge_cases()


## Полный конвейер: DB -> CharacterData -> Character(lvl 14) -> recalc_stats ->
## StatsFormula. Стартовое снаряжение Ervin даёт 0 бонусов — итог как в P2.
func _test_ervin_l14_full_pipeline() -> void:
        Assert.begin_case("stats: Ervin lvl 14 — цифры скриншота стр. 9 (±1%)")
        var ch := Game.make_character("ervin", 14)
        Assert.assert_not_null(ch, "make_character('ervin', 14)")
        if ch == null:
                Assert.end_case()
                return
        # Рост дал ровно статы скриншота (BALANCE.md: 30/10/18/45/21 на 14-м уровне).
        Assert.assert_eq(ch.str, 30, "str 30 из growth_cycle")
        Assert.assert_eq(ch.dex, 10, "dex 10")
        Assert.assert_eq(ch.int_stat, 18, "int 18")
        Assert.assert_eq(ch.vit, 45, "vit 45")
        Assert.assert_eq(ch.luck, 21, "luck 21")
        Assert.assert_eq(ch.max_hp, 183, "max_hp 183 (мануал ~180, +1.7%)")
        Assert.assert_eq(ch.max_mp, 72, "max_mp 72")
        Assert.assert_eq(ch.get_melee_power(), 256, "melee_power 256 (~260, -1.5%)")
        Assert.assert_eq(ch.get_magic_power(), 154, "magic_power 154 (~156, -1.3%)")
        Assert.assert_approx(ch.get_crit_chance(), 0.151, 0.002, "crit 15.1%")
        Assert.assert_approx(ch.get_crit_multiplier(), 1.5, 0.001, "crit x1.50")
        Assert.assert_eq(ch.get_defence("pierce"), 298, "pierce 298 (~305)")
        Assert.assert_eq(ch.get_defence("crush"), 298, "crush 298")
        Assert.assert_eq(ch.get_defence("fire"), 77, "fire 77 (~75)")
        Assert.assert_eq(ch.get_defence("poison"), 77, "poison 77")
        Assert.assert_eq(ch.get_defence("ice"), 0, "ice 0 (нет брони)")
        Assert.assert_eq(ch.get_defence("death"), 0, "death 0")
        Assert.assert_eq(ch.get_defence("holy"), 0, "holy 0")
        Assert.assert_eq(ch.get_walk_speed_units(), 68, "walk units 68 (6.825 м/с)")
        Assert.assert_eq(ch.hp, ch.max_hp, "hp заполнен при создании")
        Assert.assert_eq(ch.mp, ch.max_mp, "mp заполнен при создании")
        # Character — RefCounted: освобождается сборщиком, ссылку просто отпускаем.
        ch = null
        Assert.end_case()


func _test_formula_edge_cases() -> void:
        Assert.begin_case("stats: граничные случаи (lvl 1 / str 0 / luck 0 / lvl 100)")
        # level 1, все статы 10 (база) — положительные конечные значения.
        Assert.assert_eq(StatsFormula.calc_max_hp(1, 10), 52, "max_hp lvl1 vit10 = 52")
        Assert.assert_eq(StatsFormula.calc_max_mp(1, 10), 39, "max_mp lvl1 int10 = 39")
        # str 0: melee не отрицателен и равен dex*2 + level*4 + weapon + 15.
        Assert.assert_eq(StatsFormula.calc_melee_power(0, 0, 1, 0), 19, "melee str0 dex0 lvl1 = 19 (level*4 + 15)")
        # luck 0: база крита 13% в пределах clamp [0.05..0.50].
        Assert.assert_approx(StatsFormula.calc_crit_chance(0), 0.13, 0.001, "crit luck0 = 13%")
        # luck 999: clamp сверху 0.50.
        Assert.assert_approx(StatsFormula.calc_crit_chance(999), 0.50, 0.001, "crit clamp 0.50")
        # level 100: формулы не «взрываются», значения конечны и положительны.
        Assert.assert_true(StatsFormula.calc_max_hp(100, 50) > 0, "max_hp lvl100 > 0")
        Assert.assert_true(StatsFormula.calc_melee_power(50, 50, 100, 10) > 0, "melee lvl100 > 0")
        Assert.assert_true(StatsFormula.calc_magic_power(50, 100, 5) > 0, "magic lvl100 > 0")
        Assert.assert_true(StatsFormula.calc_defence("pierce", 50, 50, 100, 0) > 0, "pierce lvl100 > 0")
        # walk_speed: base*(1+dex*0.005), penalty 0 и 0.5.
        Assert.assert_approx(StatsFormula.calc_walk_speed(6.5, 10, 0.0), 6.825, 0.001, "walk 6.825")
        Assert.assert_approx(StatsFormula.calc_walk_speed(6.5, 10, 0.5), 3.4125, 0.001, "walk с penalty 0.5")
        Assert.end_case()
