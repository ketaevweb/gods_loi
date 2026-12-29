# test_p6_enemy_data.gd — данные врагов/заклинаний и их загрузка (промпт 7.1).
extends RefCounted


func run_all() -> void:
        _test_enemies_table()
        _test_spells_table()
        _test_enemy_data_roundtrip()
        _test_difficulty_scaling()
        _test_character_data_battle_fields()


func _test_enemies_table() -> void:
        Assert.begin_case("enemy_data: enemies.json — 7 врагов, все поля валидны")
        var table := DB.get_table("enemies")
        Assert.assert_eq(table.size(), 7, "7 записей в enemies.json")
        var required_ids := ["rat", "wolf", "bandit", "skeleton", "mortagorn_cleric", "boar", "bear"]
        for id in required_ids:
                Assert.assert_true(table.has(id), "есть враг '%s'" % id)
        for id in table:
                var raw: Dictionary = table[id]
                var data := EnemyData.from_dict(raw)
                Assert.assert_true(EnemyData.VALID_ROLES.has(data.role), "%s: role валиден" % id)
                Assert.assert_true(data.max_hp > 0, "%s: max_hp > 0" % id)
                Assert.assert_true(data.xp_reward >= 0, "%s: xp_reward >= 0" % id)
                Assert.assert_true(data.gold_reward_max >= data.gold_reward_min,
                                "%s: gold max >= min" % id)
                for entry in data.loot_table:
                        var item_id := String(entry.get("item_id", ""))
                        Assert.assert_false(DB.get_item(item_id).is_empty(),
                                        "%s: loot '%s' существует в items.json" % [id, item_id])
                        Assert.assert_true(float(entry.get("chance", 0.0)) > 0.0 \
                                        and float(entry.get("chance", 0.0)) <= 1.0,
                                        "%s: loot chance в 0..1" % id)
                for spell_id in data.spells:
                        Assert.assert_false(DB.get_spell(spell_id).is_empty(),
                                        "%s: spell '%s' существует в spells.json" % [id, spell_id])
                for key in data.defences:
                        Assert.assert_true(StatsFormula.ALL_DEF_TYPES.has(key),
                                        "%s: защита '%s' из 7 типов" % [id, key])
        # Лор-проверки промпта: клирик — caster с Death-магией; скелет устойчив к смерти.
        var cleric := EnemyData.from_dict(DB.get_enemy("mortagorn_cleric"))
        Assert.assert_eq(cleric.role, "caster", "клирик — caster")
        Assert.assert_eq(String(cleric.spells[0]), "death_bolt", "клирик кастует death_bolt")
        Assert.assert_eq(int(cleric.defences.get("death", 0)), 80, "клирик: death-защита 80 (лор p.11)")
        var skeleton := EnemyData.from_dict(DB.get_enemy("skeleton"))
        Assert.assert_eq(int(skeleton.defences.get("death", 0)), 50, "скелет: death 50")
        var rat := EnemyData.from_dict(DB.get_enemy("rat"))
        # P9 (BLOCK 1): баланс v6 — rat 130 (см. BALANCE.md «P9 Balance»).\n        Assert.assert_eq(rat.max_hp, 130, "rat hp 130")
        Assert.assert_eq(rat.xp_reward, 5, "rat xp 5")
        Assert.end_case()


func _test_spells_table() -> void:
        Assert.begin_case("enemy_data: spells.json — 4 заклинания, школы валидны")
        var table := DB.get_table("spells")
        Assert.assert_true(table.size() >= 4, "минимум 4 заклинания (got %d)" % table.size())
        var required := ["death_bolt", "fire_bolt", "ice_shard", "heal"]
        for id in required:
                Assert.assert_true(table.has(id), "есть заклинание '%s'" % id)
                var spell: Dictionary = table[id]
                Assert.assert_true(BattleFormulas.VALID_SCHOOLS.has(String(spell.get("school", ""))),
                                "%s: school валидна" % id)
                Assert.assert_true(int(spell.get("mana_cost", 0)) > 0, "%s: mana_cost > 0" % id)
                Assert.assert_true(int(spell.get("power", 0)) > 0, "%s: power > 0" % id)
        Assert.assert_eq(String(table["heal"].get("target", "")), "self", "heal — self")
        Assert.assert_eq(String(table["death_bolt"].get("school", "")), "death", "death_bolt — школа death")
        Assert.end_case()


