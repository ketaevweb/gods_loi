# test_p8_quest_hooks_battle.gd — hook боя (P8 BLOCK 6): apply_rewards ->
# QuestManager.on_enemy_killed -> kill/kill_and_collect прогресс; предмет
# kill_and_collect выдаётся детерминированно.
extends RefCounted

var _solo_party: Array[Character] = []


func run_all() -> void:
        _test_battle_kill_hook()
        _test_kill_and_collect_item()


func _new_game_solo() -> void:
        Game.new_game(800)
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        _solo_party = [Game.get_active_character()]


func _make_manager_solo(enemy_ids: Array[String]) -> BattleManager:
        var manager := BattleManager.new()
        manager.start_battle(_solo_party, [0], enemy_ids, 1)
        return manager


func _drive_to_victory(manager: BattleManager, max_steps: int = 60) -> void:
        var steps := 0
        while not manager.finished and steps < max_steps:
                steps += 1
                var actor := manager.current_actor
                if actor == null:
                        break
                if actor.is_player_side:
                        manager.execute_player_action({"type": "attack", "target_idx": 0})
                else:
                        manager.execute_enemy_action()


func _test_battle_kill_hook() -> void:
        Assert.begin_case("p8_quest_hooks_battle: победа над крысой -> objective 1/5")
        _new_game_solo()
        QuestManager.start_quest("quest_rats_in_cellar")
        var manager := _make_manager_solo(["rat"])
        _drive_to_victory(manager)
        Assert.assert_true(manager.finished, "бой завершён")
        Assert.assert_eq(manager.result, "victory", "victory")
        var state := QuestManager.get_state("quest_rats_in_cellar")
        var currents: Array = state.get("objectives_current", [])
        Assert.assert_eq(int((currents[0] as Array)[0]), 1,
                        "apply_rewards вызвал on_enemy_killed -> 1/5")
        manager.queue_free()
        Assert.end_case()


func _test_kill_and_collect_item() -> void:
        Assert.begin_case("p8_quest_hooks_battle: kill_and_collect cleric -> crystal_shard гарантирован")
        _new_game_solo()
        var ch := Game.get_active_character()
        ch.inventory.clear()
        QuestManager.start_quest("quest_pale_crystal")
        QuestManager.on_npc_talked("orlof")  # стадия 1 (talk) — завершена
        Assert.assert_eq(int(QuestManager.get_state("quest_pale_crystal").get("stage_index", -1)), 1,
                        "стадия 2 (kill_and_collect)")
        var manager := _make_manager_solo(["mortagorn_cleric"])
        _drive_to_victory(manager, 120)
        Assert.assert_true(manager.finished, "бой с клириком завершён")
        Assert.assert_eq(manager.result, "victory", "victory над клириком")
        Assert.assert_true(ch.inventory.count_item("crystal_shard") >= 1,
                        "crystal_shard выдан ДЕТЕРМИНИРОВАННО (не loot chance 0.5)")
        Assert.assert_eq(int(QuestManager.get_state("quest_pale_crystal").get("stage_index", -1)), 2,
                        "стадия 3 (return shard)")
        manager.queue_free()
        Assert.end_case()
