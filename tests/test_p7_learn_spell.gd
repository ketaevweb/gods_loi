# test_p7_learn_spell.gd — покупка заклинаний у Magister Orlof (промпт 5.1):
# LearnSpellWindow.learn_for_gold — статическая транзакция окна (золото ->
# заклинание), недостаток золота -> отказ без списания, атомарность при отказе
# learn_spell, blocker-причины для UI.
extends RefCounted


func run_all() -> void:
        _test_learn_for_gold_success()
        _test_learn_for_gold_insufficient()
        _test_learn_blocker_reasons()
        _test_trade_data_for_orlof()


func _kael() -> Character:
        Game.set_active(3)
        return Game.get_active_character()


func _test_learn_for_gold_success() -> void:
        Assert.begin_case("p7_learn: learn_for_gold — золото списано, заклинание выучено")
        Game.new_game(12345)
        var kael := _kael()
        Assert.assert_eq(Game.gold, 100, "стартовое золото 100")
        var before := kael.spells_known.size()
        var result := LearnSpellWindow.learn_for_gold(kael, "magic_missile")  # 60 gold
        Assert.assert_true(bool(result.get("ok", false)), "learn ok")
        Assert.assert_eq(int(result.get("price", 0)), 60, "цена 60")
        Assert.assert_eq(Game.gold, 40, "золото 100 -> 40")
        Assert.assert_eq(kael.spells_known.size(), before + 1, "заклинание в книге")
        Assert.assert_true(kael.spells_known.has("magic_missile"), "magic_missile выучен")
        Assert.end_case()


func _test_learn_for_gold_insufficient() -> void:
        Assert.begin_case("p7_learn: недостаток золота — отказ, ничего не списано")
        Game.new_game(12345)
        var kael := _kael()
        Game.add_gold(-100)  # gold 0
        var before := kael.spells_known.size()
        var result := LearnSpellWindow.learn_for_gold(kael, "magic_missile")
        Assert.assert_false(bool(result.get("ok", true)), "отказ (gold 0 < 60)")
        Assert.assert_true(String(result.get("reason", "")).contains("needs gold"),
                        "причина: needs gold")
        Assert.assert_eq(Game.gold, 0, "золото не изменилось")
        Assert.assert_eq(kael.spells_known.size(), before, "книга не изменилась")
        # Пограничный случай: золота ровно на цену.
        Game.add_gold(60)
        var exact := LearnSpellWindow.learn_for_gold(kael, "magic_missile")
        Assert.assert_true(bool(exact.get("ok", false)), "ровно 60 — хватает")
        Assert.assert_eq(Game.gold, 0, "золото обнулилось")
        Assert.end_case()


func _test_learn_blocker_reasons() -> void:
        Assert.begin_case("p7_learn: learn_blocker — причины для UI (disabled+tooltip)")
        Game.new_game(12345)
        var kael := _kael()
        Assert.assert_eq(LearnSpellWindow.learn_blocker(kael, "magic_missile", 60), "",
                        "без блокеров — пусто")
        Assert.assert_true(LearnSpellWindow.learn_blocker(kael, "magic_missile", 200).contains("needs gold"),
                        "цена выше золота — needs gold")
        Assert.assert_eq(LearnSpellWindow.learn_blocker(kael, "poison_cloud", 0),
                        "needs Adept rank", "ранг Adept нужен Apprentice'у")
        kael.learn_spell("magic_missile")
        Assert.assert_eq(LearnSpellWindow.learn_blocker(kael, "magic_missile", 0),
                        "already known", "уже выучено")
        Assert.assert_eq(LearnSpellWindow.learn_blocker(null, "magic_missile", 0), "no hero",
                        "null-герой")
        Assert.end_case()


func _test_trade_data_for_orlof() -> void:
        Assert.begin_case("p7_learn: traders.json — Orlof учит, не торгует; атомарность транзакции")
        var orlof: Dictionary = DB.get_table("traders").get("magister_orlof", {})
        Assert.assert_false(orlof.is_empty(), "magister_orlof в traders.json")
        Assert.assert_true((orlof.get("items_buy", []) as Array).is_empty(),
                        "Orlof не продаёт предметы")
        Assert.assert_true((orlof.get("buys_types", []) as Array).is_empty(),
                        "Orlof не покупает предметы")
        Assert.assert_eq(String(orlof.get("teaches", "")), "all_learnable",
                        "teaches all_learnable")
        # Атомарность: learn_for_gold при отказе learn_spell возвращает золото
        # (гонка данных недопустима). Эмулируем отказ: заклинание не learnable.
        Game.new_game(12345)
        var kael := _kael()
        Game.add_gold(300)  # gold 400
        var gold_before := Game.gold
        # death_bolt: learnable=false -> learn_blocker пропускает золото/ранг,
        # но learn_spell откажет -> learn_for_gold обязан вернуть золото.
        var result := LearnSpellWindow.learn_for_gold(kael, "death_bolt")
        Assert.assert_false(bool(result.get("ok", true)), "death_bolt не выучен")
        Assert.assert_eq(Game.gold, gold_before, "золото ВОЗВРАЩЕНО (атомарность)")
        Assert.end_case()
