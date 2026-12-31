# PlaytestRunner — раннер playtest-сценариев (P5, блок 7.2).
# ОТЛИЧИЕ от TestRunner: гоняет РЕАЛЬНЫЙ WorldRoot с симуляцией ввода
# (Input.parse_input_event — доставляется в headless, доказано P4.5),
# а не отдельные системы. Полный флоу P5 одним прогоном.
#
# ЗАПУСК (docs/TESTING.md):
#   godot --headless res://tests/PlaytestRunner.tscn -- --scenario=p5
# Exit code: 0 — сценарий зелёный, 1 — есть провалы.
extends Node

const SCENARIOS: Dictionary = {
        "p5": "res://tests/playtest_p5.gd",
        "p6": "res://tests/playtest_p6.gd",
        "p7": "res://tests/playtest_p7.gd",
        "p8": "res://tests/playtest_p8.gd",
        "p9": "res://tests/playtest_p9.gd",
        "p11": "res://tests/playtest_p11.gd",
        "p12": "res://tests/playtest_p12.gd",
        "p13": "res://tests/playtest_p13.gd",
}


func _ready() -> void:
        await get_tree().process_frame
        # P10: playtest-сценарии p5-p9 ассертят английские строки — locale=en.
        Settings.values["locale"] = "en"
        print("[PlaytestRunner] Godot %s, headless=%s" % [
                Engine.get_version_info()["string"], str(DisplayServer.get_name() == "headless"),
        ])
        var scenario_name := "p5"
        for arg in OS.get_cmdline_user_args():
                var text := String(arg)
                if text.begins_with("--scenario="):
                        scenario_name = text.trim_prefix("--scenario=")
        var path: Variant = SCENARIOS.get(scenario_name)
        if path == null:
                print("[PlaytestRunner] неизвестный сценарий '%s' (есть: %s)" % [
                        scenario_name, ", ".join(SCENARIOS.keys())])
                get_tree().quit(1)
                return
        var script: Variant = load(String(path))
        if script == null or not (script is GDScript and (script as GDScript).can_instantiate()):
                print("[PlaytestRunner] сценарий не компилируется: %s" % String(path))
                get_tree().quit(1)
                return
        var scenario: Variant = script.new()
        await scenario.run_all()
        print("")
        print("PLAYTEST SUMMARY: %d/%d passed, %d failed" % [
                Assert.total_passed, Assert.total_passed + Assert.total_failed, Assert.total_failed,
        ])
        if not Assert.all_failure_lines.is_empty():
                print("----- провалы -----")
                for line in Assert.all_failure_lines:
                        print("  * %s" % line)
        await get_tree().process_frame
        get_tree().quit(1 if Assert.total_failed > 0 else 0)
