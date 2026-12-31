# test_p13_block0.gd — P13 BLOCK 0: микрофиксы P12.
# 0.1 Карточки перков не обрезаются (скриншоты 70/71: 4 из 6 карточек читались
#     не полностью): все 20 перков x EN+RU — описание <= 3 строк при ширине
#     карточки (card_desc_lines), высота содержимого (card_min_height) <= 120;
#     реальное окно LevelUpWindow: размер карточки >= метрике содержимого,
#     combined_minimum_size <= size после layout.
# 0.2 CareerWindow: решение «колонки per-job_defs» сохранено (P13) — у КАЖДОГО
#     героя >= 2 профессий (Vivien/Ervin — Mage+Fighter, Kael/Lyra — +Archer),
#     «пустоватой 1-колоночной» верстки не существует (PROGRESSION.md §4).
extends RefCounted

const CARD_HEIGHT_CAP: float = 120.0   # дизайнерский потолок высоты карточки


func run_all() -> void:
        await _frames(2)
        _test_perk_cards_metric_all_locales()
        await _test_levelup_window_cards_layout()
        _test_career_columns_decision()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


## Блок 0.1а: статическая метрика — все 20 перков, EN (канон DB) + RU (data_ru.json).
func _test_perk_cards_metric_all_locales() -> void:
        Assert.begin_case("p13_block0: карточки перков — 20 перков x EN/RU <= 3 строк, высота <= cap")
        var scr: GDScript = load("res://scripts/ui/LevelUpWindow.gd")
        Assert.assert_true(scr != null and scr.can_instantiate(), "LevelUpWindow.gd компилируется")
        var perks: Dictionary = DB.get_table("perks")
        Assert.assert_eq(perks.size(), 20, "в perks.json 20 перков")
        var ru: Dictionary = _load_ru_data()
        var checked := 0
        for pid in perks:
                var perk: Dictionary = perks[pid]
                # EN: каноническое описание из items-канона (data/perks.json).
                var desc_en := String(perk.get("description", ""))
                # RU: локализованное описание из locale/data_ru.json (плоские ключи).
                var desc_ru := String(ru.get("perks.%s.description" % String(pid), ""))
                Assert.assert_false(desc_ru.is_empty(), "RU-описание есть: %s" % String(pid))
                for pair in [["en", desc_en], ["ru", desc_ru]]:
                        var lines: int = scr.card_desc_lines(pair[1])
                        Assert.assert_true(lines <= 3,
                                        "%s: %s описание %d строк (> 3) — сократить data" % [String(pid), pair[0], lines])
                        var height: float = scr.card_min_height(pair[1])
                        Assert.assert_true(height <= CARD_HEIGHT_CAP,
                                        "%s: %s высота карточки %.1f > %.1f" % [String(pid), pair[0], height, CARD_HEIGHT_CAP])
                        checked += 1
        Assert.assert_eq(checked, 40, "проверено 20 перков x 2 локали")
        Assert.end_case()


## Блок 0.1б: реальное окно — карточки построены по метрике, layout дал место.
func _test_levelup_window_cards_layout() -> void:
        Assert.begin_case("p13_block0: LevelUpWindow — карточки без обрезки (size >= содержимому)")
        Settings.values["level_up_mode"] = "manual"
        Game.new_game(13001)
        var ervin := Game.party[1]
        ervin.add_hero_xp(ervin.xp_to_next())
        Assert.assert_eq(ervin.hero_level, 2, "Ervin lvl 2 (пул перков min_level 2 непуст)")
        var win: Node = (load("res://scripts/ui/LevelUpWindow.gd") as GDScript).new()
        win.setup(ervin)
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(3)
        var offered: Array = win._offered_perks
        Assert.assert_true(offered.size() >= 1 and offered.size() <= 3,
                        "предложено 1..3 перка, получено %d" % offered.size())
        var scr: GDScript = load("res://scripts/ui/LevelUpWindow.gd")
        for pid in offered:
                var card: Button = win._perk_buttons[String(pid)]
                var desc := Loc.d("perks", String(pid), "description", "")
                var needed: float = scr.card_min_height(desc)
                Assert.assert_true(card.size.y >= needed - 0.5,
                                "%s: высота карточки %.1f >= содержимому %.1f" % [String(pid), card.size.y, needed])
                Assert.assert_true(card.get_combined_minimum_size().y <= card.size.y + 0.5,
                                "%s: combined_min %.1f <= size %.1f (layout дал место)" % [
                                        String(pid), card.get_combined_minimum_size().y, card.size.y])
                # Ширина: карточка получила заявленные 220 (ряд 3x220 влезает в панель).
                Assert.assert_true(card.size.x >= 220.0 - 0.5,
                                "%s: ширина карточки %.1f >= 220" % [String(pid), card.size.x])
                # Текст-лейблы реально в дереве и с autowrap (обрезки не будет).
                var name_l: Label = win._perk_name_labels[String(pid)]
                var desc_l: Label = win._perk_desc_labels[String(pid)]
                Assert.assert_true(is_instance_valid(name_l) and name_l.autowrap_mode != TextServer.AUTOWRAP_OFF,
                                "%s: имя с autowrap" % String(pid))
                Assert.assert_true(is_instance_valid(desc_l) and desc_l.autowrap_mode != TextServer.AUTOWRAP_OFF,
                                "%s: описание с autowrap" % String(pid))
        # Выбор перка: выбранная карточка — золотые лейблы, остальные — dim.
        var first: String = String(offered[0])
        win._on_perk_pressed(first)
        await _frames(1)
        var name_first: Label = win._perk_name_labels[first]
        Assert.assert_true(name_first != null and is_instance_valid(name_first),
                        "лейбл выбранного перка валиден")
        Assert.assert_true(ervin.perks.has(first), "перк применён к Character")
        win.close()
        await _frames(2)
        Settings.values["level_up_mode"] = "auto"
        Assert.end_case()


## Блок 0.2: решение CareerWindow — колонки per-job_defs у всех героев >= 2.
func _test_career_columns_decision() -> void:
        Assert.begin_case("p13_block0: CareerWindow — у каждого героя >= 2 профессий (нет 1-колоночных)")
        Game.new_game(13002)
        Assert.assert_eq(Game.party.size(), 4, "партия 4 героя")
        for ch in Game.party:
                Assert.assert_true(ch.data.job_defs.size() >= 2,
                                "%s: %d профессий (>= 2)" % [ch.data.id, ch.data.job_defs.size()])
        # Kael/Lyra: полная трёхколоночная верстка (скриншот 73_career_kael).
        var kael := Game.party[3]
        Assert.assert_eq(kael.data.id, "kael", "4-й герой — Kael")
        Assert.assert_eq(kael.data.job_defs.size(), 3, "Kael: 3 профессии (mage/fighter/archer)")
        Assert.end_case()


func _load_ru_data() -> Dictionary:
        # Статический get_file_as_string (как в Settings.load_settings) —
        # у FileAccess в 4.7.2 нет инстанс-метода get_as_string.
        var text := FileAccess.get_file_as_string("res://locale/data_ru.json")
        if text.is_empty():
                return {}
        var parsed: Variant = JSON.parse_string(text)
        if parsed is Dictionary:
                return parsed
        return {}
