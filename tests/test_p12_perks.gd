# test_p12_perks.gd — P12 BLOCK 2: перки (выбор 1 из 3 при level-up).
# perks.json (20 записей), available_perks по min_level/prerequisites,
# эффекты: sharp_edge/iron_skin/eagle_eye/bulwark/стакирование, alchemist,
# trader, scholar, ability_bonus (brutal_strike x power_strike) в РЕАЛЬНОМ
# BattleManager, ley_line (+5 MP в начале раунда), LevelUpWindow-карточки.
extends RefCounted

const SAVE_SLOT: int = 3


func run_all() -> void:
        await Engine.get_main_loop().process_frame
        _test_perks_data()
        _test_available_perks()
        _test_choose_and_stat_effects()
        _test_stacking_and_defences()
        _test_alchemist_and_trader()
        _test_scholar_xp()
        await _test_ability_bonus_in_battle()
        await _test_ley_line_regen()
        _test_save_load_perks()
        await _test_window_perk_cards()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _set_mode(mode: String) -> void:
        Settings.values["level_up_mode"] = mode


func _test_perks_data() -> void:
        Assert.begin_case("p12_perks: perks.json — 20 записей, поля валидны")
        var table: Dictionary = DB.get_table("perks")
        Assert.assert_eq(table.size(), 20, "20 перков")
        var categories := ["combat", "magic", "ranged", "utility"]
        var effect_types := ["damage_pct", "crit_add", "hp_pct", "mp_pct", "speed_pct",
                        "ability_bonus", "mp_regen", "back_row_dodge_add", "craft_bonus",
                        "trade_bonus", "xp_bonus", "defence_pct", "stat_pct"]
        for id in table:
                var perk: Dictionary = table[id]
                Assert.assert_true(categories.has(String(perk.get("category", ""))),
                                "%s: category валиден" % id)
                Assert.assert_true(int(perk.get("min_level", -1)) >= 2,
                                "%s: min_level >= 2" % id)
                var effect: Dictionary = perk.get("effect", {})
                Assert.assert_true(effect_types.has(String(effect.get("type", ""))),
                                "%s: effect.type валиден" % id)
                Assert.assert_true(float(effect.get("value", -1.0)) > 0.0,
                                "%s: value > 0" % id)
                Assert.assert_false(String(perk.get("display_name", "")).is_empty(),
                                "%s: display_name задан (EN канон)" % id)
        # prerequisites ссылаются на существующие id.
        for id in table:
                for req in table[id].get("prerequisites", []):
                        Assert.assert_true(table.has(String(req)),
                                        "%s: prereq '%s' существует" % [id, String(req)])
        # Категории: 6 combat + 5 magic + 5 ranged + 4 utility (решение P12).
        var by_cat := {"combat": 0, "magic": 0, "ranged": 0, "utility": 0}
        for id in table:
                by_cat[String(table[id].get("category", ""))] += 1
        Assert.assert_eq(int(by_cat["combat"]), 6, "6 combat")
        Assert.assert_eq(int(by_cat["magic"]), 5, "5 magic")
        Assert.assert_eq(int(by_cat["ranged"]), 5, "5 ranged")
        Assert.assert_eq(int(by_cat["utility"]), 4, "4 utility")
        Assert.end_case()


func _test_available_perks() -> void:
        Assert.begin_case("p12_perks: available_perks — min_level и prerequisites")
        _set_mode("auto")
        Game.new_game(12100)
        var ervin := Game.party[1]
        Assert.assert_eq(ervin.available_perks().size(), 0,
                        "уровень 1: пусто (все min_level >= 2)")
        ervin.add_hero_xp(ervin.xp_to_next())  # уровень 2
        Assert.assert_true(ervin.available_perks().size() >= 5,
                        "уровень 2: 5+ доступных (фактически %d)" % ervin.available_perks().size())
        Assert.assert_false(ervin.available_perks().has("brutal_strike"),
                        "brutal_strike недоступен: prereq sharp_edge не взят")
        Assert.assert_false(ervin.available_perks().has("heavy_hand"),
                        "heavy_hand недоступен на уровне 2 (min_level 3)")
        ervin.add_hero_xp(ervin.xp_to_next())  # уровень 3
        ervin.choose_perk("sharp_edge")
        Assert.assert_false(ervin.available_perks().has("sharp_edge"),
                        "взятый перк не предлагается снова")
        Assert.assert_true(ervin.available_perks().has("heavy_hand"),
                        "heavy_hand открыт после sharp_edge (уровень 3)")
        Assert.end_case()


