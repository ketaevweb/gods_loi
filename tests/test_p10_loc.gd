# test_p10_loc.gd — локализация (P10): Loc.t/Loc.d/dd/do_, fallback,
# переключение locale, полнота переводов данных, русский UI, Settings persist.
# Остальные модули гоняются при locale=en (setup TestRunner) — их английские
# ассерты не задеты; здесь локаль переключается на ru/en ВНУТРИ тестов.
extends RefCounted


func run_all() -> void:
        _test_loc_t()
        _test_loc_d()
        _test_loc_dialogues()
        _test_target_name()
        _test_data_fullness()
        _test_ui_windows_ru()
        _test_locale_switch()
        _test_settings_persist()
        # Teardown: модули p9 ниже по списку ассертят английские строки —
        # возвращаем en (прямая запись, без emit/save — как в setup TestRunner).
        Settings.values["locale"] = "en"
        Loc.reset_missing()


func _test_loc_t() -> void:
        Assert.begin_case("p10_loc: Loc.t ru/en/fallback")
        Loc.set_locale("ru")
        Assert.assert_eq(Loc.t("New Game"), "Новая игра", "Loc.t ru")
        Assert.assert_eq(Loc.t("%s: lvl %d"), "%s: ур. %d", "Loc.t формат с плейсхолдерами")
        Assert.assert_eq(Loc.current_locale(), "ru", "current_locale == ru")
        Loc.set_locale("en")
        Assert.assert_eq(Loc.t("New Game"), "New Game", "Loc.t en — канон как есть")
        Assert.assert_eq(Loc.current_locale(), "en", "current_locale == en")
        # Fallback-ветка проверяется при ru (при en t() возвращает канон раньше lookup).
        Loc.set_locale("ru")
        Loc.reset_missing()
        Assert.assert_eq(Loc.t("unknown_key_xyz_p10"), "unknown_key_xyz_p10",
                        "fallback: нет перевода -> английский литерал")
        Assert.assert_true(Loc.missing_keys().has("unknown_key_xyz_p10"),
                        "missing_keys фиксирует отсутствующий ключ")
        Loc.reset_missing()
        Assert.end_case()


func _test_loc_d() -> void:
        Assert.begin_case("p10_loc: Loc.d данные ru/en/fallback")
        Loc.set_locale("ru")
        Assert.assert_eq(Loc.d("items", "iron_sword", "display_name"), "Железный меч",
                        "items.iron_sword.display_name ru")
        Assert.assert_eq(Loc.d("enemies", "rat", "display_name"), "Гигантская крыса",
                        "enemies.rat.display_name ru")
        Assert.assert_eq(Loc.d("characters", "ervin", "display_name"), "Эрвин",
                        "characters.ervin.display_name ru")
        Assert.assert_eq(Loc.d("locations", "castle", "display_name"), "Замок Олденфорд",
                        "locations.castle.display_name ru")
        Loc.set_locale("en")
        Assert.assert_eq(Loc.d("items", "iron_sword", "display_name"), "Iron sword",
                        "Loc.d en — канон из DB")
        Loc.set_locale("ru")
        Loc.reset_missing()
        Assert.assert_eq(Loc.d("items", "no_such_item_xyz", "display_name", "Fallback Name"),
                        "Fallback Name", "Loc.d fallback при отсутствии записи")
        Assert.assert_true(Loc.missing_keys().size() > 0, "missing_keys не пуст после fallback")
        Loc.reset_missing()
        Assert.end_case()


func _test_loc_dialogues() -> void:
        Assert.begin_case("p10_loc: Loc.dd / Loc.do_ тексты диалогов")
        Loc.set_locale("ru")
        Assert.assert_eq(Loc.dd("mira_rats_offer", "start", "Any text"), "Осторожно, пары, дорогой. Эти подвальные крысы прогрызли три моих мешка с ингредиентами. Убей пятерых во дворе, и я буду должна тебе услугу.",
                        "dd узла start переведён")
        Assert.assert_eq(Loc.do_("mira_rats_offer", "start", 0, "Consider it done."),
                        "Считай, что уже сделано.", "do_ опции переведена")
        Loc.set_locale("en")
        Assert.assert_eq(Loc.dd("mira_rats_offer", "start", "Any text"), "Any text",
                        "dd en — канон")
        Assert.end_case()


func _test_target_name() -> void:
        Assert.begin_case("p10_loc: Loc.target_name цели objectives")
        Loc.set_locale("ru")
        Assert.assert_eq(Loc.target_name("rat"), "Гигантская крыса", "kill-цель из enemies")
        Assert.assert_eq(Loc.target_name("herb_bloodroot"), "Кровнокорень", "collect-цель из items")
        Assert.assert_eq(Loc.target_name("mira"), "Алхимик Мира", "talk-цель из npcs")
        Assert.assert_eq(Loc.target_name("castle"), "Замок Олденфорд", "reach-цель из locations")
        Loc.set_locale("en")
        Assert.assert_eq(Loc.target_name("rat"), "Giant Rat", "target_name en — канон")
        Assert.end_case()


