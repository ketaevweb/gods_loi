# test_p8_journal.gd — журнал (P8 BLOCK 4): world_flags["journal"], типы,
# автозаписи (квест/диалог/level up/смена дня), JournalWindow фильтр.
extends RefCounted


func run_all() -> void:
        _test_journal_storage()
        _test_auto_entries()
        _test_journal_window()


func _test_journal_storage() -> void:
        Assert.begin_case("p8_journal: journal_add в world_flags, типы/структура записей")
        Game.new_game(600)
        var before: int = QuestManager.journal_entries().size()
        QuestManager.journal_add("Note one.", "note")
        QuestManager.journal_add("Note two.", "dialogue")
        var entries: Array = QuestManager.journal_entries()
        Assert.assert_eq(entries.size(), before + 2, "+2 записи")
        Assert.assert_true(Game.world_flags.has("journal"), "хранилище world_flags['journal']")
        var last: Dictionary = entries.back()
        Assert.assert_true(last.has("timestamp") and last.has("text") and last.has("type"),
                        "запись {timestamp, text, type}")
        Assert.assert_eq(String(last.get("type", "")), "dialogue", "тип записан")
        Assert.assert_true(String(last.get("timestamp", "")).contains(":"),
                        "timestamp формата времени")
        QuestManager.journal_add("", "note")  # пустая строка игнорируется
        Assert.assert_eq(QuestManager.journal_entries().size(), entries.size(),
                        "пустой текст не пишет запись")
        Assert.end_case()


func _test_auto_entries() -> void:
        Assert.begin_case("p8_journal: автозаписи — квест, level up, смена дня")
        Game.new_game(601)
        var before: int = QuestManager.journal_entries().size()
        QuestManager.start_quest("quest_rats_in_cellar")          # quest-запись
        QuestManager.on_enemy_killed("rat")
        QuestManager.on_enemy_killed("rat")
        QuestManager.on_enemy_killed("rat")
        QuestManager.on_enemy_killed("rat")
        QuestManager.on_enemy_killed("rat")                        # стадия — journal
        QuestManager.on_npc_talked("mira")                         # завершение — journal
        Events.level_up.emit("ervin", 2)                           # event-запись
        Game.advance_time(60 * 25)                                 # смена дня — event-запись
        var entries: Array = QuestManager.journal_entries()
        Assert.assert_true(entries.size() >= before + 4,
                        "минимум 4 автозаписи (start/stage/complete/levelup/day)")
        var texts := []
        for entry in entries:
                texts.append(String(entry.get("text", "")))
        # P10: в журнале level-up пишется ОТОБРАЖАЕМОЕ имя героя (локализованное):
        # "Level up: Ervin reached level 2." вместо id. Канон en — "Ervin".
        Assert.assert_true(texts.has("Level up: Ervin reached level 2."),
                        "level up записан")
        Assert.assert_true(texts.has("Day 2 begins."), "смена дня записана")
        Assert.assert_true(texts.any(func(t) -> bool: return t.contains("The storage is quiet now.")),
                        "journal стадии квеста")
        # Типы: старт квеста — quest; level up — event.
        var level_entry: Dictionary = {}
        for entry in entries:
                if String(entry.get("text", "")).contains("Level up"):
                        level_entry = entry
        Assert.assert_eq(String(level_entry.get("type", "")), "event", "level up — тип event")
        Assert.end_case()


func _test_journal_window() -> void:
        Assert.begin_case("p8_journal: JournalWindow — фильтры и счётчик записей")
        Game.new_game(602)
        QuestManager.journal_add("A dialogue line.", "dialogue")
        QuestManager.journal_add("A quest line.", "quest")
        QuestManager.journal_add("An event line.", "event")
        var window := JournalWindow.new()
        Engine.get_main_loop().root.add_child(window)
        await _frames(2)
        Assert.assert_eq(String(window._result_label.text), "3 of 3 entries.",
                        "фильтр all: 3 из 3")
        window._on_filter_pressed("dialogue")
        Assert.assert_eq(String(window._result_label.text), "1 of 3 entries.",
                        "фильтр dialogue: 1 из 3")
        window._on_filter_pressed("quest")
        Assert.assert_eq(String(window._result_label.text), "1 of 3 entries.",
                        "фильтр quest: 1 из 3")
        window._on_filter_pressed("event")
        Assert.assert_eq(String(window._result_label.text), "1 of 3 entries.",
                        "фильтр event: 1 из 3")
        window.close()
        await _frames(1)
        Assert.end_case()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame
