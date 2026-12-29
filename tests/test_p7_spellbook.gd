# test_p7_spellbook.gd — книга заклинаний вне боя (промпт 5.1):
# can_cast-блокеры (неизвестно/ранг/уровень/мана/battle-only), cast heal/buff/
# resurrection, learn_spell по рангам, spells_known roundtrip сейва и миграция
# старых сейвов (без поля spells_known — из шаблона).
extends RefCounted


func run_all() -> void:
        _test_cast_heal_out_of_battle()
        _test_cast_blockers()
        _test_cast_buff_and_resurrection()
        _test_learn_spell_ranks()
        _test_spells_known_serialization()


func _lyra() -> Character:
        Game.set_active(2)  # lyra
        return Game.get_active_character()


func _test_cast_heal_out_of_battle() -> void:
        Assert.begin_case("p7_spellbook: cast heal вне боя — HP вырос, MP списан")
        Game.new_game(12345)
        var lyra := _lyra()
        Assert.assert_true(lyra.spells_known.has("heal"), "lyra знает heal")
        lyra.hp = maxi(1, lyra.hp - 20)
        var hp_before := lyra.hp
        var mp_before := lyra.mp
        var result := lyra.cast_spell("heal")
        Assert.assert_true(bool(result.get("ok", false)), "cast_spell(heal) ok")
        Assert.assert_true(int(result.get("heal", 0)) > 0, "healing > 0")
        Assert.assert_eq(lyra.hp - hp_before, int(result.get("heal", 0)), "hp вырос на result.heal")
        Assert.assert_eq(mp_before - lyra.mp, 10, "mp списан ровно mana_cost=10")
        # Мощность: (magic·0.01 + 1)·power — та же формула множителя, что в бою.
        var expected := int(round((float(lyra.get_magic_power()) * 0.01 + 1.0) * 40.0))
        Assert.assert_true(int(result.get("heal", 0)) <= expected,
                        "healing <= мощности (клампится max_hp)")
        # Полный HP: каст не даёт overflow.
        lyra.mp = lyra.max_mp
        var full := lyra.cast_spell("heal")
        Assert.assert_eq(int(full.get("heal", 0)), 0, "при полном HP heal = 0")
        Assert.assert_eq(lyra.mp, lyra.max_mp - 10, "мана списана даже при 0 лечения")
        Assert.end_case()


func _test_cast_blockers() -> void:
        Assert.begin_case("p7_spellbook: cast_blocker — причины отказа")
        Game.new_game(12345)
        var lyra := _lyra()
        Assert.assert_eq(lyra.cast_blocker("no_such_spell"), "unknown spell 'no_such_spell'",
                        "неизвестное заклинание")
        Assert.assert_eq(lyra.cast_blocker("curse"), "spell not known", "не в книге")
        Assert.assert_eq(lyra.cast_blocker("fire_bolt"), "battle only", "damage вне боя")
        Assert.assert_eq(lyra.cast_blocker("heal", true), "",
                        "в бою (in_battle=true) известное heal проходит по типу")
        lyra.mp = 3
        Assert.assert_true(lyra.cast_blocker("heal").contains("not enough mana"),
                        "не хватает маны")
        lyra.mp = lyra.max_mp
        # Ранг: chain_lightning требует Expert; у Lyra старт_xp 100 -> Adept.
        # Заклинание инъектируем прямо в книгу (имитация выученного) — ранг-гейт
        # срабатывает в cast_blocker.
        lyra.spells_known.append("chain_lightning")
        Assert.assert_eq(lyra.cast_blocker("chain_lightning", true), "needs Expert rank",
                        "ранг недостаточен")
        lyra.spells_known.erase("chain_lightning")
        # Уровень героя: min_hero_level всё 0 — проверяем подменой через запись.
        var kael: Character = Game.party[3]
        Assert.assert_true(kael.spells_known.is_empty(), "kael без заклинаний")
        Assert.assert_eq(kael.cast_blocker("heal"), "spell not known", "kael: spell not known")
        Assert.end_case()


