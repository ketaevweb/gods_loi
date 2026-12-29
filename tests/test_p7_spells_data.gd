# test_p7_spells_data.gd — данные заклинаний P7 (промпт 5.1):
# spells.json 12 записей (школы/эффекты/цели/ранги/цены), SpellData.from_dict
# roundtrip, rank_sufficient, стартовые книги героев, learnable-набор.
extends RefCounted

const VALID_SCHOOLS: Array[String] = ["fire", "ice", "poison", "death", "holy", "arcane"]
const VALID_EFFECTS: Array[String] = ["damage", "heal", "buff", "debuff", "utility"]
const VALID_TARGETS: Array[String] = ["single", "self", "all_allies", "all_enemies", "fallen_ally"]
const VALID_RANKS: Array[String] = ["", "Apprentice", "Adept", "Expert", "Master"]

const EXPECTED_IDS: Array[String] = [
        "death_bolt", "fire_bolt", "ice_shard", "heal", "magic_missile",
        "poison_cloud", "curse", "bless", "shield", "chain_lightning",
        "greater_heal", "resurrection",
]


func run_all() -> void:
        _test_spells_table()
        _test_spell_data_wrapper()
        _test_rank_sufficient()
        _test_starter_books()
        _test_learnable_set()


func _test_spells_table() -> void:
        Assert.begin_case("p7_spells: spells.json — 12 записей, поля валидны")
        var spells := DB.get_table("spells")
        Assert.assert_eq(spells.size(), 12, "записей в spells.json")
        for id in EXPECTED_IDS:
                Assert.assert_true(spells.has(id), "заклинание '%s' в таблице" % id)
        for id in spells:
                var s: Dictionary = spells[id]
                Assert.assert_true(VALID_SCHOOLS.has(String(s.get("school", ""))),
                                "%s: школа валидна" % id)
                Assert.assert_true(VALID_EFFECTS.has(String(s.get("effect_type", ""))),
                                "%s: effect_type валиден" % id)
                Assert.assert_true(VALID_TARGETS.has(String(s.get("target", ""))),
                                "%s: target валиден" % id)
                Assert.assert_true(VALID_RANKS.has(String(s.get("min_mage_rank", ""))),
                                "%s: min_mage_rank валиден" % id)
                Assert.assert_true(int(s.get("mana_cost", -1)) >= 0, "%s: mana_cost >= 0" % id)
                Assert.assert_true(int(s.get("power", -1)) >= 0, "%s: power >= 0" % id)
                if bool(s.get("is_learnable", false)):
                        Assert.assert_true(int(s.get("learn_price", 0)) > 0,
                                        "%s: learnable — learn_price > 0" % id)
        # Калибровка из промпта P7: ключевые значения сохранены.
        Assert.assert_eq(int(spells["fire_bolt"]["mana_cost"]), 6, "fire_bolt mana 6")
        Assert.assert_eq(int(spells["fire_bolt"]["power"]), 25, "fire_bolt power 25")
        Assert.assert_eq(int(spells["heal"]["mana_cost"]), 10, "heal mana 10")
        Assert.assert_eq(int(spells["resurrection"]["mana_cost"]), 40, "resurrection mana 40")
        Assert.assert_false(bool(spells["death_bolt"]["is_learnable"]),
                        "death_bolt не learnable (вражеское)")
        Assert.assert_eq(String(spells["poison_cloud"]["target"]), "all_enemies",
                        "poison_cloud — all_enemies")
        Assert.assert_eq(String(spells["bless"]["target"]), "all_allies", "bless — all_allies")
        Assert.end_case()


