# test_fixtures.gd — golden saves (P4.6, блок 4).
# Фикстуры res://tests/fixtures/*.json в формате save_slot; load через
# FixtureTool.load_fixture (Game.deserialize без FileAccess на user://).
# ВНИМАНИЕ на warning'и в логе прогона: fixture_old_p1_save даёт ОЖИДАЕМЫЕ
# warning'и миграции — 1 на игру (rng_state отсутствует) + 1 на персонажа
# (inventory/equipment/статы) = 5 строк на прогонах этого модуля.
extends RefCounted


func run_all() -> void:
        _test_all_fixtures_load()
        _test_ervin_14_numbers()
        _test_mid_inventory_weight()
        _test_fixture_p4_complete()
        _test_old_p1_save_migrates()
        _test_regenerate_fixtures_deterministic()


func _test_all_fixtures_load() -> void:
        Assert.begin_case("fixtures: все 5 фикстур грузятся без падения")
        # Bootstrap: если файлов нет (первый прогон в новом клоне) — каноническая
        # генерация на диск; в репозитории они коммитятся и дальше только читаются.
        for name in FixtureTool.NAMES:
                if not FileAccess.file_exists(FixtureTool.fixture_path(name)):
                        print("[INFO] фикстуры отсутствуют — FixtureTool.generate_all() bootstrap")
                        FixtureTool.generate_all()
                        break
        for name in FixtureTool.NAMES:
                var ok := FixtureTool.load_fixture(name)
                Assert.assert_true(ok, "фикстура %s загружена" % name)
                Assert.assert_eq(Game.party.size(), 4, "партия из 4 героев после %s" % name)
        Assert.end_case()


func _test_ervin_14_numbers() -> void:
        Assert.begin_case("fixtures: Ervin lvl 14 — цифры мануала (±10%)")
        Assert.assert_true(FixtureTool.load_fixture("fixture_ervin_14"), "фикстура загружена")
        var ervin := _find_character("ervin")
        Assert.assert_not_null(ervin, "Ervin в партии")
        if ervin == null:
                Assert.end_case()
                return
        Assert.assert_eq(ervin.hero_level, 14, "hero_level == 14")
        Assert.assert_eq(ervin.str, 30, "str 30")
        Assert.assert_eq(ervin.dex, 10, "dex 10")
        Assert.assert_eq(ervin.int_stat, 18, "int 18")
        Assert.assert_eq(ervin.vit, 45, "vit 45")
        Assert.assert_eq(ervin.luck, 21, "luck 21")
        Assert.assert_approx(ervin.get_melee_power(), 256.0, 25.6, "melee 256 ±10%")
        Assert.assert_approx(ervin.get_defence("pierce"), 298.0, 29.8, "pierce 298 ±10%")
        Assert.assert_approx(ervin.get_crit_chance(), 0.151, 0.02, "crit ~15.1%")
        Assert.assert_eq(ervin.get_walk_speed_units(), 68, "walk 68 units")
        Assert.assert_eq(String(ervin.job_mage.get("rank", "")), "Apprentice", "mage rank Apprentice")
        Assert.assert_eq(String(ervin.job_fighter.get("rank", "")), "Adept", "fighter rank Adept")
        Assert.assert_approx(ervin.food, 65.0, 0.01, "food 65 (стр. 9)")
        Assert.assert_approx(ervin.water, 88.0, 0.01, "water 88 (стр. 9)")
        Assert.end_case()


func _test_mid_inventory_weight() -> void:
        Assert.begin_case("fixtures: mid_inventory — Load в диапазоне 25–28 kg")
        Assert.assert_true(FixtureTool.load_fixture("fixture_mid_inventory"), "фикстура загружена")
        var ch := _find_character("ervin")
        Assert.assert_not_null(ch, "Ervin в партии")
        if ch == null:
                Assert.end_case()
                return
        var load := ch.get_total_load()
        Assert.assert_true(load >= 25.0 and load <= 28.0, "Load %.1f kg в [25; 28]" % load)
        Assert.assert_true(load < ch.get_weight_limit(),
                        "Load %.1f < лимит %.1f (weight-гейт открыт)" % [load, ch.get_weight_limit()])
        Assert.end_case()