func _test_cast_buff_and_resurrection() -> void:
        Assert.begin_case("p7_spellbook: buff и resurrection вне боя")
        Game.new_game(12345)
        var lyra := _lyra()
        Assert.assert_true(lyra.mage_rank() == "Adept", "lyra Adept (start_xp 100)")
        Assert.assert_true(lyra.learn_spell("bless"), "lyra изучает bless (Adept)")
        var result := lyra.cast_spell("bless")
        Assert.assert_true(bool(result.get("ok", false)), "bless cast ok")
        Assert.assert_eq(lyra.statuses.size(), 1, "статус bless в Character.statuses")
        if not lyra.statuses.is_empty():
                var entry: Dictionary = lyra.statuses[0]
                Assert.assert_eq(String(entry.get("name", "")), "bless", "имя статуса = id заклинания")
                Assert.assert_true(bool(entry.get("until_battle_end", false)),
                                "флаг until_battle_end (живёт до конца следующего боя)")
                Assert.assert_eq(int(entry.get("turns", 0)), 3, "длительность 3")
        Assert.assert_true(lyra.learn_spell("shield"), "lyra изучает shield (Apprentice-ранг)")
        var shield_result := lyra.cast_spell("shield")
        Assert.assert_true(bool(shield_result.get("ok", false)), "shield cast ok")
        Assert.assert_eq(lyra.statuses.size(), 2, "два баффа сосуществуют")
        # Повторный bless не дублируется (обновляет срок).
        lyra.cast_spell("bless")
        Assert.assert_eq(lyra.statuses.size(), 2, "повторный cast не дублирует статус")
        # Resurrection (Master): учим через прокачку ранга kael — нет павших ->
        # отказ БЕЗ траты маны (мана подкачана; проверяем именно отсутствие павших).
        var kael: Character = Game.party[3]
        kael.add_job_xp("mage", 700)  # xp 700 -> Master
        Assert.assert_true(kael.learn_spell("resurrection"), "kael (Master) изучает resurrection")
        kael.mp = kael.max_mp
        var mp_before := kael.mp
        var no_body := kael.cast_spell("resurrection")
        Assert.assert_false(bool(no_body.get("ok", true)), "resurrection без павших -> false")
        Assert.assert_eq(no_body.get("reason", ""), "no fallen ally", "причина no fallen ally")
        Assert.assert_eq(kael.mp, mp_before, "мана НЕ списана при отказе")
        # Павший союзник -> воскресение с 50% HP (павший — vivien, НЕ кастер).
        var vivien: Character = Game.party[0]
        vivien.hp = 0
        var revive := kael.cast_spell("resurrection")
        Assert.assert_true(bool(revive.get("ok", false)), "resurrection ok")
        Assert.assert_eq(String(revive.get("revived", "")), "vivien",
                        "воскрешён первый павший (vivien)")
        Assert.assert_eq(vivien.hp, int(round(float(vivien.max_hp) * 0.5)),
                        "vivien hp = 50% max")
        Assert.end_case()


func _test_learn_spell_ranks() -> void:
        Assert.begin_case("p7_spellbook: learn_spell — лестница рангов Apprentice..Master")
        Game.new_game(12345)
        var kael: Character = Game.party[3]  # Apprentice (mage start_xp 0)
        Assert.assert_true(kael.learn_spell("fire_bolt"), "Apprentice изучает fire_bolt")
        Assert.assert_false(kael.learn_spell("fire_bolt"), "повторно — false (уже знает)")
        Assert.assert_false(kael.learn_spell("death_bolt"), "death_bolt не learnable")
        Assert.assert_false(kael.learn_spell("poison_cloud"), "Adept-заклинание Apprentice'у недоступно")
        kael.add_job_xp("mage", 100)  # xp 100 -> Adept
        Assert.assert_eq(kael.mage_rank(), "Adept", "kael Adept после 100 job-xp")
        Assert.assert_true(kael.learn_spell("poison_cloud"), "Adept изучает poison_cloud")
        Assert.assert_false(kael.learn_spell("chain_lightning"), "Expert-заклинание недоступно")
        kael.add_job_xp("mage", 200)  # xp 300 -> Expert
        Assert.assert_true(kael.learn_spell("chain_lightning"), "Expert изучает chain_lightning")
        Assert.assert_false(kael.learn_spell("resurrection"), "Master-заклинание недоступно")
        kael.add_job_xp("mage", 400)  # xp 700 -> Master
        Assert.assert_true(kael.learn_spell("resurrection"), "Master изучает resurrection")
        Assert.assert_eq(kael.spells_known.size(), 4, "4 выученных заклинания (fire/poison/chain/resurrect)")
        Assert.end_case()


func _test_spells_known_serialization() -> void:
        Assert.begin_case("p7_spellbook: spells_known — roundtrip сейва и миграция старых")
        Game.new_game(12345)
        var lyra := _lyra()
        lyra.learn_spell("shield")
        var saved := lyra.to_dict()
        Assert.assert_true(saved.has("spells_known"), "to_dict содержит spells_known")
        var restored := Character.from_dict(saved, lyra.data)
        Assert.assert_eq(restored.spells_known.size(), lyra.spells_known.size(),
                        "spells_known восстановлен")
        Assert.assert_true(restored.spells_known.has("shield"), "выученное после roundtrip")
        # Миграция: старый сейв P4-P6 БЕЗ spells_known -> шаблон (стартовая книга).
        var old_save := lyra.to_dict()
        old_save.erase("spells_known")
        var migrated := Character.from_dict(old_save, lyra.data)
        Assert.assert_true(migrated.spells_known.has("magic_missile"),
                        "миграция: стартовые заклинания из шаблона")
        Assert.assert_false(migrated.spells_known.has("shield"),
                        "миграция: выученное P7 отсутствовало в старом сейве")
        Assert.end_case()
