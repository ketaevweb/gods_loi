# BalanceRunner — таблица баланса (P9, BLOCK 1): N симуляций ключевых
# сценариев BalanceSimulator + печать format_table. Запуск:
#   godot --headless res://tests/BalanceRunner.tscn -- --runs=100
# Exit code 0. Сценарии (14): соло/дуо по сложностям; окна из BALANCE.md.
extends Node


func _ready() -> void:
        await get_tree().process_frame
        var runs := 100
        for arg in OS.get_cmdline_user_args():
                if String(arg).begins_with("--runs="):
                        runs = int(String(arg).trim_prefix("--runs="))
        Settings.values["locale"] = "en"
        print("[BalanceRunner] Godot %s, runs=%d" % [Engine.get_version_info()["string"], runs])
        _scenario_ervin14_rat(runs)
        _scenario_ervin1_rat(runs)
        _scenario_duo_cleric(runs)
        _scenario_ervin14_rats3(runs)
        _scenario_ervin1_bear(runs)
        _scenario_ervin14_bear(runs)
        _scenario_ervin14_cleric(runs)
        _scenario_ervin1_wolf(runs)
        _scenario_ervin14_wolfs3(runs)
        _scenario_party_bandits(runs)
        print("[BalanceRunner] готово")
        get_tree().quit(0)


func _ervin14() -> void:
        Game.new_game(410)
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)


func _scenario_ervin14_rat(runs: int) -> void:
        _ervin14()
        var solo: Array[Character] = [Game.get_active_character()]
        var rows: Array[int] = [0]
        for diff in [0, 1, 2]:
                var stats := BalanceSimulator.run_battle_simulation(solo, rows, ["rat"], diff, runs, 5000 + diff)
                print("[BALANCE] ", BalanceSimulator.format_table("Ervin14 vs rat diff%d" % diff, stats))


func _scenario_ervin1_rat(runs: int) -> void:
        Game.new_game(411)
        var solo: Array[Character] = [Game.party[1]]
        var stats := BalanceSimulator.run_battle_simulation(solo, [0], ["rat"], 1, runs, 6000)
        print("[BALANCE] ", BalanceSimulator.format_table("Ervin1 vs rat", stats))


func _scenario_duo_cleric(runs: int) -> void:
        _ervin14()
        Game.set_active(2)
        Game.set_stats_for_test(14, 12, 10, 22, 14, 18)
        var duo: Array[Character] = [Game.party[1], Game.party[2]]
        var stats := BalanceSimulator.run_battle_simulation(duo, [0, 1], ["mortagorn_cleric"], 1, runs, 7000)
        print("[BALANCE] ", BalanceSimulator.format_table("Ervin14+Lyra14 vs cleric", stats))


func _scenario_ervin14_rats3(runs: int) -> void:
        _ervin14()
        var solo: Array[Character] = [Game.get_active_character()]
        var stats := BalanceSimulator.run_battle_simulation(solo, [0], ["rat", "rat", "rat"], 2, runs, 8000)
        print("[BALANCE] ", BalanceSimulator.format_table("Ervin14 vs rat x3 Hard", stats))


func _scenario_ervin1_bear(runs: int) -> void:
        Game.new_game(411)
        var solo: Array[Character] = [Game.party[1]]
        var stats := BalanceSimulator.run_battle_simulation(solo, [0], ["bear"], 2, runs, 9000)
        print("[BALANCE] ", BalanceSimulator.format_table("Ervin1 vs bear Hard", stats))


func _scenario_ervin14_bear(runs: int) -> void:
        _ervin14()
        var solo: Array[Character] = [Game.get_active_character()]
        var stats := BalanceSimulator.run_battle_simulation(solo, [0], ["bear"], 1, runs, 9100)
        print("[BALANCE] ", BalanceSimulator.format_table("Ervin14 vs bear Normal", stats))


func _scenario_ervin14_cleric(runs: int) -> void:
        _ervin14()
        var solo: Array[Character] = [Game.get_active_character()]
        var stats := BalanceSimulator.run_battle_simulation(solo, [0], ["mortagorn_cleric"], 1, runs, 9200)
        print("[BALANCE] ", BalanceSimulator.format_table("Ervin14 vs cleric Normal", stats))


func _scenario_ervin1_wolf(runs: int) -> void:
        Game.new_game(411)
        var solo: Array[Character] = [Game.party[1]]
        var stats := BalanceSimulator.run_battle_simulation(solo, [0], ["wolf"], 1, runs, 9300)
        print("[BALANCE] ", BalanceSimulator.format_table("Ervin1 vs wolf Normal", stats))


func _scenario_ervin14_wolfs3(runs: int) -> void:
        _ervin14()
        var solo: Array[Character] = [Game.get_active_character()]
        var stats := BalanceSimulator.run_battle_simulation(solo, [0], ["wolf", "wolf", "wolf"], 2, runs, 9400)
        print("[BALANCE] ", BalanceSimulator.format_table("Ervin14 vs wolf x3 Hard", stats))


func _scenario_party_bandits(runs: int) -> void:
        Game.new_game(412)
        var party: Array[Character] = []
        for ch in Game.party:
                party.append(ch)
        var rows: Array[int] = []
        for ch in party:
                var o := Game.formation_row_for(ch.data.id)
                rows.append(o if o >= 0 else ch.data.default_row)
        var stats := BalanceSimulator.run_battle_simulation(party, rows, ["bandit", "bandit"], 1, runs, 9500)
        print("[BALANCE] ", BalanceSimulator.format_table("Party4 vs bandit x2", stats))
