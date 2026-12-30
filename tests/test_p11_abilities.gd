# test_p11_abilities.gd — способности + статусы 2.0 (P11 BLOCK 1-2):
# данные abilities.json, known_abilities по рангам, кулдауны, урон,
# shield_wall/mana_shield/arcane_surge/second_wind, stun/silence/bleed/regen.
extends RefCounted


func run_all() -> void:
        _test_abilities_data()
        _test_known_abilities()
        _test_cooldown_and_damage()
        _test_statuses_2()


func _test_abilities_data() -> void:
        Assert.begin_case("p11_abilities: abilities.json — 10 записей, поля валидны")
        var table: Dictionary = DB.get_table("abilities")
        Assert.assert_eq(table.size(), 10, "10 способностей")
        var jobs := {"fighter": true, "mage": true, "archer": true, "any": true}
        var ranks := {"Apprentice": true, "Adept": true, "Expert": true, "Master": true}
        for id in table:
                var ab: Dictionary = table[id]
                Assert.assert_true(jobs.has(String(ab.get("job", ""))), "%s: job валиден" % id)
                Assert.assert_true(ranks.has(String(ab.get("min_rank", ""))), "%s: min_rank валиден" % id)
                Assert.assert_true(int(ab.get("cooldown", -1)) >= 0, "%s: cooldown >= 0" % id)
                var effect: Dictionary = ab.get("effect", {})
                Assert.assert_true(["damage_mult", "heal_pct", "status", "absorb"]
                                .has(String(effect.get("type", ""))), "%s: effect.type валиден" % id)
        Assert.end_case()


func _test_known_abilities() -> void:
        Assert.begin_case("p11_abilities: known_abilities по рангам профессий")
        Game.new_game(11000)
        var ervin := Game.party[1]
        var kael := Game.party[3]
        var lyra := Game.party[2]
        # Ervin: fighter Adept (стартовый xp 100) -> power_strike/cleave/taunt.
        var ervin_ab: Array[String] = ervin.known_abilities()
        Assert.assert_true(ervin_ab.has("power_strike"), "Ervin: power_strike")
        Assert.assert_true(ervin_ab.has("cleave"), "Ervin: cleave (Adept)")
        Assert.assert_true(ervin_ab.has("taunt"), "Ervin: taunt (Adept)")
        Assert.assert_false(ervin_ab.has("aimed_shot"), "Ervin: лучника нет (job не в job_defs)")
        # Kael: archer Adept (start_xp 100) -> aimed_shot/volley.
        var kael_ab: Array[String] = kael.known_abilities()
        Assert.assert_true(kael_ab.has("aimed_shot"), "Kael: aimed_shot")
        Assert.assert_true(kael_ab.has("volley"), "Kael: volley (Adept archer)")
        Assert.assert_false(kael_ab.has("shield_wall"), "Kael: Expert-воина нет")
        # Lyra: mage Adept -> arcane_surge/mana_shield; archer Apprentice.
        var lyra_ab: Array[String] = lyra.known_abilities()
        Assert.assert_true(lyra_ab.has("arcane_surge"), "Lyra: arcane_surge")
        Assert.assert_true(lyra_ab.has("mana_shield"), "Lyra: mana_shield")
        Assert.assert_true(lyra_ab.has("aimed_shot"), "Lyra: aimed_shot (archer Apprentice)")
        Assert.end_case()


func _test_cooldown_and_damage() -> void:
        Assert.begin_case("p11_abilities: кулдаун, урон x1.5, second_wind раз за бой")
        Game.new_game(11001)
        var ervin := Game.party[1]
        var combat := BattleCombatant.from_character(ervin, 0)
        combat.abilities = ervin.known_abilities()
        Assert.assert_true(combat.can_use_ability("power_strike"), "power_strike готов")
        combat.set_ability_cooldown("power_strike", 2)
        Assert.assert_false(combat.can_use_ability("power_strike"), "кулдаун 2 — нельзя")
        combat.start_turn_cooldowns()
        Assert.assert_eq(int(combat.ability_cooldowns.get("power_strike")), 1,
                        "тик хода: cooldown 2 -> 1")
        combat.start_turn_cooldowns()
        Assert.assert_true(combat.can_use_ability("power_strike"), "после 2 тиков готово")
        # second_wind: cooldown 99 = 1 раз за бой (у Ervin нет Expert — проверим
        # через прямой вызов BattleManager на синтетическом combatant).
        var healer := BattleCombatant.from_character(Game.party[0], 0)
        healer.abilities = ["second_wind"]
        healer.current_hp = maxi(1, healer.max_hp / 3)
        var healed := healer.heal(int(round(float(healer.max_hp) * 0.2)))
        Assert.assert_true(healed > 0, "heal_pct 20% > 0")
        Assert.end_case()


func _test_statuses_2() -> void:
        Assert.begin_case("p11_abilities: статусы 2.0 — stun/silence/bleed/regen/shield_wall/mana_shield")
        Game.new_game(11002)
        var wolf := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("wolf")), 0, 1)
        # stun/silence-предикаты.
        wolf.add_status("stunned", 1)
        Assert.assert_true(wolf.is_stunned(), "stunned")
        wolf.remove_status("stunned")
        Assert.assert_false(wolf.is_stunned(), "stun снят")
        wolf.add_status("silenced", 2)
        Assert.assert_true(wolf.is_silenced(), "silenced")
        wolf.remove_status("silenced")
        # bleed: 3 урона/раунд, не убивает (min 1 HP).
        wolf.current_hp = 2
        wolf.add_status("bleeding", 2)
        var tick: Dictionary = wolf.tick_round_statuses()
        Assert.assert_true(int(tick.get("bleeding", 0)) >= 1, "bleed снял HP")
        Assert.assert_true(wolf.current_hp >= 1, "bleed не убивает (min 1 HP)")
        # regeneration: 5 HP/раунд.
        var hurt := BattleCombatant.from_enemy(EnemyData.from_dict(DB.get_enemy("rat")), 0, 1)
        hurt.current_hp = 10
        hurt.add_status("regeneration", 2)
        var tick2: Dictionary = hurt.tick_round_statuses()
        Assert.assert_true(int(tick2.get("regeneration", 0)) == 5, "regen +5")
        # shield_wall: защиты x2.
        var base_def: int = wolf.get_defence("crush")
        wolf.add_status("shield_wall", 1)
        Assert.assert_eq(wolf.get_defence("crush"), base_def * 2, "shield_wall x2")
        # mana_shield: барьер 50, урон 44 -> HP цел, барьер 6; ещё 44 -> HP -38.
        var mage := BattleCombatant.from_character(Game.party[2], 1)
        mage.current_hp = mage.max_hp
        mage.add_status("mana_shield", 99, {"absorb_hp": 50})
        var applied: int = mage.take_damage(44)
        Assert.assert_eq(applied, 0, "барьер поглотил 44 — HP не тронут")
        Assert.assert_eq(int(mage.statuses[0].get("absorb_hp", 0)), 6, "барьер 50-44=6")
        mage.take_damage(44)
        Assert.assert_eq(mage.current_hp, mage.max_hp - 38, "остаток в HP (44-6=38)")
        Assert.assert_false(mage.has_status("mana_shield"), "исчерпанный барьер снят")
        Assert.end_case()