func _test_fixture_p4_complete() -> void:
        Assert.begin_case("fixtures: p4_complete — все типы предметов, артефакты надеты")
        Assert.assert_true(FixtureTool.load_fixture("fixture_p4_complete"), "фикстура загружена")
        var ch := _find_character("ervin")
        Assert.assert_not_null(ch, "Ervin в партии")
        if ch == null:
                Assert.end_case()
                return
        var types := {}
        for stack in ch.inventory.get_all_stacks():
                var item := DB.get_item_data(String(stack.get("item_id", "")))
                if item != null:
                        types[item.item_type] = true
        for expected_type in ["weapon", "armor", "potion", "food", "ingredient"]:
                Assert.assert_true(types.has(expected_type), "в сумке есть тип '%s'" % expected_type)
        Assert.assert_false(ch.equipment.get_equipped("weapon").is_empty(), "оружие надето")
        Assert.assert_eq(ch.equipment.get_equipped("artifact1"), "ring_of_strength", "артефакт1 надет")
        Assert.assert_eq(ch.equipment.get_equipped("artifact2"), "amulet_of_focus", "артефакт2 надет")
        Assert.assert_true(ch.hero_level == 14, "уровень 14 перенесён")
        Assert.end_case()


func _test_old_p1_save_migrates() -> void:
        Assert.begin_case("fixtures: старый P1-сейв мигрирует без падения")
        Assert.assert_true(FixtureTool.load_fixture("fixture_old_p1_save"), "фикстура загружена")
        Assert.assert_eq(Game.party.size(), 4, "партия пересобрана из id")
        for ch in Game.party:
                Assert.assert_true(ch.hero_level >= 1, "%s: уровень >= 1" % ch.data.id)
                Assert.assert_true(ch.max_hp > 0, "%s: статы пересчитаны" % ch.data.id)
                Assert.assert_eq(ch.inventory.count_item("bread"), 0,
                                "%s: сумка пуста (дефолт миграции)" % ch.data.id)
                Assert.assert_false(ch.equipment.get_equipped("weapon").is_empty(),
                                "%s: стартовое снаряжение" % ch.data.id)
        # Warning-строки: 1 на игру (rng) + 1 на персонажа (поля) — ручная проверка
        # вывода прогона (push_warning не перехватывается тестом; см. TESTING.md).
        Assert.end_case()


func _test_regenerate_fixtures_deterministic() -> void:
        Assert.begin_case("fixtures: generate_all() дважды — идентично (кроме timestamp); дисковые файлы совпадают")
        # Дисковое состояние (коммит) нормализуем: timestamp заменяем на плейсхолдер.
        var committed := _read_fixtures_normalized()
        # Две in-memory генерации (не мутируют файлы) — детерминизм генератора.
        var run1 := _normalized_builtin(FixtureTool.generate_all(false))
        var run2 := _normalized_builtin(FixtureTool.generate_all(false))
        Assert.assert_eq(run1.size(), FixtureTool.NAMES.size(), "генератор вернул все 5 фикстур")
        for name in run1.keys():
                Assert.assert_true(String(run2.get(name, "")) == String(run1[name]),
                                "%s: две генерации идентичны (timestamp исключён)" % name)
                Assert.assert_true(String(committed.get(name, "<missing>")) == String(run1[name]),
                                "%s: коммит == перегенерации (файлы не разошлись с генератором)" % name)
        Assert.assert_false(committed.has("<missing>"), "ни одна фикстура не отсутствует на диске")
        # Финальная проверка ключевой цифры после перегенерации (дисковая версия).
        Assert.assert_true(FixtureTool.load_fixture("fixture_ervin_14"), "фикстура живая после проверок")
        var ervin := _find_character("ervin")
        if ervin != null:
                Assert.assert_approx(ervin.get_melee_power(), 256.0, 25.6, "melee 256 после перегенерации")
        Assert.end_case()


## Все фикстуры КАК ОНИ НА ДИСКЕ, нормализованные на уровне ТЕКСТА:
## "timestamp": "..." -> "timestamp": "<ts>". Сравнение текстовое, потому что
## JSON.parse_string превращает все числа в float (int 100 -> 100.0) — повторный
## stringify разошёлся бы с in-memory генерацией (поймано первым прогоном P4.6).
func _read_fixtures_normalized() -> Dictionary:
        var result := {}
        for name in FixtureTool.NAMES:
                var path := FixtureTool.fixture_path(name)
                if not FileAccess.file_exists(path):
                        result[name] = "<missing>"
                        continue
                result[name] = _normalize_timestamp(FileAccess.get_file_as_string(path))
        return result


## In-memory генерация (generate_all(false)) в тот же текстовый формат сравнения.
func _normalized_builtin(built: Array) -> Dictionary:
        var result := {}
        for entry in built:
                if entry is Dictionary:
                        var text := JSON.stringify(entry.get("data", {}), "\t")
                        result[String(entry.get("name", ""))] = _normalize_timestamp(text)
        return result


func _normalize_timestamp(text: String) -> String:
        var regex := RegEx.new()
        regex.compile("\"timestamp\":\\s*\"[^\"]*\"")
        return regex.sub(text, "\"timestamp\": \"<ts>\"", true)


func _find_character(id: String) -> Character:
        for ch in Game.party:
                if ch.data.id == id:
                        return ch
        return null