func _test_spell_data_wrapper() -> void:
        Assert.begin_case("p7_spells: SpellData.from_dict/to_dict roundtrip")
        var raw := DB.get_spell("bless")
        Assert.assert_false(raw.is_empty(), "bless в DB")
        var spell := SpellData.from_dict(raw)
        Assert.assert_not_null(spell, "SpellData построен")
        if spell != null:
                Assert.assert_eq(spell.id, "bless", "id")
                Assert.assert_eq(spell.school, "holy", "school")
                Assert.assert_eq(spell.effect_type, "buff", "effect_type")
                Assert.assert_eq(spell.target_type, "all_allies", "target_type")
                Assert.assert_eq(spell.min_mage_rank, "Adept", "min_mage_rank")
                Assert.assert_true(spell.is_learnable, "is_learnable")
                Assert.assert_eq(spell.learn_price, 200, "learn_price")
                Assert.assert_eq(int(spell.extra.get("duration", 0)), 3, "extra.duration 3")
                var roundtrip := SpellData.from_dict(spell.to_dict())
                Assert.assert_eq(roundtrip.id, spell.id, "roundtrip id")
                Assert.assert_eq(roundtrip.effect_type, spell.effect_type, "roundtrip effect")
                Assert.assert_eq(roundtrip.target_type, spell.target_type, "roundtrip target")
                Assert.assert_false(SpellData.from_id("no_such_spell") != null,
                                "from_id неизвестного -> null")
        var fire := SpellData.from_id("fire_bolt")
        Assert.assert_not_null(fire, "fire_bolt обёртка")
        if fire != null:
                Assert.assert_eq(fire.status.get("name", ""), "burning", "fire_bolt статус burning")
        var res := SpellData.from_id("resurrection")
        if res != null:
                Assert.assert_eq(res.effect_text(), "revive fallen ally (50% HP)",
                                "effect_text resurrection")
        Assert.end_case()


func _test_rank_sufficient() -> void:
        Assert.begin_case("p7_spells: SpellData.rank_sufficient — лестница рангов")
        Assert.assert_true(SpellData.rank_sufficient("Apprentice", ""), "пустое требование — всегда")
        Assert.assert_true(SpellData.rank_sufficient("Apprentice", "Apprentice"), "Apprentice == Apprentice")
        Assert.assert_false(SpellData.rank_sufficient("Apprentice", "Adept"), "Apprentice < Adept")
        Assert.assert_true(SpellData.rank_sufficient("Adept", "Apprentice"), "Adept >= Apprentice")
        Assert.assert_true(SpellData.rank_sufficient("Master", "Expert"), "Master >= Expert")
        Assert.assert_false(SpellData.rank_sufficient("Expert", "Master"), "Expert < Master")
        Assert.assert_true(SpellData.rank_sufficient("неизвестный", "Apprentice"),
                        "неизвестный ранг героя трактуется как Apprentice")
        Assert.end_case()


func _test_starter_books() -> void:
        Assert.begin_case("p7_spells: стартовые книги героев (решение P7)")
        var chars := DB.get_table("characters")
        var lyra: Dictionary = chars["lyra"]
        var lyra_spells: Array = lyra.get("spells_known", [])
        Assert.assert_true(lyra_spells.has("magic_missile"), "lyra: magic_missile starter")
        Assert.assert_true(lyra_spells.has("fire_bolt"), "lyra: fire_bolt")
        Assert.assert_true(lyra_spells.has("ice_shard"), "lyra: ice_shard")
        Assert.assert_true(lyra_spells.has("heal"), "lyra: heal")
        var vivien_spells: Array = chars["vivien"].get("spells_known", [])
        Assert.assert_true(vivien_spells.has("magic_missile"), "vivien: magic_missile")
        Assert.assert_eq(vivien_spells.size(), 1, "vivien: только magic_missile")
        Assert.assert_true((chars["ervin"].get("spells_known", []) as Array).is_empty(),
                        "ervin: без стартовой магии (учится у Orlof)")
        Assert.assert_true((chars["kael"].get("spells_known", []) as Array).is_empty(),
                        "kael: без стартовой магии")
        Assert.end_case()


func _test_learnable_set() -> void:
        Assert.begin_case("p7_spells: learnable-набор и цены (диапазон промпта 1.5)")
        var spells := DB.get_table("spells")
        var learnable := 0
        for id in spells:
                var s: Dictionary = spells[id]
                if bool(s.get("is_learnable", false)):
                        learnable += 1
                        var price := int(s.get("learn_price", 0))
                        Assert.assert_true(price >= 60 and price <= 300,
                                        "%s: learn_price %d в [60..300]" % [id, price])
        Assert.assert_eq(learnable, 11, "11 learnable (все, кроме death_bolt)")
        Assert.assert_eq(String(spells["chain_lightning"]["min_mage_rank"]), "Expert",
                        "chain_lightning — Expert")
        Assert.assert_eq(String(spells["resurrection"]["min_mage_rank"]), "Master",
                        "resurrection — Master")
        Assert.assert_eq(String(spells["magic_missile"]["min_mage_rank"]), "Apprentice",
                        "magic_missile — Apprentice")
        Assert.end_case()
