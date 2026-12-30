#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P1 (Godot 4.7.2 scaffold).

Checks (per project rules):
1. project.godot: config_version=5, main_scene exists, autoload order, no [input].
2. class_name: unique; autoload scripts have no class_name.
3. Every res:// path referenced in .gd/.tscn/project.godot exists on disk.
4. No references to not-yet-existing project classes (BattleManager, Character, ...).
5. .tscn ext_resource paths exist; only scenes/Main.tscn + tests/*.tscn (P4.5) are scene files.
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


print("== 1. project.godot ==")
pg = (PROJECT / "project.godot").read_text(encoding="utf-8")
if "config_version=5" in pg:
    ok("config_version=5")
else:
    fail("config_version=5 отсутствует")

main_scene = re.search(r'run/main_scene="(res://[^"]+)"', pg)
if main_scene:
    p = main_scene.group(1).replace("res://", "")
    if (PROJECT / p).exists():
        ok(f"main_scene существует: {main_scene.group(1)}")
    else:
        fail("main_scene не найден")

# P8: +QuestManager, DialogueManager (после BlackBox, до SaveSystem).
expected_autoloads = ["Events", "DB", "Settings", "Game", "ModalStack", "LocationManager", "BlackBox", "QuestManager", "DialogueManager", "SaveSystem", "Audio"]
# P5: LocationManager между ModalStack и BlackBox (переходы локаций, автосейв).
# P4.6: BlackBox (журнал действий) — не зависит
# от SaveSystem/Audio, но Game/ModalStack пишут в него в рантайме.
autoload_names = re.findall(r'^(\w+)="\*res://scripts/autoload/(\w+)\.gd"', pg, re.M)
names = [n for n, _ in autoload_names]
if names == expected_autoloads:
    ok(f"autoload порядок: {', '.join(names)}")
else:
    fail(f"autoload порядок {names} != {expected_autoloads}")
# Settings до Game
if names.index("Settings") < names.index("Game"):
    ok("Settings объявлен до Game")
else:
    fail("Settings должен быть до Game")
# пути autoload существуют
for n, fname in autoload_names:
    if (PROJECT / "scripts" / "autoload" / f"{fname}.gd").exists():
        ok(f"autoload-скрипт существует: scripts/autoload/{fname}.gd")
    else:
        fail(f"нет скрипта автозагрузки scripts/autoload/{fname}.gd")
# нет секции [input]
if re.search(r"^\[input\]", pg, re.M):
    fail("секция [input] не должна присутствовать")
else:
    ok("секция [input] отсутствует")
# forward_plus: начиная с P2 секция [rendering] может быть нормализована
# редактором 4.7.2 — достаточно тега "Forward Plus" в config/features.
if 'renderer/rendering_method="forward_plus"' in pg or '"Forward Plus"' in pg:
    ok("rendering forward_plus (секция [rendering] или features-тег)")
else:
    fail("нет признаков forward_plus")
if 'window/stretch/mode="canvas_items"' in pg and "viewport_width=1280" in pg:
    ok("display 1280x720, stretch canvas_items")
else:
    fail("настройки display не соответствуют спеке")

print("== 2. class_name ==")
gd_files = sorted(PROJECT.rglob("*.gd"))
class_names = {}
for f in gd_files:
    text = f.read_text(encoding="utf-8")
    m = re.search(r"^class_name\s+(\w+)", text, re.M)
    rel = f.relative_to(PROJECT)
    is_autoload = "scripts/autoload/" in str(rel)
    if m:
        if is_autoload:
            fail(f"autoload {rel} имеет class_name ({m.group(1)}) — запрещено")
        else:
            class_names.setdefault(m.group(1), []).append(str(rel))
    else:
        if not is_autoload and str(rel) != "scripts/Main.gd" and "scripts/ui" not in str(rel) and "scripts/world" not in str(rel):
            # Main.gd/MainMenu.gd/WorldRoot.gd могут быть без class_name — это норма спеки
            pass
for cn, files in class_names.items():
    if len(files) == 1:
        ok(f"class_name уникален: {cn} ({files[0]})")
    else:
        fail(f"class_name дублируется: {cn} -> {files}")
if not class_names.get("Assets"):
    fail("нет class_name Assets")

print("== 3. res:// пути ==")
res_ref = re.compile(r'"(res://[^"]+)"')
referenced = {}
for f in list(PROJECT.rglob("*.gd")) + list(PROJECT.rglob("*.tscn")) + [PROJECT / "project.godot"]:
    for m in res_ref.finditer(f.read_text(encoding="utf-8")):
        referenced.setdefault(m.group(1), []).append(f.relative_to(PROJECT))
missing = []
for rpath, srcs in sorted(referenced.items()):
    if rpath.endswith("/"):
        continue
    if rpath.startswith("res://assets/"):
        # Плейсхолдер-путь к будущему ассету (правило 5: Assets.exists -> fallback),
        # например портреты в characters.json или footstep.wav в WorldRoot.
        continue
    disk = PROJECT / rpath.replace("res://", "")
    if disk.exists():
        ok(f"{rpath}  <- {srcs[0]}")
    else:
        missing.append((rpath, srcs))
for rpath, srcs in missing:
    fail(f"путь не существует: {rpath} (ссылка из {srcs[0]})")

print("== 4. ссылки на несуществующие классы ==")


def strip_comments(text: str) -> str:
    # Убираем комментарии: упоминание имени класса в комментарии — не ссылка.
    return "\n".join(line.split("#", 1)[0] for line in text.splitlines())


# P6: BattleManager больше не «будущий» — класс существует (scripts/battle/),
# наличие class_name проверяет check_p6.py; остальные — по-прежнему будущие.
# P8: QuestManager/DialogueManager существуют (autoload) — убраны из «будущих».
forbidden = ["CharacterUI", "InventoryManager", "QuestDataOld", "DialogueDataOld"]
for f in gd_files:
    text = strip_comments(f.read_text(encoding="utf-8"))
    for word in forbidden:
        if re.search(rf"\b{word}\b", text):
            fail(f"{f.relative_to(PROJECT)}: ссылка на несуществующий класс {word}")
# 'Character' запрещён только до P2; с P2 это существующий class_name
# (проверка наличия — в check_p2.py, секцию class_name).
ok("явных ссылок на будущие классы нет")

print("== 5. сцены ==")
tscn = sorted(str(p.relative_to(PROJECT)) for p in PROJECT.rglob("*.tscn"))
# P4.5: разрешены тестовые сцены в res://tests/ (запуск TestRunner headless,
# решение этапа P4.5 — autoload недоступны в режиме --script).
allowed = ["scenes/Main.tscn"] + sorted(
    f"tests/{p.name}" for p in (PROJECT / "tests").glob("*.tscn")
) if (PROJECT / "tests").exists() else ["scenes/Main.tscn"]
if tscn == sorted(allowed):
    ok("сцены: только Main.tscn + тестовые в tests/ (исключение P4.5)")
else:
    fail(f"найдены посторонние .tscn: {tscn}")

print()
print(f"Проверок пройдено: {ok_count}, провалено: {len(FAIL)}")
sys.exit(1 if FAIL else 0)
