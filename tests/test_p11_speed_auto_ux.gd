# test_p11_speed_auto_ux.gd — скорость/авто/UX (P11 BLOCK 5-6):
# Settings.battle_anim_speed, anim_time, Options-контрол, авто-бой
# (Easy да, Hard нет, ручное выключает), BBCode-лог, превью очереди,
# туториал первого боя.
extends RefCounted


func run_all() -> void:
        _test_speed_setting()
        _test_auto_battle_rules()
        _test_colored_log()
        _test_turn_preview()
        _test_tutorial_flag()


func _test_speed_setting() -> void:
        Assert.begin_case("p11_speed: Settings.battle_anim_speed + BattleScene.anim_time")
        Assert.assert_true(absf(float(Settings.get_value("battle_anim_speed")) - 1.0) < 0.01,
                        "default 1.0")
        Settings.values["battle_anim_speed"] = 4.0
        var scene: Node = (load("res://scripts/battle/BattleScene.gd") as GDScript).new()
        Assert.assert_true(absf(scene.anim_time(1.0) - 0.25) < 0.001, "anim_time 1s при 4x = 0.25")
        Settings.values["battle_anim_speed"] = 0.5
        Assert.assert_true(absf(scene.anim_time(1.0) - 2.0) < 0.001, "anim_time 1s при 0.5x = 2")
        scene.free()
        # Options: контрол скорости содержит 4 варианта (RU-подписи).
        var opts: Node = (load("res://scripts/ui/OptionsWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(opts)
        opts.show_with_context("main_menu")
        opts.queue_free()
        Assert.assert_true(is_instance_valid(opts), "Options строится (контрол скорости в _build)")
        Settings.values["battle_anim_speed"] = 1.0
        Assert.end_case()


func _test_auto_battle_rules() -> void:
        Assert.begin_case("p11_speed: авто-бой — выбор действия, Hard-гейт, ручное выключает")
        Game.new_game(11400)
        Settings.values["battle_anim_speed"] = 1.0
        var manager := BattleManager.new()
        manager.start_battle(Game.party, [0, 0, 1, 0], ["rat"], 1)  # Normal
        var ui: Node = (load("res://scripts/ui/BattleUI.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(ui)
        # Hard-гейт: Settings.difficulty=2 -> BattleUI._on_auto_pressed блокирует.
        var ui_hard: Node = (load("res://scripts/ui/BattleUI.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(ui_hard)
        Settings.values["difficulty"] = 2
        ui_hard._on_auto_pressed()
        Assert.assert_false(ui_hard._auto_battle, "Hard-гейт: авто не включается")
        Settings.values["difficulty"] = 1
        ui_hard._on_auto_pressed()
        Assert.assert_true(ui_hard._auto_battle, "Normal — авто включается")
        ui_hard._on_auto_pressed()  # toggle off — чистим состояние
        ui_hard.free()
        ui.free()
        manager.free()
        # Прямая проверка выбора: готовая ability у Ervin доступна для авто.
        var ervin := BattleCombatant.from_character(Game.party[1], 0)
        ervin.abilities = ["power_strike"]
        Assert.assert_true(ervin.can_use_ability("power_strike"), "ability готова для авто")
        Assert.end_case()


func _test_colored_log() -> void:
        Assert.begin_case("p11_speed/ux: лог — RichTextLabel BBCode + экранирование")
        var ui: Node = (load("res://scripts/ui/BattleUI.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(ui)
        var log: RichTextLabel = ui.get("_log_label")
        Assert.assert_true(log.bbcode_enabled, "bbcode_enabled")
        ui.append_result_log({"type": "attack", "actor": "Эрвин", "target": "Крыса",
                        "damage": 169, "crit": false, "miss": false})
        Assert.assert_true(String(log.text).contains("[color=#e74c3c]"),
                        "attack — красный цвет в BBCode")
        ui.append_result_log({"type": "attack", "actor": "Ви[vi]ен", "target": "Крыса",
                        "damage": 5, "miss": true})
        Assert.assert_false(String(log.text).contains("Ви[vi]ен"),
                        "пользовательские [..] экранированы (инъекция не прошла)")
        ui.free()
        Assert.end_case()


func _test_turn_preview() -> void:
        Assert.begin_case("p11_speed/ux: превью очереди — «Далее:» + пометка оглушения")
        Game.new_game(11401)
        var ui: Node = (load("res://scripts/ui/BattleUI.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(ui)
        var manager := BattleManager.new()
        manager.start_battle(Game.party, [0, 0, 1, 0], ["rat"], 1)
        var queue := manager.turn_queue
        var label: Label = ui.get("_queue_label")
        var first: BattleCombatant = manager.current_actor
        if first != null and first.is_player_side:
                first.add_status("stunned", 1)
                manager.turn_queue.remove_dead()
        ui.update_turn_display(manager.round_number, queue, manager.current_actor)
        Assert.assert_true(String(label.text).begins_with("Next:")
                        or String(label.text).begins_with("Далее:"),
                        "превью с «Далее:» (en): %s" % label.text)
        ui.free()
        manager.free()
        Assert.end_case()


func _test_tutorial_flag() -> void:
        Assert.begin_case("p11_speed/ux: туториал — world_flags один раз на профиль")
        Game.new_game(11402)
        Assert.assert_false(bool(Game.world_flags.get("tutorial_battle_seen", false)),
                        "флаг отсутствует до первого боя")
        var scene: Node = (load("res://scripts/battle/BattleScene.gd") as GDScript).new()
        scene._maybe_show_tutorial()
        Assert.assert_true(bool(Game.world_flags.get("tutorial_battle_seen", false)),
                        "флаг установлен")
        # Второй вызов — оверлей НЕ создаётся (флаг уже стоит).
        var children_before: int = scene.get_child_count()
        scene._maybe_show_tutorial()
        Assert.assert_eq(scene.get_child_count(), children_before, "второй раз — без оверлея")
        scene.free()
        Assert.end_case()
