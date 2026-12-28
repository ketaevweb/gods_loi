# test_determinism.gd — детерминизм seeded RNG (P4.6, блок 1).
# Правило: случайность геймплея — только Game.rng; seed через new_game(seed)
# или CLI "--seed=N" (после "--"); состояние rng переживает save/load
# (rng_state строкой — uint64 теряет точность в JSON-number).
extends RefCounted

const SEED_A: int = 12345
const SEED_B: int = 54321


func run_all() -> void:
        _test_same_seed_same_sequence()
        _test_different_seed_differs()
        _test_seed_applied_field()
        await _test_save_load_preserves_rng()


## new_game(12345) дважды -> одинаковая последовательность из 10 randf().
func _test_same_seed_same_sequence() -> void:
        Assert.begin_case("determinism: seed %d дважды -> одна последовательность" % SEED_A)
        var first: Array[float] = _sample_sequence(SEED_A)
        var second: Array[float] = _sample_sequence(SEED_A)
        Assert.assert_eq(second.size(), first.size(), "длина последовательностей равна")
        var mismatch := -1
        for i in range(first.size()):
                if absf(first[i] - second[i]) > 1e-9:
                        mismatch = i
                        break
        Assert.assert_true(mismatch == -1, "последовательности совпали поэлементно (первое расхождение: %d)" % mismatch)
        Assert.end_case()


## seed 12345 vs 54321 -> последовательности разные (хотя бы 1 элемент).
func _test_different_seed_differs() -> void:
        Assert.begin_case("determinism: seed %d != seed %d" % [SEED_A, SEED_B])
        var a: Array[float] = _sample_sequence(SEED_A)
        var b: Array[float] = _sample_sequence(SEED_B)
        var same_all := true
        for i in range(a.size()):
                if absf(a[i] - b[i]) > 1e-9:
                        same_all = false
                        break
        Assert.assert_false(same_all, "последовательности разных seed совпадать не должны")
        Assert.end_case()


## _seed_applied запоминается для serialize/отладки; randomize() сбрасывает в -1.
func _test_seed_applied_field() -> void:
        Assert.begin_case("determinism: Game._seed_applied отражает применённый seed")
        Game.new_game(SEED_A)
        Assert.assert_eq(Game._seed_applied, SEED_A, "после new_game(%d) поле == %d" % [SEED_A, SEED_A])
        Game.new_game(SEED_B)
        Assert.assert_eq(Game._seed_applied, SEED_B, "после new_game(%d) поле == %d" % [SEED_B, SEED_B])
        # new_game() без аргумента: seed придёт из CLI, если он был передан
        # (прогон с "-- --seed=N"), иначе randomize() и поле -1.
        var cli_expected := -1
        for arg in OS.get_cmdline_user_args():
                var text := String(arg)
                if text.begins_with("--seed=") and text.trim_prefix("--seed=").is_valid_int():
                        cli_expected = int(text.trim_prefix("--seed="))
        Game.new_game()
        Assert.assert_eq(Game._seed_applied, cli_expected,
                        "new_game() без seed: CLI-seed %d, если передан, иначе -1" % cli_expected)
        Assert.end_case()


## save -> load: СЛЕДУЮЩИЙ randf() == 4-й элемент исходной последовательности
## (состояние rng восстановлено, а не сброшено к началу). Эталон 4-го значения
## берём перегонкой того же seed: 3 randf — пропуск, 4-й — ожидание.
func _test_save_load_preserves_rng() -> void:
        Assert.begin_case("determinism: save/load сохраняет состояние rng")
        Game.new_game(SEED_A)
        var seen: Array[float] = []
        for i in range(3):
                seen.append(Game.rng.randf())
        Assert.assert_true(SaveSystem.save_slot(2), "save_slot(2) после 3 randf()")
        # Эталон: тот же seed заново, 3 randf пропускаем, 4-й — ожидаемое значение.
        Game.new_game(SEED_A)
        for i in range(3):
                Game.rng.randf()
        var expected_4th: float = Game.rng.randf()
        # Сбрасываем rng другим seed — иначе «восстановление» совпадёт случайно.
        Game.new_game(99999)
        var after_reset: float = Game.rng.randf()
        Assert.assert_true(SaveSystem.load_slot(2), "load_slot(2)")
        var next_value: float = Game.rng.randf()
        Assert.assert_approx(next_value, expected_4th, 1e-9,
                        "следующий randf() после load == 4-й исходной последовательности")
        Assert.assert_false(absf(next_value - seen[0]) < 1e-9,
                        "последовательность НЕ началась заново (состояние, а не seed)")
        # after_reset != next_value — доказательство, что load действительно перемотал rng.
        Assert.assert_false(absf(after_reset - next_value) < 1e-12,
                        "rng после load != rng после reset-игры (состояние перенесено)")
        # В сейве rng_state — строка, seed_applied — число.
        var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveSystem._slot_path(2)))
        if parsed is Dictionary:
                var game_data: Variant = parsed.get("game", {})
                if game_data is Dictionary:
                        Assert.assert_true(String((game_data as Dictionary).get("rng_state", "")).length() > 0,
                                        "rng_state в сейве — непустая строка")
                        Assert.assert_eq(int((game_data as Dictionary).get("seed_applied", -99)), SEED_A,
                                        "seed_applied в сейве == %d" % SEED_A)
        SaveSystem.delete_slot(2)
        Assert.assert_false(SaveSystem.slot_exists(2), "слот 2 удалён после теста")
        await _two_frames()
        Assert.end_case()


func _sample_sequence(seed_value: int) -> Array[float]:
        Game.new_game(seed_value)
        var result: Array[float] = []
        for i in range(10):
                result.append(Game.rng.randf())
        return result


func _two_frames() -> void:
        await Engine.get_main_loop().process_frame
        await Engine.get_main_loop().process_frame