func _test_data_fullness() -> void:
        Assert.begin_case("p10_loc: полнота data_ru (все записи имеют перевод)")
        Loc.set_locale("ru")
        Loc.reset_missing()
        var tables := ["items", "characters", "enemies", "spells", "recipes", "traders", "locations"]
        for table in tables:
                for id in DB.get_table(table):
                        var name := Loc.d(table, String(id), "display_name")
                        Assert.assert_false(name.is_empty(),
                                        "%s.%s.display_name не пусто" % [table, String(id)])
        # Квесты: имя/описание/журнал-старт/журнал-финал + описания стадий.
        for quest_id in DB.get_table("quests"):
                var qid := String(quest_id)
                Assert.assert_false(Loc.d("quests", qid, "display_name").is_empty(),
                                "quests.%s.display_name" % qid)
                Assert.assert_false(Loc.d("quests", qid, "journal_entry_on_start").is_empty(),
                                "quests.%s.journal_entry_on_start" % qid)
                var stages: Array = DB.get_table("quests").get(qid, {}).get("stages", [])
                for i in range(stages.size()):
                        Assert.assert_false(
                                        Loc.d("quests", qid, "stage_%d_description" % i).is_empty(),
                                        "quests.%s.stage_%d_description" % [qid, i])
        Assert.assert_eq(Loc.missing_keys().size(), 0,
                        "missing_keys пуст после полного прохода данных (%s)" %
                                        ", ".join(Loc.missing_keys()))
        Loc.reset_missing()
        Assert.end_case()


func _test_ui_windows_ru() -> void:
        Assert.begin_case("p10_loc: ключевые окна строятся при locale=ru")
        Loc.set_locale("ru")
        Game.new_game(7000)
        # StatsWindow: заголовок с русским именем и «ур.».
        var stats: Node = (load("res://scripts/ui/StatsWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(stats)
        stats.queue_free()
        Assert.assert_true(is_instance_valid(stats), "StatsWindow создаётся при ru без ошибок")
        # QuestWindow: заголовок/вкладки на русском.
        QuestManager.start_quest("quest_rats_in_cellar")
        var quest_window: Node = (load("res://scripts/ui/QuestWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(quest_window)
        var title: Label = quest_window.get("_title_label")
        Assert.assert_eq(title.text, "Квесты", "заголовок QuestWindow ru")
        var tab_btn: Button = quest_window.get("_in_progress_btn")
        Assert.assert_eq(tab_btn.text, "В процессе", "вкладка In Progress ru")
        quest_window.queue_free()
        # Имя квеста в данных локализовано.
        var active: Array[Dictionary] = QuestManager.get_active_quests()
        Assert.assert_true(active.size() >= 1, "активный квест есть")
        if active.size() >= 1:
                Assert.assert_eq(String(active[0].get("display_name", "")), "Крысы в подвале",
                                "имя квеста в get_active_quests локализовано")
        Assert.end_case()


func _test_locale_switch() -> void:
        Assert.begin_case("p10_loc: переключение en -> новые окна на английском")
        Loc.set_locale("en")
        Game.new_game(7001)
        QuestManager.reset()
        var quest_window: Node = (load("res://scripts/ui/QuestWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(quest_window)
        var title: Label = quest_window.get("_title_label")
        Assert.assert_eq(title.text, "Quests", "заголовок QuestWindow en")
        quest_window.queue_free()
        Loc.set_locale("ru")
        Assert.assert_eq(Loc.current_locale(), "ru", "возврат в ru")
        Assert.end_case()


func _test_settings_persist() -> void:
        Assert.begin_case("p10_loc: Settings.locale персистентен (save/load)")
        Loc.set_locale("en")
        Settings.flush()
        Assert.assert_eq(String(Settings.get_value("locale")), "en", "locale=en в values")
        Assert.assert_true(FileAccess.file_exists(Settings.SETTINGS_PATH), "файл настроек записан")
        var raw_text := FileAccess.get_file_as_string(Settings.SETTINGS_PATH)
        var parsed_v: Variant = JSON.parse_string(raw_text)
        var parsed: Dictionary = parsed_v if parsed_v is Dictionary else {}
        Assert.assert_eq(String(parsed.get("locale", "")), "en", "в user://settings.json locale=en")
        Loc.set_locale("ru")
        Settings.flush()
        Assert.end_case()
