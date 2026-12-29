# test_p9_polish.gd — полировка (P9): журнал в игровом времени, F1-действие,
# знак богов/портрет в меню, интро-экраны, тест p8_journal совместимость.
extends RefCounted


func run_all() -> void:
        _test_journal_game_time()
        _test_help_action_and_window()
        _test_menu_and_intro()


func _test_journal_game_time() -> void:
        Assert.begin_case("p9_polish: журнал — игровое время «Day N, HH:MM»")
        Game.new_game(9200)
        var stamp: String = QuestManager.game_timestamp()
        Assert.assert_true(stamp.begins_with("Day 1, 06:"), "формат «Day N, HH:MM»: %s" % stamp)
        Game.advance_time(60 * 13)  # 06:00 -> 19:00
        var stamp2: String = QuestManager.game_timestamp()
        Assert.assert_true(stamp2.begins_with("Day 1, 19:"), "время продвинулось: %s" % stamp2)
        # Точное значение для фикстуры/скриншота: seed 9200, +19 минут = 06:19.
        Game.new_game(9201)
        Game.advance_time(19)
        Assert.assert_eq(QuestManager.game_timestamp(), "Day 1, 06:19",
                        "timestamp ровно «Day 1, 06:19»")
        Assert.end_case()


func _test_help_action_and_window() -> void:
        Assert.begin_case("p9_polish: F1 (help) зарегистрирован, HelpWindow открывается и закрывается")
        Assert.assert_true(InputMap.has_action("help"), "действие help в InputMap")
        Game.new_game(9202)
        var help: Node = (load("res://scripts/ui/HelpWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(help)
        ModalStack.push(help)
        Assert.assert_true(ModalStack.top() == help, "окно в стеке")
        help.close()
        Assert.assert_true(ModalStack.top() != help, "close() снял окно со стека")
        Assert.end_case()


func _test_menu_and_intro() -> void:
        Assert.begin_case("p9_polish: MainMenu — знак богов, портрет Вивьен; интро — 3 экрана")
        var menu: Node = (load("res://scripts/ui/MainMenu.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(menu)
        var found_sign := false
        var found_label := false
        for child in menu.get_children():
                if child.get_script() != null and String(child.get_script().resource_path).ends_with("GodsSign.gd"):
                        found_sign = true
        for child in menu.get_children():
                if child is PanelContainer:
                        for sub in child.get_children():
                                if sub is VBoxContainer and sub.get_child_count() > 0:
                                        found_label = true
        Assert.assert_true(found_sign, "знак богов в дереве меню")
        Assert.assert_true(found_label, "портрет Вивьен (плейсхолдер) в дереве")
        menu.queue_free()
        # Интро: 3 экрана, Next до «Begin», finished по последнему.
        Game.new_game(9203)
        var intro: Node = (load("res://scripts/ui/IntroOverlay.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(intro)
        var finished := [false]
        intro.connect("intro_finished", func() -> void: finished[0] = true)
        var next_btn: Button = intro.get("_next_btn")
        Assert.assert_eq(next_btn.text, "Next", "первая кнопка Next (en)")
        intro._show_screen(1)
        Assert.assert_eq(next_btn.text, "Next", "на втором экране Next")
        intro._show_screen(2)
        Assert.assert_eq(next_btn.text, "Begin", "последняя кнопка Begin")
        intro.finish()
        Assert.assert_true(finished[0], "finished по последнему экрану")
        intro.queue_free()
        Assert.end_case()
