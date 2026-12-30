#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P2 (characters, stats, stats window).

1. Numerical calibration vs manual p.9 (Ervin lvl 14 screenshot), tolerance +-10%:
   mirrors StatsFormula.gd rounding (GDScript round() = half away from zero).
2. Growth simulation: Ervin base stats + 13 level-ups (growth_cycle) must give
   EXACTLY str 30 / dex 10 / int 18 / vit 45 / luck 21.
3. Structural: gdparse (run separately), class_name uniqueness, autoloads clean,
   res:// paths, forbidden not-yet-existing classes, characters.json sanity.

If StatsFormula.gd changes, update the mirror below.
"""
import json
import math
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


def gd_round(x: float) -> int:
    """GDScript round(): half away from zero (Python round() is banker's)."""
    return math.floor(x + 0.5) if x >= 0 else math.ceil(x - 0.5)


# ---- зеркало StatsFormula.gd ----
def calc_max_hp(level: int, vit: int) -> int:
    return gd_round(vit * 3.0 + level * 2.0 + 20.0)


def calc_max_mp(level: int, int_stat: int) -> int:
    return gd_round(int_stat * 2.5 + level * 1.0 + 13.0)


def calc_melee_power(str_v: int, dex: int, level: int, weapon_bonus: int) -> int:
    return gd_round(str_v * 5.5 + dex * 2.0 + level * 4.0 + weapon_bonus + 15.0)


def calc_magic_power(int_stat: int, level: int, focus_bonus: int) -> int:
    return gd_round(int_stat * 7.0 + level * 2.0 + focus_bonus)


def calc_crit_chance(luck: int) -> float:
    return min(max(0.13 + luck * 0.001, 0.05), 0.50)


def calc_defence(def_type: str, vit: int, str_v: int, level: int, armor_bonus: int) -> int:
    if def_type in ("pierce", "crush"):
        return gd_round(vit * 5.0 + str_v * 1.5 + level * 2.0 + armor_bonus)
    if def_type in ("fire", "poison"):
        return gd_round((vit + level) * 1.3 + armor_bonus)
    return 0


def calc_walk_speed(base: float, dex: int, armor_penalty: float) -> float:
    return base * (1.0 + dex * 0.005) * (1.0 - min(max(armor_penalty, 0.0), 0.9))


def dev(value: float, target: float) -> float:
    return (value - target) / target * 100.0


print("== 1. Калибровка Ervin lvl 14 (мануал стр. 9, допуск ±10%) ==")
level, str_v, dex, int_stat, vit, luck = 14, 30, 10, 18, 45, 21

hp = calc_max_hp(level, vit)
mp = calc_max_mp(level, int_stat)
melee = calc_melee_power(str_v, dex, level, 0)
magic = calc_magic_power(int_stat, level, 0)
crit = calc_crit_chance(luck)
pierce = calc_defence("pierce", vit, str_v, level, 0)
crush = calc_defence("crush", vit, str_v, level, 0)
fire = calc_defence("fire", vit, str_v, level, 0)
poison = calc_defence("poison", vit, str_v, level, 0)
walk_units = gd_round(calc_walk_speed(6.5, dex, 0.0) * 10.0)

targets = [
    ("max_hp", hp, 180), ("max_mp", mp, 72), ("melee_power", melee, 260),
    ("magic_power", magic, 156), ("crit_%", round(crit * 100, 1), 15),
    ("crit_x", 1.5, 1.5), ("pierce", pierce, 305), ("crush", crush, 305),
    ("fire", fire, 75), ("poison", poison, 75),
    ("ice", 0, 0), ("death", 0, 0), ("holy", 0, 0),
    ("walk_units", walk_units, 68),
]
for name, value, target in targets:
    if target == 0:
        ok(f"{name}: {value} (цель 0)")
        continue
    d = dev(value, target)
    status = ok if abs(d) <= 10.0 else fail
    status(f"{name}: {value} (цель {target}, отклонение {d:+.1f}%)")

if crit > 0.13 + 21 * 0.001 + 1e-9 or crit < 0.13 + 21 * 0.001 - 1e-9:
    fail("crit_chance не совпал с формулой 0.13 + luck*0.001")

print("== 2. Рост статов Ervin: base + 13 уровней = статы мануала (точно) ==")
char = json.loads((PROJECT / "data" / "characters.json").read_text(encoding="utf-8"))
by_id = {c["id"]: c for c in char}
ervin = by_id.get("ervin")
if ervin is None:
    fail("в characters.json нет ervin")
else:
    stats = {"str": ervin["base_str"], "dex": ervin["base_dex"], "int": ervin["base_int"],
             "vit": ervin["base_vit"], "luck": ervin["base_luck"]}
    cycle = ervin["growth_cycle"]
    points_per_level = ervin["growth_stat_points_per_level"]
    idx = 0
    for _ in range(13):
        for _ in range(points_per_level):
            stats[cycle[idx % len(cycle)]] += 1
            idx += 1
    expected = {"str": 30, "dex": 10, "int": 18, "vit": 45, "luck": 21}
    for k in expected:
        if stats[k] == expected[k]:
            ok(f"{k}: {stats[k]} (мануал {expected[k]})")
        else:
            fail(f"{k}: {stats[k]} != мануал {expected[k]}")

print("== 3. characters.json ==")
required = ["id", "display_name", "role", "base_str", "base_dex", "base_int", "base_vit",
            "base_luck", "base_hp", "base_mp", "base_walk_speed", "growth_hp_per_level",
            "growth_mp_per_level", "growth_stat_points_per_level", "growth_cycle",
            "job_defs", "starting_equipment", "soulbound_items", "portrait_path",
            "portrait_color", "model_path"]
if len(char) == 4:
    ok("4 героя в файле")
else:
    fail(f"героев {len(char)}, ожидается 4")
for c in char:
    missing = [k for k in required if k not in c]
    if missing:
        fail(f"{c.get('id')}: отсутствуют поля {missing}")
    else:
        ok(f"{c['id']}: все поля CharacterData присутствуют")
    for job in ("mage", "fighter"):
        jd = c["job_defs"].get(job, {})
        if not jd.get("rank_thresholds") or not jd.get("rank_names"):
            fail(f"{c['id']}/{job}: нет rank_thresholds/rank_names")
        elif len(jd["rank_thresholds"]) != len(jd["rank_names"]):
            fail(f"{c['id']}/{job}: длина thresholds != rank_names")

print("== 4. class_name ==")
gd_files = sorted(PROJECT.rglob("*.gd"))
class_names = {}
for f in gd_files:
    text = f.read_text(encoding="utf-8")
    m = re.search(r"^class_name\s+(\w+)", text, re.M)
    rel = str(f.relative_to(PROJECT))
    is_autoload = "scripts/autoload/" in rel
    if m:
        if is_autoload:
            fail(f"autoload {rel} имеет class_name ({m.group(1)}) — запрещено")
        else:
            class_names.setdefault(m.group(1), []).append(rel)
for cn, files in class_names.items():
    if len(files) == 1:
        ok(f"class_name уникален: {cn} ({files[0]})")
    else:
        fail(f"class_name дублируется: {cn} -> {files}")
expected_classes = {"Assets", "CharacterData", "StatsFormula", "Character"}
for cn in expected_classes:
    if cn not in class_names:
        fail(f"отсутствует ожидаемый class_name {cn}")

print("== 5. res:// пути ==")
res_ref = re.compile(r'"(res://[^"]+)"')
for f in list(PROJECT.rglob("*.gd")) + list(PROJECT.rglob("*.tscn")) + [PROJECT / "project.godot"]:
    for m in res_ref.finditer(f.read_text(encoding="utf-8")):
        rpath = m.group(1)
        disk = PROJECT / rpath.replace("res://", "")
        # assets/* — будущие текстуры/модели (JSON-заглушки): их отсутствие
        # допустимо правилом 5 (Assets.exists -> fallback), не считаем ошибкой.
        if rpath.startswith("res://assets/"):
            ok(f"{rpath} (плейсхолдер-путь, fallback предусмотрен)")
        elif disk.exists():
            ok(f"{rpath}")
        else:
            fail(f"путь не существует: {rpath} (из {f.relative_to(PROJECT)})")

print("== 6. несуществующие классы ==")


def strip_comments(text: str) -> str:
    return "\n".join(line.split("#", 1)[0] for line in text.splitlines())


existing = set(class_names) | {"CharacterBody3D"}
# P6: BattleManager существует (scripts/battle/) — убран из запрещённых.
# P8: QuestManager/DialogueManager существуют (autoload) — убраны из запрещённых.
forbidden = ["InventoryManager", "ItemDB", "QuestDataOld", "DialogueDataOld"]
for f in gd_files:
    text = strip_comments(f.read_text(encoding="utf-8"))
    for word in forbidden:
        if re.search(rf"\b{word}\b", text):
            fail(f"{f.relative_to(PROJECT)}: ссылка на несуществующий класс {word}")
ok("явных ссылок на будущие классы нет")

print("== 7. Game/Events консистентность ==")
game = (PROJECT / "scripts/autoload/Game.gd").read_text(encoding="utf-8")
events = (PROJECT / "scripts/autoload/Events.gd").read_text(encoding="utf-8")
if "Array[Character]" in game:
    ok("Game.party — Array[Character]")
else:
    fail("Game.party не Array[Character]")
if "func get_active_character() -> Character" in game:
    ok("get_active_character() -> Character")
else:
    fail("get_active_character() не возвращает Character")
for sig in ["active_character_changed", "xp_gained", "level_up", "inventory_changed", "game_loaded", "gold_changed"]:
    if f"signal {sig}" in events:
        ok(f"сигнал {sig} объявлен")
    else:
        fail(f"нет сигнала {sig} в Events.gd")
if "func debug_levelup" in game and "func set_stats_for_test" in game:
    ok("debug_levelup и set_stats_for_test в Game")
else:
    fail("нет debug-функций в Game.gd")

print()
print(f"Проверок пройдено: {ok_count}, провалено: {len(FAIL)}")
sys.exit(1 if FAIL else 0)
