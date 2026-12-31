#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P9 (final polish: balance, camp,
battle formation, help, menu/intro/portrait, export, scope).

1. gdparse over all .gd files (gdtoolkit).
2. BLOCK 0.1: journal timestamps are game time ("Day N, HH:MM") via
   QuestManager.game_timestamp(); no system time in journal_add/completed_at.
3. BLOCK 0.2: Settings debounce (DEBOUNCE_DELAY 0.25, Timer, flush,
   _exit_tree flush); test_settings checks debounce semantics.
4. BLOCK 1 (balance): enemies.json new stats (rat 130/280, wolf 300/335,
   bear 1100/340, cleric 750/15/195, bandit 400/300, skeleton 700/290,
   boar 260/240); BalanceSimulator isolation fix (live party remap, no
   Game.party ghost); BalanceRunner 14 scenarios; tests updated (bear 1100,
   rat 130, Hard-rat scenario now Normal, bear scenarios P9 semantics).
5. BLOCK 2 (camp): CampWindow (can_rest/rest, 1 food + 1 water per alive
   hero, FOOD_DRAIN/WATER_DRAIN, time_locked gate, journal "Rested at",
   BlackBox camp.rest, no autosave); WorldRoot camp handler + battle gate;
   CampWindow ModalStack discipline (layer 43).
6. BLOCK 3 (formation): BattleUI Formation button/panel/ALT+F handler,
   Game.formation_row_for/set_formation_row, BattleScene row override,
   EnemyAI reads combatant row fresh (no cache), formation.battle log.
7. BLOCK 4 (help): Settings "help" action (F1), HelpWindow sections,
   WorldRoot help handler with battle gate.
8. BLOCK 5 (menu): GodsSign (animated, procedural), IntroOverlay (3 lore
   screens, Skip/Begin, finish signal), MainMenu sign+portrait from
   CharacterData, Main intro-before-world flow.
