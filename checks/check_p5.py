#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P5 (locations, day/night, maps,
compass, NPC, animals, autosave, BLOCK 0 bars).

1. gdparse over all .gd files (subprocess, gdtoolkit).
2. locations.json: castle+forest, exits -> existing ids, npc.dialogue_id ->
   dialogues.json, ground_items -> items.json, animals from SE list (p.4),
   map_position 0..1, builders valid, time_locked=false on P5.
3. Autoload order: LocationManager between ModalStack and BlackBox.
4. New modals (LocalMap/WorldMap/Dialogue): ModalStack.push + Esc gate
   top()==self + set_input_as_handled.
5. WorldRoot: single _unhandled_input, ModalStack gate BEFORE pause, F10/F11
   slot 2 with world rebuild, F12 +1 hour, interact priority chain.
6. DayNight formula mirror (python): 06:00 dawn, 12:00 noon, 23:00 night.
7. Animal wander: only Game.rng (determinism), test exists.
8. Autosave on enter_location only when not is_from_load; Game sets
   _loading_from_save in deserialize and clears in enter_location.
9. BLOCK 0: StatsWindow/PartyHUD step=0.0 (no ratio quantization), uniform
   64px value column, test_stats_ui.gd exists.
10. Traceability: docs/TRACEABILITY.md exists with manual page rows.
"""
import json
import math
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


def gd_round(x: float) -> int:
    return math.floor(x + 0.5) if x >= 0 else math.ceil(x - 0.5)


print("== 1. gdparse (gdtoolkit) по всем скриптам ==")
gd_files = sorted(PROJECT.rglob("*.gd"))
proc = subprocess.run(["gdparse"] + [str(f) for f in gd_files],
                      capture_output=True, text=True)
if proc.returncode == 0:
    ok(f"gdparse: {len(gd_files)} файлов разобраны без ошибок")
else:
    fail(f"gdparse вернул код {proc.returncode}: {proc.stdout[-400:]} {proc.stderr[-400:]}")

print("== 2. locations.json: структура и согласованность ==")
locs = json.loads((PROJECT / "data" / "locations.json").read_text(encoding="utf-8"))
dialogues = json.loads((PROJECT / "data" / "dialogues.json").read_text(encoding="utf-8"))
items = json.loads((PROJECT / "data" / "items.json").read_text(encoding="utf-8"))
items_ids = {it["id"] for it in items}
if set(locs.keys()) == {"castle", "forest"}:
    ok("2 локации: castle, forest")
else:
    fail(f"локации {set(locs.keys())} != {{castle, forest}}")
SE_ANIMALS = {"chicken", "dog", "rat", "mouse", "snake", "butterfly"}
for loc_id, loc in locs.items():
    for exit_def in loc.get("exits", []):
        if exit_def.get("to_location") in locs:
            ok(f"{loc_id}: exit -> {exit_def['to_location']} существует")
        else:
            fail(f"{loc_id}: exit -> {exit_def.get('to_location')} отсутствует")
    for npc in loc.get("npcs", []):
        if npc.get("dialogue_id") in dialogues:
            ok(f"{loc_id}: npc {npc.get('id')} -> dialogue {npc.get('dialogue_id')}")
        else:
            fail(f"{loc_id}: npc {npc.get('id')} -> dialogue {npc.get('dialogue_id')} отсутствует")
    for animal in loc.get("animals", []):
        t = animal.get("type", "")
        if t in SE_ANIMALS:
            ok(f"{loc_id}: животное '{t}' из списка SE (мануал p.4)")
        else:
            fail(f"{loc_id}: животное '{t}' вне списка SE")
        if len(animal.get("positions", [])) == animal.get("count", 0):
            ok(f"{loc_id}: '{t}' count == positions")
        else:
            fail(f"{loc_id}: '{t}' count != positions")
    for gi in loc.get("ground_items", []):
        if gi.get("item_id") in items_ids:
            ok(f"{loc_id}: ground item {gi['item_id']} существует")
        else:
            fail(f"{loc_id}: ground item {gi.get('item_id')} отсутствует в items.json")
    mp = loc.get("map_position", [-1, -1])
    if 0.0 <= mp[0] <= 1.0 and 0.0 <= mp[1] <= 1.0:
        ok(f"{loc_id}: map_position в 0..1")
    else:
        fail(f"{loc_id}: map_position {mp} вне 0..1")
    if loc.get("builder") in ("castle", "forest"):
        ok(f"{loc_id}: builder={loc['builder']}")
    else:
        fail(f"{loc_id}: builder={loc.get('builder')}")
    if loc.get("time_locked") is False:
        ok(f"{loc_id}: time_locked=false (P5)")
    else:
        fail(f"{loc_id}: time_locked != false")
    if loc.get("spawn_point"):
        ok(f"{loc_id}: spawn_point задан")
    else:
        fail(f"{loc_id}: spawn_point пуст")
castle = locs["castle"]
# P7: в замке 4 NPC (стражник, торговец Elena, маг Orlof, алхимик Mira).
if len(castle.get("npcs", [])) == 4:
    ok("castle: 4 NPC (стражник + торговец + маг + алхимик — P7)")
else:
    fail(f"castle: npcs={len(castle.get('npcs', []))} != 4")
if len(castle.get("landmarks", [])) >= 25:
    ok(f"castle: {len(castle['landmarks'])} landmarks (стены/башни/донжон/знамёна/фонари/деревья/трава)")
else:
    fail(f"castle: landmarks {len(castle.get('landmarks', []))} < 25")
lamp_count = sum(1 for lm in castle["landmarks"] if lm.get("type") == "lamp")
if 6 <= lamp_count <= 8:
    ok(f"castle: фонарей {lamp_count} (6-8 по промпту)")
else:
    fail(f"castle: фонарей {lamp_count} вне 6-8")
forest = locs["forest"]
trees = sum(1 for lm in forest["landmarks"] if lm.get("type") == "tree")
if 10 <= trees <= 15:
    ok(f"forest: деревьев {trees} (10-15)")
else:
    fail(f"forest: деревьев {trees} вне 10-15")

print("== 3. Autoload порядок (P5) ==")
pg = read("project.godot")
names = re.findall(r'^(\w+)="\*res://scripts/autoload/(\w+)\.gd"', pg, re.M)
# P8: +QuestManager, DialogueManager (после BlackBox, до SaveSystem).
expected = ["Events", "DB", "Settings", "Game", "ModalStack", "LocationManager",
            "BlackBox", "QuestManager", "DialogueManager", "SaveSystem", "Audio"]
got = [n for n, _ in names]
if got == expected:
    ok(f"autoload порядок: {', '.join(got)}")
else:
    fail(f"autoload порядок {got} != {expected}")
if names and names[5][0] == "LocationManager":
    ok("LocationManager пятый (после ModalStack, до BlackBox)")
else:
    fail("LocationManager не на 5-й позиции")

print("== 4. Новые модальные окна (LocalMap/WorldMap/Dialogue) ==")
for path, layer, action in [
        ("scripts/ui/LocalMapWindow.gd", 40, "local_map"),
        ("scripts/ui/WorldMapWindow.gd", 40, "world_map"),
        ("scripts/ui/DialogueWindow.gd", 41, "pause")]:
    src = read(path)
    # P8: окна переведены на const LAYER (layer = LAYER) — принимаем оба стиля.
    if f"layer = {layer}" in src or f"const LAYER: int = {layer}" in src:
        ok(f"{path}: layer {layer}")
    else:
        fail(f"{path}: нет layer {layer}")
    if "ModalStack.push(" in src or "ModalStack" in src and "pop()" in src:
        ok(f"{path}: регистрация в ModalStack")
    else:
        fail(f"{path}: нет ModalStack")
    if "ModalStack.top() != self" in src:
        ok(f"{path}: Esc-гейт top()==self")
    else:
        fail(f"{path}: нет гейта top()==self")
    if "set_input_as_handled()" in src:
        ok(f"{path}: set_input_as_handled")
    else:
        fail(f"{path}: нет set_input_as_handled")
    if f'is_action_pressed("{action}")' in src:
        ok(f"{path}: закрывается по {action}/pause")
    else:
        fail(f"{path}: нет обработки {action}")
wr = read("scripts/world/WorldRoot.gd")
for token in ["_open_local_map_window", "_open_world_map_window",
              "LocalMapWindow.new()", "WorldMapWindow.new()", "DialogueWindow.new()"]:
    if token in wr:
        ok(f"WorldRoot: {token}")
    else:
        fail(f"WorldRoot: нет {token}")

print("== 5. WorldRoot: иерархия Esc, отладка, интеракция ==")
# Гейт ModalStack ДО обработки pause (не перехватывает Esc при открытом окне).
gate_pos = wr.find("if ModalStack.is_any_open():")
pause_pos = wr.find('event.is_action_pressed("pause")')
if 0 < gate_pos < pause_pos:
    ok("WorldRoot: гейт ModalStack.is_any_open() до обработки pause")
else:
    fail("WorldRoot: гейт ModalStack не до pause")
for token in ['is_action_pressed("debug_save")', 'save_slot(2)',
              'is_action_pressed("debug_load")', 'load_slot(2)',
              'enter_location(Game.current_location, true)',
              'is_action_pressed("debug_add_hour")', "advance_time(60)",
              'TIME_SCALE_SECONDS_PER_GAME_MINUTE: float = 1.0']:
    if token in wr:
        ok(f"WorldRoot: {token}")
    else:
        fail(f"WorldRoot: нет {token}")
chain = wr.find("nearest_npc") < wr.find("nearest_exit") < wr.find("_try_pickup") < wr.find("nearest_animal")
if chain and "func _try_interact" in wr:
    ok("WorldRoot: интеракция E — приоритет NPC -> выход -> предмет -> животное")
else:
    fail("WorldRoot: цепочка интеракции сломана или не в порядке")
if not (PROJECT / "scripts/world/TestBoot.gd").exists():
    ok("TestBoot.gd удалён, наследие в WorldRoot")
else:
    fail("TestBoot.gd ещё существует")
if 'res://scripts/world/WorldRoot.gd' in read("scripts/Main.gd"):
    ok("Main.gd грузит WorldRoot")
else:
    fail("Main.gd не грузит WorldRoot")

print("== 6. DayNight: зеркальные формулы ==")


def day_progress(minutes: int) -> float:
    return max(0.0, min(1.0, (minutes / 1440.0 - 0.25) / 0.5))


def is_night(minutes: int) -> bool:
    return (minutes // 60) % 24 < 6 or (minutes // 60) % 24 >= 19


def sun_energy(minutes: int) -> float:
    if is_night(minutes):
        return 0.15
    return 0.8 + 0.2 * math.sin(math.pi * day_progress(minutes))


def sun_rot_deg(minutes: int) -> float:
    return -(20.0 + 70.0 * math.sin(math.pi * day_progress(minutes)))


cases = [(360, 0.8, -20.0), (720, 1.0, -90.0), (1080, 0.8, -20.0), (1380, 0.15, -20.0)]
for minutes, energy, rot in cases:
    e, r = sun_energy(minutes), sun_rot_deg(minutes)
    if abs(e - energy) < 0.01 and abs(r - rot) < 0.5:
        ok(f"формулы {minutes // 60:02d}:00 -> energy {e:.2f}, rot {r:.1f}°")
    else:
        fail(f"формулы {minutes // 60:02d}:00 -> energy {e:.3f} rot {r:.1f}° != ожиданию")
dn = read("scripts/world/DayNight.gd")
if "is_night_time" in dn and "Game.DAWN_HOUR" in dn:
    ok("DayNight: чистые функции времени (is_night_time), пороги из Game")
else:
    fail("DayNight: формулы не чистые (читают Game.is_night?)")

print("== 7. Animal: детерминизм блуждания ==")
animal = read("scripts/world/Animal.gd")
if "Game.rng." in animal:
    ok("Animal: выбор направления через Game.rng")
else:
    fail("Animal: нет Game.rng")
if not re.search(r"(?<![.\w])(randf|randi|randomize)\s*\(", animal.split("#")[-1]):
    pass  # глобальный randf уже отсечён check_rand.py — здесь не дублируем
if "seed 12345 дважды" in (PROJECT / "tests/test_p5_npc_animals.gd").read_text(encoding="utf-8"):
    ok("test_p5_npc_animals: детерминизм блуждания проверяется")
else:
    fail("test_p5_npc_animals: нет проверки детерминизма")

print("== 8. Autosave: при входе, не при загрузке ==")
lm = read("scripts/autoload/LocationManager.gd")
m = re.search(r"if not is_from_load:\s*\n\s*if SaveSystem\.autosave\(\):", lm)
if m:
    ok("LocationManager: autosave только при is_from_load == false")
else:
    fail("LocationManager: autosave не гейтится флагом загрузки")
# P13: advance_time(travel_minutes) — 10 по умолчанию (fast travel передаёт 240);
# гейт is_from_load прежний.
if re.search(r"if not is_from_load:\s*\n\s*Game\.advance_time\((?:10|travel_minutes)\)", lm):
    ok("LocationManager: +10 минут только на реальный переход (не на load)")
else:
    fail("LocationManager: advance_time(10) не гейтится флагом загрузки")
g = read("scripts/autoload/Game.gd")
if "_loading_from_save = true" in g.split("func deserialize")[1].split("func ")[0]:
    ok("Game.deserialize: ставит _loading_from_save")
else:
    fail("Game.deserialize: не ставит _loading_from_save")
if "Game._loading_from_save = false" in lm:
    ok("LocationManager.enter_location: гасит флаг загрузки")
else:
    fail("LocationManager.enter_location: не гасит флаг загрузки")
if '"unlocked_locations"' in g and "sync_from_flags" in g:
    ok("Game: unlocked_locations в world_flags + sync_from_flags в new_game/deserialize")
else:
    fail("Game: открытые локации не в world_flags")
if "LocationManager.serialize_state()" not in g.split("func serialize")[1].split("func ")[0]:
    ok("Game.serialize: НЕ вызывает serialize_state (защита от затирания флагов — баг, пойманный тестом фикстур)")
else:
    fail("Game.serialize: опасный вызов serialize_state")

print("== 9. BLOCK 0: бары HP/Mana ==")
sw = read("scripts/ui/StatsWindow.gd")
ph = read("scripts/ui/PartyHUD.gd")
if "bar.step = 0.0" in sw and "bar.step = 0.0" in ph:
    ok("StatsWindow + PartyHUD: ProgressBar.step=0 (без квантования ratio)")
else:
    fail("бары: нет step=0")
if sw.count("custom_minimum_size = Vector2(64.0, 0.0)") >= 3:
    ok("StatsWindow: фиксированная ширина значений 64px (единая геометрия баров)")
else:
    fail("StatsWindow: нет фиксированной ширины значений")
if (PROJECT / "tests/test_stats_ui.gd").exists():
    ok("test_stats_ui.gd существует (BLOCK 0)")
else:
    fail("test_stats_ui.gd отсутствует")
if "ui.stats_bar_sync" in sw:
    ok("BlackBox: точка ui.stats_bar_sync")
else:
    fail("BlackBox: нет ui.stats_bar_sync")

print("== 10. Прочее (пункты приёмки) ==")
st = read("scripts/autoload/Settings.gd")
if '_define_action("debug_add_hour", [_key(KEY_F12)])' in st:
    ok("Settings: F12 debug_add_hour зарегистрирован")
else:
    fail("Settings: нет F12")
compass = read("scripts/ui/Compass.gd")
if "func heading()" in compass and "func marker_offset(" in compass:
    ok("Compass: heading/marker_offset (тестируемые функции)")
else:
    fail("Compass: нет тестируемых функций")
if '"Rusty sword"' in json.dumps(items):
    ok("items.json: 'Rusty sword' (минор приёмки P4.6)")
else:
    fail("items.json: остался 'Sword, rusty'")
inv = read("scripts/ui/InventoryWindow.gd")
if "anchor_pos: Vector2 = Vector2(-1, -1)" in inv:
    ok("InventoryWindow: RMB-меню привязывается к ячейке (anchor)")
else:
    fail("InventoryWindow: RMB-меню без привязки к ячейке")
tr = PROJECT / "docs/TRACEABILITY.md"
if tr.exists() and tr.read_text(encoding="utf-8").count("|") > 40:
    ok("docs/TRACEABILITY.md: матрица мануал->код->тест существует")
else:
    fail("docs/TRACEABILITY.md отсутствует или пуста")
for doc in ["STATUS.md", "PROJECT_MAP.md", "ACCEPTANCE.md", "CHANGELOG.md", "ANTI_PATTERNS.md"]:
    d = PROJECT / "docs" / doc
    if d.exists() and "P5" in d.read_text(encoding="utf-8"):
        ok(f"docs/{doc}: раздел P5")
    else:
        fail(f"docs/{doc}: нет раздела P5")

print("")
print(f"Итог: {ok_count} проверок пройдено, {len(FAIL)} провалено")
if FAIL:
    for f in FAIL:
        print(f"  * {f}")
    sys.exit(1)
sys.exit(0)