func _test_choose_and_stat_effects() -> void:
        Assert.begin_case("p12_perks: choose_perk и эффекты статов (P2 база -> множители)")
        _set_mode("auto")
        Game.new_game(12101)
        var ervin := Game.party[1]
        while ervin.hero_level < 14:
                ervin.add_hero_xp(ervin.xp_to_next())
        Assert.assert_eq(ervin.get_melee_power(), 256, "melee 256 без перков (P2)")
        Assert.assert_eq(ervin.max_hp, 183, "HP 183 без перков (P2)")
        var crit_before: float = ervin.get_crit_chance()
        # sharp_edge: melee ×1.1 -> 281.6 -> 282.
        Assert.assert_true(ervin.choose_perk("sharp_edge"), "sharp_edge выбран")
        Assert.assert_true(ervin.perks.has("sharp_edge"), "perks содержит sharp_edge")
        Assert.assert_eq(ervin.get_melee_power(), 282, "melee 282 (256 × 1.1)")
        # iron_skin: HP ×1.15 -> 210.45 -> 210.
        Assert.assert_true(ervin.choose_perk("iron_skin"), "iron_skin выбран")
        Assert.assert_eq(ervin.max_hp, 210, "HP 210 (183 × 1.15)")
        # eagle_eye: crit +0.05.
        Assert.assert_true(ervin.choose_perk("eagle_eye"), "eagle_eye выбран")
        Assert.assert_true(absf(ervin.get_crit_chance() - (crit_before + 0.05)) < 0.0001,
                        "crit +0.05")
        # Неизвестный/недоступный перк — false.
        Assert.assert_false(ervin.choose_perk("nonexistent_perk"), "неизвестный -> false")
        Assert.assert_false(ervin.choose_perk("sharp_edge"), "повторный выбор -> false")
        Assert.assert_false(ervin.perks.has("heavy_hand"), "heavy_hand ещё не взят (окрыт, но не выбран)")
        Assert.end_case()


func _test_stacking_and_defences() -> void:
        Assert.begin_case("p12_perks: аддитивное стакирование + bulwark по типам защит")
        _set_mode("auto")
        Game.new_game(12102)
        var ervin := Game.party[1]
        while ervin.hero_level < 14:
                ervin.add_hero_xp(ervin.xp_to_next())
        ervin.choose_perk("sharp_edge")
        ervin.choose_perk("heavy_hand")
        Assert.assert_eq(ervin.get_melee_power(), 320, "melee 320 (256 × 1.25 — аддитивно)")
        ervin.choose_perk("iron_skin")
        ervin.choose_perk("tough")
        Assert.assert_eq(ervin.max_hp, 229, "HP 229 (183 × 1.25 = 228.75 — аддитивно, round)")
        # bulwark: pierce/crush ×1.15, остальные защиты без изменений.
        var crush_before: int = ervin.get_defence("crush")
        var pierce_before: int = ervin.get_defence("pierce")
        var fire_before: int = ervin.get_defence("fire")
        ervin.choose_perk("bulwark")
        Assert.assert_eq(ervin.get_defence("crush"), int(round(float(crush_before) * 1.15)),
                        "crush ×1.15")
        Assert.assert_eq(ervin.get_defence("pierce"), int(round(float(pierce_before) * 1.15)),
                        "pierce ×1.15")
        Assert.assert_eq(ervin.get_defence("fire"), fire_before, "fire без изменений")
        Assert.end_case()


func _test_alchemist_and_trader() -> void:
        Assert.begin_case("p12_perks: alchemist (+10% крафт) и trader (цены)")
        _set_mode("auto")
        Game.new_game(12103)
        var ervin := Game.party[1]
        while ervin.hero_level < 2:
                ervin.add_hero_xp(ervin.xp_to_next())
        var recipes := AlchemyManager.all_recipes()
        var recipe: Dictionary = recipes[0]
        var chance_before: float = AlchemyManager.adjusted_success_chance(ervin, recipe)
        ervin.choose_perk("alchemist")
        var chance_after: float = AlchemyManager.adjusted_success_chance(ervin, recipe)
        Assert.assert_true(absf(chance_after - minf(chance_before + 0.10, 0.95)) < 0.0001,
                        "крафт +10% (cap 0.95)")
        # trader: buy ×0.9, sell ×1.1.
        var buy_base := TradeManager.buy_price("merchant_test", "iron_sword")
        var sell_base := TradeManager.sell_price("merchant_test", "iron_sword")
        ervin.choose_perk("trader")
        Assert.assert_eq(TradeManager.buy_price("merchant_test", "iron_sword", ervin),
                        int(round(float(buy_base) * 0.9)), "buy ×0.9")
        Assert.assert_eq(TradeManager.sell_price("merchant_test", "iron_sword", ervin),
                        int(round(float(sell_base) * 1.1)), "sell ×1.1")
        Assert.assert_eq(TradeManager.buy_price("merchant_test", "iron_sword"), buy_base,
                        "без character — базовые цены (старые вызовы не затронуты)")
        Assert.end_case()


func _test_scholar_xp() -> void:
        Assert.begin_case("p12_perks: scholar — +5% XP")
        _set_mode("auto")
        Game.new_game(12104)
        var ervin := Game.party[1]
        ervin.add_hero_xp(40)  # xp_to_next(1)=60 — без level-up
        Assert.assert_eq(ervin.xp, 40, "без перка xp == amount")
        Game.new_game(12105)
        ervin = Game.party[1]
        while ervin.hero_level < 2:
                ervin.add_hero_xp(ervin.xp_to_next())
        ervin.choose_perk("scholar")
        ervin.add_hero_xp(40)
        Assert.assert_eq(ervin.xp, 42, "scholar: 40 -> 42 (round 42.0)")
        Assert.end_case()


func _test_ability_bonus_in_battle() -> void:
        Assert.begin_case("p12_perks: brutal_strike + power_strike — урон вырос (реальный бой)")
        _set_mode("auto")
        # Бой A: без перков. Бой B: sharp_edge + brutal_strike. Одинаковый seed ->
        # одинаковая последовательность бросков -> разница только от множителя
        # (melee 256×1.1=282; ability mult 1.5×1.1=1.65).
        var damage_a := await _power_strike_damage(12110, false)
        var damage_b := await _power_strike_damage(12110, true)
        Assert.assert_true(damage_b > damage_a,
                        "с перком урон выше (%d > %d)" % [damage_b, damage_a])
        Assert.assert_true(damage_b - damage_a >= 40,
                        "разница существенна (expected ×1.65 vs ×1.5 на melee 282 vs 256)")
        Assert.end_case()


func _power_strike_damage(seed_value: int, with_perks: bool) -> int:
        Game.new_game(seed_value)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        var ervin := Game.get_active_character()
        if with_perks:
                ervin.choose_perk("sharp_edge")
                ervin.choose_perk("brutal_strike")
        var manager := BattleManager.new()
        manager.start_battle([ervin], [0], ["rat"], 1)
        var captured := {"damage": 0}
        manager.action_resolved.connect(func(result: Dictionary) -> void:
                if String(result.get("type", "")) == "ability" \
                                and String(result.get("ability_id", "")) == "power_strike" \
                                and result.has("damage"):
                        captured["damage"] = int(result["damage"])
        )
        var steps := 0
        while steps < 20:
                steps += 1
                var actor := manager.current_actor
                if actor == null or manager.finished:
                        break
                if actor.is_player_side and actor.abilities.has("power_strike") \
                                and actor.can_use_ability("power_strike"):
                        manager.execute_player_action({"type": "ability", "ability_id": "power_strike", "target_idx": 0})
                        break
                if actor.is_player_side:
                        manager.execute_player_action({"type": "attack", "target_idx": 0})
                else:
                        manager.execute_enemy_action()
        manager.queue_free()
        await _frames(1)
        return int(captured["damage"])