func _test_enemy_data_roundtrip() -> void:
        Assert.begin_case("enemy_data: from_dict/to_dict симметричны (bear)")
        var raw: Dictionary = DB.get_enemy("bear")
        var data := EnemyData.from_dict(raw)
        var copy := EnemyData.from_dict(data.to_dict())
        Assert.assert_eq(copy.id, data.id, "id")
        Assert.assert_eq(copy.max_hp, data.max_hp, "max_hp")
        Assert.assert_eq(copy.melee_power, data.melee_power, "melee_power")
        Assert.assert_eq(copy.defences.get("pierce", 0), data.defences.get("pierce", 0), "pierce")
        Assert.assert_eq(copy.loot_table.size(), data.loot_table.size(), "loot_table")
        Assert.assert_eq(copy.total_initiative(), data.total_initiative(),
                        "total_initiative = dex + initiative")
        Assert.assert_eq(copy.model_size, data.model_size, "model_size")
        Assert.end_case()


func _test_difficulty_scaling() -> void:
        Assert.begin_case("enemy_data: difficulty scaling — Easy 0.7 / Hard 1.3, floor")
        Assert.assert_eq(BattleFormulas.scale_by_difficulty(130, 0), 91, "rat hp Easy: 130*0.7=91")
        Assert.assert_eq(BattleFormulas.scale_by_difficulty(130, 1), 130, "rat hp Normal: 130")
        Assert.assert_eq(BattleFormulas.scale_by_difficulty(130, 2), 169, "rat hp Hard: 130*1.3=169")
        Assert.assert_eq(BattleFormulas.scale_by_difficulty(3, 0), 2, "melee 8*0.7=5.6 -> 5? нет: 3*0.7=2.1 -> 2")
        Assert.assert_eq(BattleFormulas.scale_by_difficulty(45, 2), 58, "cleric magic Hard: 58 (floor 58.5)")
        # Награда тоже масштабируется (промпт 2.4: xp/gold ×0.7/×1.3).
        Assert.assert_eq(BattleFormulas.scale_by_difficulty(5, 0), 3, "rat xp Easy: 3")
        Assert.assert_eq(BattleFormulas.scale_by_difficulty(5, 2), 6, "rat xp Hard: 6")
        Assert.end_case()


func _test_character_data_battle_fields() -> void:
        Assert.begin_case("enemy_data: CharacterData.default_row/spells (P6 поля)")
        var lyra_raw: Dictionary = DB.get_character("lyra")
        var lyra := CharacterData.from_dict(lyra_raw)
        Assert.assert_eq(lyra.default_row, 1, "lyra — задний ряд (mage)")
        Assert.assert_true(lyra.spells_known.has("fire_bolt"), "lyra знает fire_bolt (P7: spells_known)")
        Assert.assert_true(lyra.spells_known.has("heal"), "lyra знает heal (P7: spells_known)")
        var ervin := CharacterData.from_dict(DB.get_character("ervin"))
        Assert.assert_eq(ervin.default_row, 0, "ervin — передний ряд")
        Assert.assert_true(ervin.spells.is_empty(), "ervin без заклинаний")
        # Дефолт: отсутствие полей в JSON не ломает from_dict.
        var bare := CharacterData.from_dict({"id": "x"})
        Assert.assert_eq(bare.default_row, 0, "default_row дефолт 0")
        Assert.assert_true(bare.spells.is_empty(), "spells дефолт пусто")
        Assert.end_case()
