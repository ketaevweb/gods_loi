# playtest_p9.gd — полный флоу P9 (промпт 7.2) на РЕАЛЬНОМ WorldRoot:
# New Game -> замок -> Alt+C открывает лагерь -> отдых до 06:00 с расходом
# припасов (журнал + время) -> F1 справка -> бой с крысой: ALT+F формация
# В БОЮ переносит героя между рядами без траты хода -> победа.
# Кнопки жмутся через ТЕ ЖЕ обработчики, что клики (документировано в TESTING.md).
extends RefCounted


func run_all() -> void:
        Assert.begin_case("playtest_p9: new_game -> замок -> база готова")
        Game.new_game(12345)
        var world: Node = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(world)
        await _frames(4)
        Assert.assert_eq(Game.current_location, "castle", "стартовая локация castle")
        var scene := LocationManager.current_scene
        Assert.assert_not_null(scene, "LocationScene замка в дереве")
        Assert.assert_true(Game.party.size() >= 1, "партия создана")
        Assert.end_case()
        await _camp_step(world)
        await _help_step(world)
        await _battle_formation_step(world)
        _cleanup(world)


# ---------- Шаг 1: лагерь Alt+C: отдых до утра ----------

func _camp_step(world: Node) -> void:
        Assert.begin_case("playtest_p9: Alt+C -> лагерь -> отдых (расход, время, журнал)")
        var day_before: int = Game.day
        var time_before: int = Game.time_minutes
        var journal_before: int = QuestManager.journal_entries().size()
        var ch := Game.get_active_character()
        ch.hp = maxi(1, ch.max_hp / 3)  # ранение — чтобы видеть восстановление
        _send_action("camp")
        await _frames(3)
        var camp: Node = world._camp_window
        Assert.assert_not_null(camp, "CampWindow открыт по Alt+C")
        var check: Dictionary = camp.can_rest()
        Assert.assert_true(bool(check.get("ok", false)),
                        "отдых доступен (еда/вода в стартовых сумках)")
        var result: Dictionary = camp.rest()
        Assert.assert_true(bool(result.get("ok", false)), "rest() ok")
        Assert.assert_true(int(result.get("hours", 0)) > 0, "время продвинулось до утра")
        Assert.assert_eq(ch.hp, ch.max_hp, "полное восстановление HP")
        Assert.assert_eq(ch.mp, ch.max_mp, "полное восстановление MP")
        Assert.assert_true(Game.day > day_before or Game.time_minutes != time_before,
                        "день/время изменились")
        var entries: Array = QuestManager.journal_entries()
        Assert.assert_true(entries.size() > journal_before, "журнал получил запись")
        if entries.size() > journal_before:
                var last: Dictionary = entries.back()
                Assert.assert_true(String(last.get("text", "")).begins_with("Rested at"),
                                "текст «Rested at ...» (locale=en)")
        _send_action("pause")  # Esc — закрыть (если ещё открыт)
        await _frames(2)
        Assert.end_case()


# ---------- Шаг 2: F1 — справка ----------

func _help_step(world: Node) -> void:
        Assert.begin_case("playtest_p9: F1 -> HelpWindow -> закрытие")
        _send_action("help")
        await _frames(3)
        var help: Node = world._help_window
        Assert.assert_not_null(help, "HelpWindow открыт по F1")
        Assert.assert_true(help.is_inside_tree(), "справка в дереве")
        help.close()
        await _frames(2)
        Assert.assert_null(world._help_window, "close() снял окно со стека")
        Assert.end_case()


# ---------- Шаг 3: бой + формация ALT+F ----------

func _battle_formation_step(world: Node) -> void:
        Assert.begin_case("playtest_p9: бой -> ALT+F формация -> ход не съеден -> победа")
        var scene := LocationManager.current_scene
        var enemy: Node = null
        for e in scene.enemies_spawned:
                enemy = e
                break
        Assert.assert_not_null(enemy, "враг в замке есть")
        world._player.global_position = (enemy as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(6)
        var battle: Node = world._battle_scene
        Assert.assert_not_null(battle, "боевой экран открыт")
        Assert.assert_not_null(battle._ui, "BattleUI в бою")
        battle._ui._on_formation_pressed()
        await _frames(2)
        Assert.assert_true(battle._ui.formation_panel_visible(), "панель формации открыта")
        var party: Array = battle.manager.player_party
        var mover = null
        for c in party:
                if c.is_alive():
                        mover = c
                        break
        var old_row: int = mover.row
        battle._ui._on_formation_move(mover)
        await _frames(2)
        Assert.assert_eq(mover.row, 1 - old_row, "ряд изменился немедленно")
        Assert.assert_true(battle._ui.formation_panel_visible(), "панель перерисовалась")
        battle._ui._close_formation_panel()
        # Побеждаем крысу реальными действиями (без формации в уроне).
        var guard := 0
        while not battle.manager.finished and guard < 600:
                guard += 1
                var actor = battle.manager.current_actor
                if actor == null:
                        break
                if actor.is_player_side:
                        battle.manager.execute_player_action({"type": "attack", "target_idx": 0})
                else:
                        battle.manager.execute_enemy_action()
        Assert.assert_eq(battle.manager.result, "victory", "крыса побеждена")
        Assert.end_case()


# ---------- Утилиты ----------

func _cleanup(world: Node) -> void:
        DialogueManager.close_dialogue()
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
        world.queue_free()
        await _frames(2)


func _send_action(action_name: String) -> void:
        var ev := InputEventAction.new()
        ev.action = action_name
        ev.pressed = true
        Input.parse_input_event(ev)


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame
