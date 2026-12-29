# test_p7_alchemy.gd — алхимия (промпт 5.1): known_recipes по рангу Mage,
# can_craft (ингредиенты/ранг/вес), craft (детерминизм Game.rng, успех/провал,
# потеря половины ингредиентов), бонус ранга к шансу, weight-гейт результата.
extends RefCounted


func run_all() -> void:
        _test_known_recipes_by_rank()
        _test_can_craft()
        _test_craft_success_and_determinism()
        _test_craft_fail_branch()
        _test_rank_success_bonus()
        _test_weight_gate()


func _ervin() -> Character:
        Game.set_active(1)
        return Game.get_active_character()


func _give(ch: Character, item_id: String, count: int) -> void:
        # Напрямую в inventory (без weight-гейта) — тестовый сетап.
        ch.inventory.add_item(item_id, count, null)


func _count_recipe_of(recipes: Array[Dictionary], recipe_id: String) -> bool:
        for r in recipes:
                if String(r.get("id", "")) == recipe_id:
                        return true
        return false


func _test_known_recipes_by_rank() -> void:
        Assert.begin_case("p7_alchemy: known_recipes по рангу Mage")
        Game.new_game(12345)
        var all := AlchemyManager.all_recipes()
        Assert.assert_true(all.size() >= 15, "рецептов в recipes.json >= 15 (есть %d)" % all.size())
        var ervin := _ervin()
        Assert.assert_eq(ervin.mage_rank(), "Apprentice", "ervin Apprentice")
        var known := AlchemyManager.known_recipes(ervin)
        Assert.assert_true(_count_recipe_of(known, "r_minor_heal_potion"),
                        "Apprentice видит r_minor_heal_potion")
        Assert.assert_false(_count_recipe_of(known, "r_mana_potion"),
                        "Apprentice НЕ видит Adept-рецепт r_mana_potion")
        Assert.assert_false(_count_recipe_of(known, "r_greater_heal_potion"),
                        "Apprentice НЕ видит Expert-рецепт")
        var known_count_apprentice := known.size()
        ervin.add_job_xp("mage", 100)  # -> Adept
        var known_adept := AlchemyManager.known_recipes(ervin)
        Assert.assert_true(_count_recipe_of(known_adept, "r_mana_potion"), "Adept видит r_mana_potion")
        Assert.assert_true(known_adept.size() > known_count_apprentice,
                        "Adept видит больше рецептов, чем Apprentice")
        ervin.add_job_xp("mage", 200)  # -> Expert
        var known_expert := AlchemyManager.known_recipes(ervin)
        Assert.assert_true(_count_recipe_of(known_expert, "r_greater_heal_potion"),
                        "Expert видит r_greater_heal_potion")
        Assert.end_case()


func _test_can_craft() -> void:
        Assert.begin_case("p7_alchemy: can_craft — ингредиенты/ранг/неизвестный рецепт")
        Game.new_game(12345)
        var ervin := _ervin()
        ervin.inventory.clear()  # стартовые травы P7 не должны маскировать гейт
        Assert.assert_false(AlchemyManager.can_craft(ervin, "r_minor_heal_potion"),
                        "без трав — false")
        _give(ervin, "herb_bloodroot", 2)
        Assert.assert_true(AlchemyManager.can_craft(ervin, "r_minor_heal_potion"),
                        "herb_bloodroot x2 — true")
        Assert.assert_false(AlchemyManager.can_craft(ervin, "no_such_recipe"),
                        "неизвестный рецепт — false")
        Assert.assert_false(AlchemyManager.can_craft(ervin, "r_mana_potion"),
                        "Adept-рецепт недоступен Apprentice'у даже с травами")
        Assert.assert_false(AlchemyManager.can_craft(null, "r_minor_heal_potion"),
                        "null-герой — false")
        Assert.end_case()


func _test_craft_success_and_determinism() -> void:
        Assert.begin_case("p7_alchemy: craft успех — ингредиенты списаны, предмет создан, детерминизм")
        Game.new_game(12345)
        var ervin := _ervin()
        # Детерминизм: один и тот же seed -> одинаковый исход craft.
        var results: Array = []
        for i in range(2):
                ervin.inventory.clear()
                _give(ervin, "herb_bloodroot", 10)
                Game.rng.seed = 4242
                results.append(AlchemyManager.craft(ervin, "r_minor_heal_potion"))
        Assert.assert_eq(bool(results[0].get("ok", false)), bool(results[1].get("ok", false)),
                        "одинаковый ok при одном seed")
        Assert.assert_eq(bool(results[0].get("success", false)), bool(results[1].get("success", false)),
                        "одинаковый success при одном seed")
        if bool(results[0].get("success", false)):
                Assert.assert_eq(ervin.inventory.count_item("minor_heal_potion"), 1,
                                "предмет создан при успехе")
                Assert.assert_eq(ervin.inventory.count_item("herb_bloodroot"), 8,
                                "2 травы списаны при успехе")
        else:
                Assert.assert_eq(ervin.inventory.count_item("minor_heal_potion"), 0,
                        "провал: предмета нет")
        Assert.assert_eq(results[0].hash(), results[1].hash(), "полный результат идентичен (hash)")
        Assert.end_case()


func _test_craft_fail_branch() -> void:
        Assert.begin_case("p7_alchemy: оба исхода реализуемы; провал теряет половину ингредиентов")
        Game.new_game(12345)
        var ervin := _ervin()
        var saw_success := false
        var saw_fail := false
        # 100 независимых seed'ов: первый randf каждого seeds-набора равномерен —
        # при chance 0.9 исходы обоих ветвей гарантированы (и детерминированы).
        for seed_v in range(1, 101):
                ervin.inventory.clear()
                _give(ervin, "herb_bloodroot", 4)
                Game.rng.seed = seed_v
                var result := AlchemyManager.craft(ervin, "r_minor_heal_potion")
                if not bool(result.get("ok", false)):
                        continue
                if bool(result.get("success", false)):
                        saw_success = true
                        Assert.assert_eq(ervin.inventory.count_item("herb_bloodroot"), 2,
                                        "успех: списаны все 2 травы")
                else:
                        saw_fail = true
                        Assert.assert_eq(ervin.inventory.count_item("herb_bloodroot"), 3,
                                        "провал: потеряна ПОЛОВИНА (ceil(2*0.5)=1) — осталась 1 из 4")
                        Assert.assert_eq(ervin.inventory.count_item("minor_heal_potion"), 0,
                                        "провал: предмета нет")
        Assert.assert_true(saw_success, "ветвь успеха достигнута на 100 seed'ах")
        Assert.assert_true(saw_fail, "ветвь провала достигнута на 100 seed'ах (chance 0.9)")
        Assert.end_case()


func _test_rank_success_bonus() -> void:
        Assert.begin_case("p7_alchemy: бонус ранга к шансу (+0.10 Adept, +0.20 Expert, cap 0.95)")
        Game.new_game(12345)
        var ervin := _ervin()
        var recipe := DB.get_recipe("r_mana_potion")  # 0.7, Adept
        Assert.assert_approx(AlchemyManager.adjusted_success_chance(ervin, recipe), 0.7, 0.0001,
                        "Apprentice: шанс как в рецепте (только просмотр)")
        ervin.add_job_xp("mage", 100)  # Adept
        Assert.assert_approx(AlchemyManager.adjusted_success_chance(ervin, recipe), 0.8, 0.0001,
                        "Adept: +0.10")
        ervin.add_job_xp("mage", 200)  # Expert
        Assert.assert_approx(AlchemyManager.adjusted_success_chance(ervin, recipe), 0.9, 0.0001,
                        "Expert: +0.20")
        var easy := DB.get_recipe("r_minor_heal_potion")  # 0.9
        Assert.assert_approx(AlchemyManager.adjusted_success_chance(ervin, easy), 0.95, 0.0001,
                        "clamp 0.95 (0.9 + 0.2 не превышает cap)")
        Assert.end_case()


func _test_weight_gate() -> void:
        Assert.begin_case("p7_alchemy: weight-гейт — полный инвентарь блокирует крафт")
        Game.new_game(12345)
        var kael: Character = Game.party[3]  # str 10 -> limit 35 kg
        kael.inventory.clear()  # стартовый набор не учитывается в весовом гейте
        _give(kael, "plate_armor", 2)   # 30 kg
        _give(kael, "chain_mail", 1)    # 12 kg -> 42 kg > 35
        _give(kael, "herb_bloodroot", 2)
        Assert.assert_false(kael.inventory.can_add("minor_heal_potion", 1, kael),
                        "инвентарь полон (can_add false)")
        Assert.assert_false(AlchemyManager.can_craft(kael, "r_minor_heal_potion"),
                        "can_craft false при полном инвентаре")
        var result := AlchemyManager.craft(kael, "r_minor_heal_potion")
        Assert.assert_false(bool(result.get("ok", true)), "craft отклонён (транзакция не началась)")
        Assert.assert_eq(kael.inventory.count_item("herb_bloodroot"), 2,
                        "травы НЕ списаны при отклонении")
        Assert.end_case()
