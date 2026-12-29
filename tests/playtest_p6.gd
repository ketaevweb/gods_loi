# playtest_p6.gd — полный флоу P6 (промпт 7.2) на РЕАЛЬНОМ WorldRoot:
# New Game -> замок (autosave) -> E у крысы -> BattleScene -> Attack -> victory
# -> возврат в замок (крыса исчезла, autosave НЕ перезаписан) -> Esc в бою
# (меню боя, НЕ EscMenu) -> defeat-флоу (Continue -> reload autosave).
# Кнопки боя жмутся через те же обработчики, что и клики (документировано в
# TESTING.md: симуляция мыши в headless ненадёжна, путь один и тот же).
extends RefCounted


func run_all() -> void:
        Assert.begin_case("playtest_p6: new_game -> замок -> autosave -> крыса в сцене")
        Game.new_game(12345)
        var world: Node = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(world)
        await _frames(4)
        Assert.assert_eq(Game.current_location, "castle", "стартовая локация castle")
        var scene := LocationManager.current_scene
        Assert.assert_not_null(scene, "LocationScene замка в дереве")
        Assert.assert_true(scene.enemies_spawned.size() >= 2, "в замке 2 крысы (EnemyPlaceholder)")
        Assert.assert_true(scene.enemies_spawned[0] is EnemyPlaceholder, "враги — EnemyPlaceholder (не заглушки)")
        Assert.assert_true(SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT), "autosave slot_0 создан")
        Assert.end_case()

        await _battle_step(world, scene)
        await _escape_in_battle_step(world, scene)
        await _defeat_step(world)
        _cleanup(world)


# ---------- Шаги ----------

## Главный флоу: телепорт к крысе -> E -> бой -> Attack xN -> victory -> возврат.
func _battle_step(world: Node, _scene: Node) -> void:
        Assert.begin_case("playtest_p6: E у крысы -> бой -> Attack -> victory -> возврат")
        var location := LocationManager.current_scene
        var rat: EnemyPlaceholder = location.enemies_spawned[0]
        var slot_before := _slot0_text()
        var gold_before := Game.gold
        world._player.global_position = rat.global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")  # E — реальный путь запуска боя
        await _frames(4)
        var battle: BattleScene = world._battle_scene
        Assert.assert_true(world._battle_active, "мир в состоянии боя (_battle_active)")
        Assert.assert_not_null(battle, "BattleScene создана и в дереве")
        Assert.assert_true(battle.is_inside_tree(), "BattleScene внутри дерева")
        Assert.assert_false(LocationManager.current_scene.visible, "LocationScene скрыта (visible=false)")
        Assert.assert_true(ModalStack.is_any_open() == false, "бой НЕ через ModalStack (решение промпта)")
        Assert.assert_true(battle.manager.finished == false, "бой идёт")
        Assert.assert_eq(battle.manager.enemies.size(), 1, "1 враг в бою (rat)")
        # mouse_mode в headless всегда 0 (stub DisplayServer) — наблюдаем HUD/игрока.
        Assert.assert_false(world._battle_hud_nodes[0].visible, "HUD скрыт в бою")
        Assert.assert_false(world._player.visible, "модель игрока скрыта в бою")
        # Атакуем через тот же обработчик, что кнопка+таргет: ждём хода игрока,
        # жмём Attack, ждём анимации (иначе ход может уйти врагу).
        var steps := 0
        while not battle.manager.finished and steps < 20:
                steps += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                await _frames(50)
        Assert.assert_true(battle.manager.finished, "бой завершился атаками")
        Assert.assert_eq(battle.manager.result, "victory", "victory (крыса hp 20 << урона)")
        Assert.assert_true(Game.gold > gold_before, "gold зачислен за победу")
        # Экран победы показан ПОСЛЕ анимации добивающего удара (решение P6):
        # ждём до 120 кадров (анимация 0.45 c; fps голового прогона варьируется).
        await _wait_end_screen(battle)
        Assert.assert_true(battle._ui._end_root.visible, "экран победы виден")
        battle._ui.end_screen_closed.emit("load_autosave")  # кнопка Continue
        await _frames(6)
        Assert.assert_false(world._battle_active, "бой завершён — мир активен")
        Assert.assert_null(world._battle_scene, "BattleScene freed")
        var after := LocationManager.current_scene
        Assert.assert_true(after.visible, "LocationScene снова видима")
        Assert.assert_true(after.enemies_spawned.size() == 4,
                        "побеждённая крыса удалена с карты (P8: крыс 5, после победы 4)")
        Assert.assert_eq(Game.current_location, "castle", "вернулись в castle")
        Assert.assert_eq(_slot0_text(), slot_before, "autosave НЕ перезаписан боем (только enter_location)")
        Assert.assert_true(world._battle_hud_nodes[0].visible, "HUD снова виден (mouse_mode не наблюдаем в headless)")
        Assert.end_case()


## Esc в бою — меню боя (тогл панели действий), НЕ EscMenu (новый паттерн P6).
func _escape_in_battle_step(world: Node, _scene: Node) -> void:
        Assert.begin_case("playtest_p6: второй бой — Esc открывает меню боя (не EscMenu)")
        var location := LocationManager.current_scene
        var rat: EnemyPlaceholder = location.enemies_spawned[0]
        world._player.global_position = rat.global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(4)
        var battle: BattleScene = world._battle_scene
        Assert.assert_not_null(battle, "второй бой начат")
        _send_action("pause")  # Esc
        await _frames(3)
        Assert.assert_false(ModalStack.is_any_open(), "EscMenu НЕ открыт (бой — не модальное окно)")
        Assert.assert_true(world._battle_active, "мы всё ещё в бою")
        # Тогл меню действий: меню было показано на ходу героя — Esc скрыл,
        # второй Esc показал снова (панель боя, НЕ EscMenu).
        Assert.assert_false(battle._ui._menu_panel.visible, "первый Esc скрыл меню действий")
        _send_action("pause")
        await _frames(2)
        Assert.assert_true(battle._ui._menu_panel.visible, "второй Esc вернул меню действий")
        # Побег из второго боя: Flee-путь (успех/провал оба валидны).
        var guard := 0
        while not battle.manager.finished and guard < 10:
                guard += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                battle._on_player_action_chosen({"type": "flee"})
                await _frames(50)
        var fled := battle.manager.result == "flee"
        if fled:
                battle._ui.end_screen_closed.emit("load_autosave")
                await _frames(6)
        else:
                # Провал побега — дорубаем крысу (победа покрыта первым шагом).
                while not battle.manager.finished:
                        await _wait_player_turn(battle)
                        if battle.manager.finished:
                                break
                        battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                        await _frames(50)
                battle._ui.end_screen_closed.emit("load_autosave")
                await _frames(6)
        Assert.assert_false(world._battle_active, "второй бой завершён (flee или victory)")
        Assert.end_case()


## Поражение: ослабленный герой vs клирик (бой запускается напрямую WorldRoot —
## враг не обязан стоять на карте для проверки defeat-флоу перезагрузки).
func _defeat_step(world: Node) -> void:
        Assert.begin_case("playtest_p6: defeat -> Continue -> autosave перезагружен")
        # Готовим состояние ДО боя: autosave уже есть от входа в замок (шаг 1).
        var slot_before := _slot0_text()
        # Сужаем партию до одного ослабленного героя: vit 1 -> hp 25 (одна смерть
        # от death_bolt 44), str 1 -> рукопашная ~27 < 70 hp клирика (исход
        # детерминирован). После autosave-reload deserialize вернёт партию из сейва.
        var weak := Game.party[1]
        weak.str = 1
        weak.vit = 1
        weak.unequip_to_inventory("weapon")  # рукопашная: без крит-ваншота
        weak.recalc_stats()
        weak.hp = weak.max_hp
        Game.party.clear()
        Game.party.append(weak)
        Game.set_active(0)
        # Запускаем бой через боевой путь WorldRoot (без врага на карте —
        # создаём заглушку EnemyPlaceholder в дереве).
        var fake_enemy := EnemyPlaceholder.new()
        LocationManager.current_scene.add_child(fake_enemy)
        fake_enemy.setup("mortagorn_cleric")
        world.start_battle_for_enemy(fake_enemy)
        await _frames(4)
        var battle: BattleScene = world._battle_scene
        Assert.assert_not_null(battle, "бой с клириком начат")
        var guard := 0
        while not battle.manager.finished and guard < 80:
                guard += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                await _frames(50)
        Assert.assert_eq(battle.manager.result, "defeat", "клирик убил слабого героя")
        # Экран поражения показывается после анимации последнего действия.
        await _wait_end_screen(battle)
        Assert.assert_true(battle._ui._end_root.visible, "экран поражения виден")
        battle._ui.end_screen_closed.emit("load_autosave")  # кнопка Continue (Retry)
        await _frames(8)
        Assert.assert_false(world._battle_active, "после поражения мир восстановлен")
        Assert.assert_true(SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT), "autosave на месте")
        Assert.assert_eq(_slot0_text(), slot_before, "autosave НЕ перезаписан (is_from_load=true)")
        Assert.assert_true(Game.party[1].hp > 0, "состояние героя откатилось из autosave (hp > 0)")
        Assert.end_case()


func _cleanup(world: Node) -> void:
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
        world.queue_free()
        await _frames(2)


# ---------- Утилиты ----------

## Ждёт появления end-экрана (до 120 кадров — анимация 0.45 c + fps дрейф).
func _wait_end_screen(battle: BattleScene) -> void:
        var wait := 0
        while not battle._ui._end_root.visible and wait < 120:
                wait += 1
                await _frames(1)


## Ждёт, пока ход вернётся к партии (враг думает 0.6 c + анимации), либо боя.
func _wait_player_turn(battle: Node) -> void:
        var wait := 0
        while not battle.manager.finished and wait < 600:
                var actor: Variant = battle.manager.current_actor
                if actor != null and actor.is_player_side and not battle._busy:
                        return
                wait += 1
                await _frames(1)


func _send_action(action_name: String) -> void:
        var ev := InputEventAction.new()
        ev.action = action_name
        ev.pressed = true
        Input.parse_input_event(ev)


func _slot0_text() -> String:
        if not SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                return ""
        return FileAccess.get_file_as_string("user://saves/slot_0.json")


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame
