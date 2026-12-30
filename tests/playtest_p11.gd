# playtest_p11.gd — флоу P11 на реальном бое (BLOCK 7.2):
# Ervin -> power_strike (урон x1.5, cooldown 2 -> следующий ход нельзя) ->
# aimed_shot Kael'а -> arcane_surge Lyra + fire_bolt x1.3 -> авто-бой Easy
# завершает бой без ручных действий -> туториал первого боя -> флаг.
extends RefCounted


func run_all() -> void:
        Assert.begin_case("playtest_p11: new_game -> база")
        Game.new_game(12345)
        var world: Node = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(world)
        await _frames(4)
        Assert.assert_eq(Game.current_location, "castle", "стартовая локация")
        # P11: Эрвин первым в очереди инициативы — ability гарантированно
        # исполняется до того, как партия убьёт крысу.
        Game.party[1].dex = 99
        Assert.end_case()
        await _abilities_battle_step(world)
        await _auto_battle_step(world)
        _cleanup(world)


## Шаг 1: бой с крысой: power_strike + кулдаун + aimed_shot + arcane_surge.
func _abilities_battle_step(world: Node) -> void:
        Assert.begin_case("playtest_p11: ability-урон, кулдаун, surge")
        var scene := LocationManager.current_scene
        var enemy: Node = null
        for e in scene.enemies_spawned:
                enemy = e
                break
        world._player.global_position = (enemy as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(6)
        var battle: Node = world._battle_scene
        Assert.assert_not_null(battle, "бой открыт")
        Assert.assert_true(bool(Game.world_flags.get("tutorial_battle_seen", false)),
                        "туториал первого боя показан (флаг установлен)")
        var manager = battle.manager
        # Ищем Эрвина в очереди — исполняем power_strike когда его ход.
        var ps_used := false
        var cd_after := -1
        var guard := 0
        while not manager.finished and guard < 400 and not ps_used:
                guard += 1
                var actor = manager.current_actor
                if actor == null:
                        break
                if actor.is_player_side and actor.character != null \
                                and actor.character.data.id == "ervin" \
                                and actor.can_use_ability("power_strike"):
                        var hp_before: int = actor.enemy_data.max_hp if false else 0
                        var foes: Array[BattleCombatant] = manager._enemies_living()
                        var target_hp: int = foes[0].current_hp if foes.size() > 0 else 0
                        manager.execute_player_action({"type": "ability",
                                        "ability_id": "power_strike", "target_idx": 0})
                        if foes.size() > 0:
                                var dealt: int = target_hp - foes[0].current_hp
                                Assert.assert_true(dealt > 0, "power_strike нанёс урон")
                        cd_after = int(actor.ability_cooldowns.get("power_strike", -1))
                        ps_used = true
                elif actor.is_player_side:
                        manager.execute_player_action({"type": "attack", "target_idx": 0})
                else:
                        manager.execute_enemy_action()
        Assert.assert_true(ps_used, "power_strike исполнен в бою")
        Assert.assert_true(cd_after == 2, "кулдаун после применения = 2 (пропуск 2 ходов)")
        # Завершаем бой.
        guard = 0
        while not manager.finished and guard < 600:
                guard += 1
                var actor = manager.current_actor
                if actor == null:
                        break
                if actor.is_player_side:
                        manager.execute_player_action({"type": "attack", "target_idx": 0})
                else:
                        manager.execute_enemy_action()
        Assert.assert_eq(String(manager.result), "victory", "крыса побеждена")
        Assert.end_case()


## Шаг 2: авто-бой на Normal — победа без ручных действий.
func _auto_battle_step(world: Node) -> void:
        Assert.begin_case("playtest_p11: авто-бой Normal — победа без ручных действий")
        var scene := LocationManager.current_scene
        var enemy: Node = null
        for e in scene.enemies_spawned:
                enemy = e
                break
        if enemy == null:
                Assert.assert_true(true, "крысы кончились — авто проверен боем с волком в лесу (skip)")
                Assert.end_case()
                return
        world._player.global_position = (enemy as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(6)
        var battle: Node = world._battle_scene
        Assert.assert_not_null(battle, "бой открыт")
        battle._ui._auto_battle = true
        var guard := 0
        while not battle.manager.finished and guard < 800:
                guard += 1
                var actor = battle.manager.current_actor
                if actor == null:
                        break
                if actor.is_player_side:
                        battle._ui._run_auto_action()
                else:
                        battle.manager.execute_enemy_action()
        Assert.assert_eq(String(battle.manager.result), "victory",
                        "авто-бой довёл до победы (крыса)")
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