func _test_ley_line_regen() -> void:
        Assert.begin_case("p12_perks: ley_line — +5 MP в начале каждого раунда")
        _set_mode("auto")
        Game.new_game(12120)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        var ervin := Game.get_active_character()
        ervin.choose_perk("ley_line")
        var manager := BattleManager.new()
        manager.start_battle([ervin], [0], ["bear"], 1)  # bear 1100 HP — переживёт раунд
        var combatant: BattleCombatant = manager.player_party[0]
        combatant.current_mp = maxi(0, combatant.current_mp - 10)
        var mp_before := combatant.current_mp
        # Полный раунд: оба актора действуют -> _end_round -> regen.
        var steps := 0
        var rounds_before := manager.round_number
        while manager.round_number <= rounds_before and steps < 30:
                steps += 1
                var actor := manager.current_actor
                if actor == null or manager.finished:
                        break
                if actor.is_player_side:
                        manager.execute_player_action({"type": "attack", "target_idx": 0})
                else:
                        manager.execute_enemy_action()
        Assert.assert_true(manager.round_number > rounds_before, "раунд завершился")
        Assert.assert_true(combatant.current_mp >= mp_before + 5,
                        "MP вырос на 5+ (%d -> %d)" % [mp_before, combatant.current_mp])
        manager.queue_free()
        await _frames(1)
        Assert.end_case()


func _test_save_load_perks() -> void:
        Assert.begin_case("p12_perks: сейв/лоад несёт perks")
        _set_mode("auto")
        Game.new_game(12130)
        var ervin := Game.party[1]
        while ervin.hero_level < 2:
                ervin.add_hero_xp(ervin.xp_to_next())
        ervin.choose_perk("sharp_edge")
        ervin.choose_perk("iron_skin")
        Assert.assert_eq(ervin.perks.size(), 2, "2 перка перед сейвом")
        var hp_before_save := ervin.max_hp
        SaveSystem.save_slot(SAVE_SLOT)
        Game.new_game(999)
        SaveSystem.load_slot(SAVE_SLOT)
        var loaded := Game.party[1]
        Assert.assert_eq(loaded.perks.size(), 2, "perks восстановлены")
        Assert.assert_true(loaded.perks.has("sharp_edge"), "sharp_edge в сейве")
        Assert.assert_true(loaded.perks.has("iron_skin"), "iron_skin в сейве")
        Assert.assert_eq(loaded.max_hp, hp_before_save, "эффекты перков пересчитаны при загрузке")
        SaveSystem.delete_slot(SAVE_SLOT)
        Assert.end_case()


func _test_window_perk_cards() -> void:
        Assert.begin_case("p12_perks: LevelUpWindow — 3 карточки, выбор, блокировка")
        _set_mode("manual")
        Game.new_game(12140)
        var ervin := Game.party[1]
        ervin.add_hero_xp(ervin.xp_to_next())  # уровень 2, unspent 1
        var win: Node = (load("res://scripts/ui/LevelUpWindow.gd") as GDScript).new()
        win.setup(ervin)
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(2)
        var offered: Array = win._offered_perks
        Assert.assert_eq(offered.size(), 3, "3 варианта на уровне 2")
        Assert.assert_eq(win._perk_buttons.size(), 3, "3 карточки построены")
        # Выбор первой карточки.
        var chosen: String = String(offered[0])
        var card: Button = win._perk_buttons[chosen]
        card.emit_signal("pressed")
        await _frames(1)
        Assert.assert_true(ervin.perks.has(chosen), "перк записан в Character")
        Assert.assert_true(card.disabled, "выбранная карточка disabled")
        Assert.assert_eq(win._perk_chosen_id, chosen, "окно знает выбор")
        # Повторное нажатие другой карточки не меняет выбор (окончательность).
        var second: String = String(offered[1])
        (win._perk_buttons[second] as Button).emit_signal("pressed")
        await _frames(1)
        Assert.assert_eq(ervin.perks.size(), 1, "второй выбор отклонён")
        # Level 1 (нет доступных) — секция скрыта.
        Game.new_game(12141)
        ervin = Game.party[1]
        var win2: Node = (load("res://scripts/ui/LevelUpWindow.gd") as GDScript).new()
        win2.setup(ervin)
        Engine.get_main_loop().root.add_child(win2)
        await _frames(1)
        Assert.assert_null(win2._perk_row, "уровень 1: секция перков скрыта")
        win2.queue_free()
        win.close()
        await _frames(2)
        Assert.end_case()
        _set_mode("auto")
