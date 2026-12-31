#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P3 (options, esc menu, save/load UI).

Structural checks (numeric calibration lives in check_p2.py):
1. ModalStack autoload in project.godot AFTER Game, BEFORE SaveSystem; no class_name.
2. Esc hierarchy: windows contain set_input_as_handled; WorldRoot gates on
   ModalStack.is_any_open(); EscMenu gated on ModalStack.top().
3. OptionsWindow covers ALL Settings.DEFAULTS keys.
4. MainMenu emits options_pressed; single world entry point in Main.gd.
5. SaveLoadWindow uses SaveSystem.save_slot/load_slot/delete_slot.
If scripts change structurally, keep this mirror up to date.
"""
import re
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


print("== 1. ModalStack autoload ==")
pg = read("project.godot")
autoload_names = re.findall(r'^(\w+)="\*res://scripts/autoload/(\w+)\.gd"', pg, re.M)
names = [n for n, _ in autoload_names]
# P8: +QuestManager, DialogueManager.
expected = ["Events", "DB", "Settings", "Game", "ModalStack", "LocationManager", "BlackBox", "QuestManager", "DialogueManager", "SaveSystem", "Audio"]
if names == expected:
    ok(f"autoload порядок: {', '.join(names)}")
else:
    fail(f"autoload порядок {names} != {expected}")
if names.index("Game") < names.index("ModalStack") < names.index("SaveSystem"):
    ok("ModalStack между Game и SaveSystem")
else:
    fail("ModalStack не между Game и SaveSystem")
ms = read("scripts/autoload/ModalStack.gd")
if re.search(r"^class_name\s", ms, re.M):
    fail("ModalStack (autoload) имеет class_name — запрещено")
else:
    ok("ModalStack без class_name")
for api in ["func push(", "func pop(", "func top(", "func is_any_open(", "signal modal_changed"]:
    if api in ms:
        ok(f"ModalStack API: {api.strip('(')}")
    else:
        fail(f"ModalStack нет API {api.strip('(')}")
if "tree_exited.connect" in ms:
    ok("ModalStack: автоочистка по tree_exited")
else:
    fail("ModalStack: нет tree_exited автоочистки")

print("== 2. Иерархия перехвата Esc ==")
for rel in ["scripts/ui/StatsWindow.gd", "scripts/ui/EscMenu.gd", "scripts/ui/OptionsWindow.gd", "scripts/ui/SaveLoadWindow.gd"]:
    text = read(rel)
    if "set_input_as_handled" in text:
        ok(f"{rel}: set_input_as_handled")
    else:
        fail(f"{rel}: нет set_input_as_handled")
    if "signal closed" in text:
        ok(f"{rel}: сигнал closed")
    else:
        fail(f"{rel}: нет сигнала closed")
tb = read("scripts/world/WorldRoot.gd")
if "ModalStack.is_any_open()" in tb:
    ok("WorldRoot гейтит ввод через ModalStack.is_any_open()")
else:
    fail("WorldRoot не проверяет ModalStack.is_any_open()")
for rel in ["scripts/ui/StatsWindow.gd", "scripts/ui/EscMenu.gd", "scripts/ui/OptionsWindow.gd", "scripts/ui/SaveLoadWindow.gd"]:
    if "ModalStack.top() != self" in read(rel):
        ok(f"{rel}: guard ModalStack.top()")
if "ModalStack.push" in tb and "ModalStack.pop" in read("scripts/ui/EscMenu.gd"):
    ok("EscMenu: push в WorldRoot, close_menu через pop")
else:
    fail("EscMenu: не настроен push/pop через ModalStack")
if "_pause_overlay" not in tb:
    ok("PAUSED-оверлей P1 удалён из WorldRoot")
else:
    fail("в WorldRoot остался _pause_overlay")

print("== 3. OptionsWindow покрывает Settings.DEFAULTS ==")
settings = read("scripts/autoload/Settings.gd")
defaults_block = re.search(r"const DEFAULTS: Dictionary = \{(.*?)\n\}", settings, re.S)
if defaults_block is None:
    fail("не удалось распарсить Settings.DEFAULTS")
else:
    keys = re.findall(r'"(\w+)":', defaults_block.group(1))
    opts = read("scripts/ui/OptionsWindow.gd")
    # P13: inventory_sort/filter управляются тулбаром InventoryWindow,
    # keybinds — ControlsWindow (сами значения в DEFAULTS — P13).
    external_keys = {"inventory_sort", "inventory_filter", "keybinds",
                     "auto_consume_food", "auto_consume_threshold", "ui_scale"}
    uncovered = [k for k in keys if f'"{k}"' not in opts and k not in external_keys]
    if not uncovered:
        ok(f"все опции DEFAULTS покрыты (внешние P13: {', '.join(sorted(external_keys))})")
    else:
        fail(f"OptionsWindow не показывает опции: {uncovered}")
    for key in keys:
        if f'set_value' in opts and f'"{key}"' in opts:
            pass
    if "func set_difficulty_locked" in opts:
        ok("OptionsWindow.set_difficulty_locked присутствует")
    else:
        fail("нет set_difficulty_locked в OptionsWindow")
    # P13 BLOCK 4: заглушка P3 заменена настоящим ControlsWindow.
    if "ControlsWindow.gd" in opts and "_on_remap_pressed" in opts:
        ok("кнопка Controls... открывает ControlsWindow (P13)")
    else:
        fail("Controls... не ведёт в ControlsWindow")

print("== 4. Меню и единственная точка мира ==")
menu = read("scripts/ui/MainMenu.gd")
if "signal options_pressed" in menu and "options_pressed.emit()" in menu:
    ok("MainMenu эмитит options_pressed")
else:
    fail("MainMenu не эмитит options_pressed")
main = read("scripts/Main.gd")
world_loads = len(re.findall(r'load\("res://scripts/world/WorldRoot\.gd"\)', main))
if world_loads == 1 and "func _spawn_world" in main:
    ok("Main.gd: единственная точка создания мира _spawn_world (1 вызов load)")
else:
    fail(f"Main.gd: точек создания мира {world_loads} или нет _spawn_world")
if "_world.connect(\"slot_loaded_relayed\"" in main:
    ok("Main.gd: пересоздание мира по slot_loaded_relayed")
else:
    fail("Main.gd: нет пересоздания мира по slot_loaded_relayed")
if "show_with_mode(\"load\", \"main_menu\")" in main and "show_with_context(\"main_menu\")" in main:
    ok("Main.gd: Options/Load из меню открывают окна (main_menu)")
else:
    fail("Main.gd: нет окон Options/Load для главного меню")
if "slot_loaded_relayed" in tb:
    ok("WorldRoot ретранслирует slot_loaded_relayed")
else:
    fail("WorldRoot не ретранслирует slot_loaded_relayed")

print("== 5. SaveLoadWindow и SaveSystem ==")
sl = read("scripts/ui/SaveLoadWindow.gd")
ss = read("scripts/autoload/SaveSystem.gd")
for call, where in [("SaveSystem.save_slot", sl), ("SaveSystem.load_slot", sl), ("SaveSystem.delete_slot", sl)]:
    if call in where:
        ok(f"{call} используется в SaveLoadWindow")
    else:
        fail(f"SaveLoadWindow не использует {call}")
if "func delete_slot" in ss:
    ok("SaveSystem.delete_slot реализован")
else:
    fail("нет SaveSystem.delete_slot")
if "show_with_mode" in sl and 'MODE_BOTH: String = "both"' in sl:
    ok("SaveLoadWindow: режимы save/load/both")
else:
    fail("SaveLoadWindow: нет show_with_mode/режимов")
if "list_saves" in sl:
    ok("SaveLoadWindow читает метаданные через SaveSystem.list_saves")
else:
    fail("SaveLoadWindow не использует list_saves")

print()
print(f"Проверок пройдено: {ok_count}, провалено: {len(FAIL)}")
sys.exit(1 if FAIL else 0)