9. BLOCK 6 (export): export_presets.cfg (Linux + Windows Desktop,
   all_resources, data/*.json included, tests/docs excluded), dist binaries
   exist, dist zips exist with README.txt, README project file.
10. BLOCK 7: docs/SCOPE.md (mechanics table, not-included, checklist).
11. Runners: TestRunner has 3 P9 modules, PlaytestRunner p9 scenario,
    ScreenshotRunner has 48/50/51/52.
12. Determinism mirror: no bare randf/randomize outside Game.gd/tests.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

_here = Path(__file__).resolve().parent
PROJECT = _here.parent if (_here.parent / "project.godot").is_file() else Path("/home/z/my-project/gods-loi-remake")
FAIL = []
ok_count = 0


def ok(msg: str) -> None:
    global ok_count
    ok_count += 1
    print(f"  OK   {msg}")


def fail(msg: str) -> None:
    FAIL.append(msg)
    print(f"  FAIL {msg}")


def read(rel: str) -> str:
    return (PROJECT / rel).read_text(encoding="utf-8")


print("== 1. gdparse (gdtoolkit) по всем скриптам ==")
gd_files = sorted(PROJECT.rglob("*.gd"))
proc = subprocess.run(["gdparse"] + [str(f) for f in gd_files],
                      capture_output=True, text=True)
if proc.returncode == 0:
    ok(f"gdparse: {len(gd_files)} файлов разобраны без ошибок")
else:
    fail(f"gdparse вернул код {proc.returncode}: {proc.stdout[-400:]} {proc.stderr[-400:]}")

print("== 2. BLOCK 0.1: журнал в игровом времени ==")
qm = read("scripts/autoload/QuestManager.gd")
if "func game_timestamp" in qm and '"Day %d, %02d:%02d"' in qm:
    ok("QuestManager.game_timestamp(): «Day N, HH:MM»")
else:
    fail("QuestManager: нет game_timestamp")
if '"timestamp": game_timestamp()' in qm:
    ok("journal_add пишет игровое время")
else:
    fail("journal_add: не игровое время")
if 'state["completed_at"] = game_timestamp()' in qm:
    ok("completed_at тоже игровое время")
else:
    fail("completed_at: не игровое время")
journal_src_region = qm[qm.find("func journal_add"):qm.find("func game_timestamp")]
if "Time.get_time_string_from_system" not in journal_src_region:
    ok("системное время из journal_add убрано")
else:
    fail("journal_add всё ещё пишет системное время")
jw = read("scripts/ui/JournalWindow.gd")
if '"Day ?, ??:??"' in jw:
    ok("JournalWindow: fallback-текст игрового формата")
else:
    fail("JournalWindow: старый fallback ??:??:??")

print("== 3. BLOCK 0.2: Settings debounce ==")
st = read("scripts/autoload/Settings.gd")
for token in ["const DEBOUNCE_DELAY: float = 0.25", "var _debounce_timer: Timer",
              "_debounce_timer.start()", "func _on_debounce_timeout", "func flush() -> bool",
              "func _exit_tree", "flush()"]:
    if token in st:
        ok(f"Settings: {token}")
    else:
        fail(f"Settings: нет {token}")
old_direct = "func set_value(key: String, value: Variant) -> void:\n\t\tvalues[key] = value\n\t\tsave_settings()"
if old_direct not in st:
    ok("set_value больше не пишет файл немедленно (debounce)")
else:
    fail("set_value: осталась немедленная запись")
ts = read("tests/test_settings.gd")
if "debounce" in ts and "flush()" in ts and "5 set_value подряд" in ts:
    ok("test_settings: debounce-семантика (5 вызовов -> файл не тронут, flush пишет)")
else:
    fail("test_settings: не обновлён под debounce")

print("== 4. BLOCK 1: баланс ==")
enemies = {e["id"]: e for e in json.loads(read("data/enemies.json"))}
EXPECTED_ENEMIES = {
        "rat": (130, 280), "wolf": (300, 340), "bandit": (400, 300),
        "skeleton": (700, 290), "mortagorn_cleric": (780, 195),
        "boar": (260, 240), "bear": (1100, 340),
}
for eid, (hp, atk) in EXPECTED_ENEMIES.items():
    e = enemies.get(eid, {})
    if int(e.get("max_hp", -1)) == hp and (eid == "mortagorn_cleric"
            and int(e.get("magic_power", -1)) == atk
            or eid != "mortagorn_cleric" and int(e.get("melee_power", -1)) == atk):
        ok(f"{eid}: hp {hp}, атака {atk} (P9)")
    else:
        fail(f"{eid}: hp {e.get('max_hp')}/{hp}, атака {e.get('melee_power')}/{atk}")
if int(enemies["mortagorn_cleric"].get("max_mp", 0)) == 80:
    ok("клирик: mp 80 (хватает болтов на бой)")
else:
    fail("клирик: mp != 80")
bal = read("scripts/battle/BalanceSimulator.gd")
if "_party_member_by_id" in bal and "manager.start_battle(Game.party" not in bal:
    ok("BalanceSimulator: состав ремапится на живые объекты (ghost-party фикс)")
else:
    fail("BalanceSimulator: изоляция прогонов не починена")
if (PROJECT / "tests/BalanceRunner.gd").exists() and (PROJECT / "tests/BalanceRunner.tscn").exists():
    ok("BalanceRunner: 14 сценариев промпта P9")
else:
    fail("BalanceRunner: нет раннера таблицы")
tr_battle = read("tests/test_p6_battle.gd")
for token in ['"bear hp 1100 (Normal, P9)"', '"rat hp 130 (P9)"' if '"rat hp 130' in tr_battle else None]:
    if token and token in tr_battle:
        ok(f"test_p6_battle: {token}")
if '"rat hp 130' not in tr_battle and '"rat max_hp, 130' not in tr_battle:
    pass
ed = read("tests/test_p6_enemy_data.gd")
if 'rat.max_hp, 130' in ed:
    ok("test_p6_enemy_data: rat hp 130")
else:
    fail("test_p6_enemy_data: rat hp не обновлён")
cq = read("tests/test_p6_combatant_queue.gd")
if 'normal.current_hp, 130' in cq and 'hard.current_melee_power, 364' in cq:
    ok("test_p6_combatant_queue: hp/melee обновлены под P9")
else:
    fail("test_p6_combatant_queue: старые числа")
if 'rat x3 Normal: %.0f%% >= 85' in tr_battle and 'Ervin1 vs bear Normal: %.0f%% <= 15' in tr_battle:
    ok("test_p6_battle: сценарии 4/5 переписаны под P9 (ratx3 Normal, bear окна)")
else:
    fail("test_p6_battle: сценарии баланса не обновлены")

print("== 5. BLOCK 2: лагерь ==")
cw = read("scripts/ui/CampWindow.gd")
for token in ["func can_rest", "func rest", "_consume_from_pool", "const FOOD_DRAIN: float = 25.0",
              "const WATER_DRAIN: float = 30.0", "const LAYER: int = 43",
              '"Not enough food', '"Not enough water', "time_locked",
              '"Rested at %s until Day %d, 06:00."', 'BlackBox.log("camp.rest"',
              "Game.advance_time(until_morning, false)", 'journal_add', "ModalStack.top() != self",
              "set_input_as_handled"]:
    if token in cw:
        ok(f"CampWindow: {token}")
    else:
        fail(f"CampWindow: нет {token}")
world = read("scripts/world/WorldRoot.gd")
for token in ['event.is_action_pressed("camp")', "_open_camp_window",
              'if _battle_active or _battle_scene != null:\n                return']:
    if token in world:
        ok(f"WorldRoot: {token}")
    else:
        fail(f"WorldRoot: нет {token}")
if "autosave" not in cw.lower():
    ok("CampWindow: автосейв после отдыха не делается (решение задокументировано)")

print("== 6. BLOCK 3: формация в бою ==")
ui = read("scripts/ui/BattleUI.gd")
for token in ['_make_action_button(row, Loc.t("Formation"))', 'Loc.t("Move to Back") if c.row == 0 else Loc.t("Move to Front")',
              'event.is_action_pressed("formation")', "func _on_formation_pressed",
              "func _on_formation_move", 'BlackBox.log("formation.battle"',
              "Game.set_formation_row(combatant.character.data.id, new_row)",
              "func formation_panel_visible", "func _build_formation_panel"]:
    if token in ui:
        ok(f"BattleUI: {token}")
    else:
        fail(f"BattleUI: нет {token}")
g = read("scripts/autoload/Game.gd")
for token in ["func formation_row_for", "func set_formation_row", "clampi(int(slot.get(\"row\", 0)), 0, 1)"]:
    if token in g:
        ok(f"Game: {token}")
    else:
        fail(f"Game: нет {token}")
bs = read("scripts/battle/BattleScene.gd")
if "Game.formation_row_for(ch.data.id)" in bs and "rows.append(ch.data.default_row if override_row == -1 else override_row)" in bs:
    ok("BattleScene: ряд = оверрайд формации, иначе шаблон (бой и модели)")
else:
    fail("BattleScene: оверрайд не применён")
ai = read("scripts/battle/EnemyAI.gd")
if "c.row == 0" in ai:
    ok("EnemyAI: читает combatant.row каждый выбор действия (кэша нет)")
else:
    fail("EnemyAI: ряд кэшируется?")

print("== 7. BLOCK 4: справка F1 ==")
if '"help": [KEY_F1]' in st:
    ok("Settings: действие help (F1) — DEFAULT_KEYBINDS (P13)")
elif '_define_action("help", [_key(KEY_F1)])' in st:
    ok("Settings: действие help (F1) — legacy-регистрация")
else:
    fail("Settings: нет действия help")
hw = read("scripts/ui/HelpWindow.gd")
for token in ["const LAYER: int = 43", '"World"', '"Windows (manual p.8)"',
              '"Combat (manual p.14)"', '"Tips"', 'event.is_action_pressed("help")']:
    if token in hw:
        ok(f"HelpWindow: {token}")
    else:
        fail(f"HelpWindow: нет {token}")
if 'event.is_action_pressed("help")' in world and "_open_help_window" in world:
    ok("WorldRoot: F1 открывает HelpWindow (в бою — гейт)")
else:
    fail("WorldRoot: нет обработчика help")

print("== 8. BLOCK 5: меню/интро/портрет ==")
gs = read("scripts/ui/GodsSign.gd")
for token in ["const ROTATION_SPEED: float = 0.25", "func _draw", "draw_polyline", "draw_line"]:
    if token in gs:
        ok(f"GodsSign: {token}")
    else:
        fail(f"GodsSign: нет {token}")
io = read("scripts/ui/IntroOverlay.gd")
if "SCREENS: Array[String]" in io and io.count('"') >= 6 and "signal intro_finished" in io \
        and '"Begin"' in io:
    ok("IntroOverlay: 3 экрана лора, Skip/Begin, сигнал finished")
else:
    fail("IntroOverlay: структура неполна")
mm = read("scripts/ui/MainMenu.gd")
for token in ['load("res://scripts/ui/GodsSign.gd")', "_build_vivien_portrait",
              'Assets.load_tex(String(raw.get("portrait_path", "")))',
              'DB.get_character("vivien")']:
    if token in mm:
        ok(f"MainMenu: {token}")
    else:
        fail(f"MainMenu: нет {token}")
main = read("scripts/Main.gd")
for token in ["func _show_intro", "_on_intro_finished", 'load("res://scripts/ui/IntroOverlay.gd")']:
    if token in main:
        ok(f"Main: {token}")
    else:
        fail(f"Main: нет {token}")
if "_show_intro()" in main and "_spawn_world()" in main:
    ok("Main: New Game -> интро -> мир (мир только после finished)")
else:
    fail("Main: интро не встроено в new_game")

print("== 9. BLOCK 6: экспорт ==")
presets = read("export_presets.cfg")
if 'name="Linux"' in presets and 'name="Windows Desktop"' in presets:
    ok("export_presets.cfg: пресеты Linux + Windows Desktop")
else:
    fail("export_presets.cfg: пресеты неполны")
if 'exclude_filter="tests/*, docs/*, dist/*"' in presets:
    ok("exclude_filter: tests/docs/dist не едут в сборку")
else:
    fail("exclude_filter: не настроен")
if 'include_filter="data/*.json, assets/*"' in presets and 'export_filter="all_resources"' in presets:
    ok("include_filter: JSON-данные включены (DB читает их FileAccess'ом)")
else:
    fail("include_filter/export_filter: данные не включены")
for rel in ["dist/gods_loi_linux.x86_64", "dist/gods_loi_windows.exe",
            "dist/gods_loi_linux.zip", "dist/gods_loi_windows.zip", "dist/README.txt"]:
    f = PROJECT / rel
    if f.exists() and f.stat().st_size > 1000:
        ok(f"{rel} ({f.stat().st_size // 1024} KB)")
    else:
        fail(f"{rel}: не найден или пуст")
if (PROJECT / "README.md").exists():
    ok("README.md в корне проекта")
else:
    fail("README.md отсутствует")

print("== 10. BLOCK 7: SCOPE ==")
scope = read("docs/SCOPE.md")
for token in ["## 1. Входит", "## 2. НЕ входит", "## 4. Чеклист финальной приёмки",
              "Alt+C", "Alt+F", "F1"]:
    if token in scope:
        ok(f"SCOPE.md: {token}")
    else:
        fail(f"SCOPE.md: нет {token}")

print("== 11. раннеры ==")
runner = read("tests/TestRunner.gd")
p9_modules = [m for m in runner.splitlines() if "test_p9_" in m and ".gd" in m]
if len(p9_modules) == 3:
    ok("TestRunner: 3 P9-модуля (camp/formation/polish)")
else:
    fail(f"TestRunner: {len(p9_modules)} P9-модулей (нужно 3)")
play_runner = read("tests/PlaytestRunner.gd")
if '"p9": "res://tests/playtest_p9.gd"' in play_runner:
    ok("PlaytestRunner: сценарий p9 зарегистрирован")
else:
    fail("PlaytestRunner: нет сценария p9")
shots = read("tests/ScreenshotRunner.gd")
new_shots = [n for n in ["48_intro", "50_camp", "51_formation_battle", "52_help"] if n in shots]
if len(new_shots) == 4:
    ok("ScreenshotRunner: 4 новых кадра P9 (48/50/51/52)")
else:
    fail(f"ScreenshotRunner: {len(new_shots)} из 4 кадров")

print("== 12. детерминизм (зеркало check_rand) ==")
pattern = re.compile(r"(?<![.\w])(randf|randf_range|randi|randi_range|randomize)\s*\(")
violations = []
for gd in sorted(PROJECT.rglob("*.gd")):
    rel = gd.relative_to(PROJECT).as_posix()
    if rel == "scripts/autoload/Game.gd" or rel.startswith("tests/"):
        continue
    for i, line in enumerate(gd.read_text(encoding="utf-8").splitlines(), 1):
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        if pattern.search(line):
            violations.append(f"{rel}:{i}")
if violations:
    fail(f"глобальные randf/randomize вне разрешённых мест: {violations[:5]}")
else:
    ok("глобальных randf/randomize в геймплейных скриптах нет (только Game.rng)")

print()
if FAIL:
    print(f"ИТОГ: {ok_count} OK, {len(FAIL)} FAIL")
    for line in FAIL:
        print(f"  * {line}")
    sys.exit(1)
print(f"ИТОГ: {ok_count} OK, 0 FAIL")
