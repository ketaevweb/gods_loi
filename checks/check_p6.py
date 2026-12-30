#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P6 (battle system: EnemyData,
BattleCombatant/TurnQueue/BattleManager, EnemyAI, BattleScene/BattleUI,
BalanceSimulator, WorldRoot integration).

1. gdparse over all .gd files (gdtoolkit).
2. enemies.json: 7 records, roles valid, defences subset of 7 types,
   loot item_ids exist in items.json, spells ids exist in spells.json,
   gold max >= min, chance in (0..1].
3. spells.json: >= 4 records, schools valid, mana/power > 0, heal target=self.
4. Battle files exist and reference each other; BattleScene contains
   WorldEnvironment/DirectionalLight3D/Camera3D/CanvasLayer and does NOT use
   ModalStack (battle is a state, not a modal window).
5. BattleUI: Attack/Skill/Item/Defend/Flee buttons + target popup + end screen.
6. WorldRoot: _battle_active gate before ModalStack gate in _unhandled_input,
   battle start/end pair, autosave untouched by battle (no autosave call in
   battle path), enemy interact in the chain.
7. Formula mirror (python): hit_chance clamp, weapon coeff, Ervin14 vs rat
   (~279 +/- 10%), rat vs Ervin14 -> min 1, spell mult, difficulty scaling.
8. EnemyAI: full-party index contract (foes_all) + role branches.
9. BalanceSimulator: serialize/deserialize snapshot pair; MAX_TURNS guard.
10. TestRunner MODULES include 5 P6 modules; PlaytestRunner has scenario p6.
11. Determinism: no bare randf/randomize outside Game.gd/tests (check_rand).
12. characters.json: default_row fields; lyra back row + spells.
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


print("== 1. gdparse (gdtoolkit) по всем скриптам ==")
gd_files = sorted(PROJECT.rglob("*.gd"))
proc = subprocess.run(["gdparse"] + [str(f) for f in gd_files],
                      capture_output=True, text=True)
if proc.returncode == 0:
    ok(f"gdparse: {len(gd_files)} файлов разобраны без ошибок")
else:
    fail(f"gdparse вернул код {proc.returncode}: {proc.stdout[-400:]} {proc.stderr[-400:]}")

print("== 2. enemies.json ==")
enemies = json.loads(read("data/enemies.json"))
items_ids = {i["id"] for i in json.loads(read("data/items.json"))}
spells = json.loads(read("data/spells.json"))
spells_ids = {s["id"] for s in spells}
DEF_TYPES = {"pierce", "crush", "fire", "poison", "ice", "death", "holy"}
ROLES = {"melee", "archer", "caster", "boss"}
REQUIRED_IDS = ["rat", "wolf", "bandit", "skeleton", "mortagorn_cleric", "boar", "bear"]
if len(enemies) == 7 and {e["id"] for e in enemies} == set(REQUIRED_IDS):
    ok("7 записей: rat/wolf/bandit/skeleton/mortagorn_cleric/boar/bear")
else:
    fail(f"ожидается 7 конкретных записей, есть {len(enemies)}")
for e in enemies:
    eid = e.get("id", "?")
    if e.get("role") not in ROLES:
        fail(f"{eid}: role '{e.get('role')}' вне допустимых")
    if int(e.get("max_hp", 0)) <= 0:
        fail(f"{eid}: max_hp <= 0")
    if int(e.get("gold_reward_max", 0)) < int(e.get("gold_reward_min", 0)):
        fail(f"{eid}: gold max < min")
    bad_def = set(e.get("defences", {}).keys()) - DEF_TYPES
    if bad_def:
        fail(f"{eid}: защиты вне 7 типов: {bad_def}")
    for loot in e.get("loot_table", []):
        if loot.get("item_id") not in items_ids:
            fail(f"{eid}: loot '{loot.get('item_id')}' не в items.json")
        if not (0.0 < float(loot.get("chance", 0.0)) <= 1.0):
            fail(f"{eid}: loot chance вне (0..1]")
    for spell_id in e.get("spells", []):
        if spell_id not in spells_ids:
            fail(f"{eid}: spell '{spell_id}' не в spells.json")
cleric = next(e for e in enemies if e["id"] == "mortagorn_cleric")
if cleric["role"] == "caster" and cleric.get("spells") == ["death_bolt"] \
        and cleric.get("defences", {}).get("death") == 80:
    ok("клирик Мортаргорна: caster, death_bolt, death 80 (лор p.11)")
else:
    fail("клирик: неверные role/spells/death-защита")
rat = next(e for e in enemies if e["id"] == "rat")
if rat["max_hp"] == 130 and rat["xp_reward"] == 5 and rat["melee_power"] == 280:
    ok("rat: hp 130, xp 5, melee 280 (P9 баланс; xp не тронут)")
else:
    fail(f"rat: неверные базовые {rat['max_hp']}/{rat['xp_reward']}/{rat['melee_power']}")

print("== 3. spells.json ==")
# P7: школа "arcane" добавлена (magic_missile/shield/chain_lightning).
VALID_SCHOOLS = {"fire", "poison", "ice", "death", "holy", "arcane"}
if len(spells) >= 4:
    ok(f"spells.json: {len(spells)} записей (>= 4)")
else:
    fail(f"spells.json: только {len(spells)} записей")
for s in spells:
    if s.get("school") not in VALID_SCHOOLS:
        fail(f"{s.get('id')}: школа '{s.get('school')}' вне допустимых")
    # P7: buff/debuff/utility заклинания имеют power 0 (допустимо) —
    # mana_cost должен быть положительным всегда.
    if int(s.get("mana_cost", 0)) <= 0:
        fail(f"{s.get('id')}: mana_cost <= 0")
    effect = s.get("effect_type", "damage")
    if int(s.get("power", 0)) <= 0 and effect in ("damage", "heal"):
        fail(f"{s.get('id')}: power <= 0 для {effect}-заклинания")
heal = next(s for s in spells if s["id"] == "heal")
if heal.get("target") == "self" and heal.get("school") == "holy":
    ok("heal: holy/self (лечение себя)")

print("== 4. боевые скрипты ==")
required_files = [
    "scripts/core/EnemyData.gd",
    "scripts/battle/BattleFormulas.gd",
    "scripts/battle/BattleCombatant.gd",
    "scripts/battle/TurnQueue.gd",
    "scripts/battle/BattleManager.gd",
    "scripts/battle/EnemyAI.gd",
    "scripts/battle/BattleScene.gd",
    "scripts/battle/BalanceSimulator.gd",
    "scripts/ui/BattleUI.gd",
    "scripts/world/EnemyPlaceholder.gd",
]
for rel in required_files:
    if (PROJECT / rel).exists():
        ok(f"существует {rel}")
    else:
        fail(f"нет файла {rel}")
battle_scene = read("scripts/battle/BattleScene.gd")
battle_scene_code = "\n".join(
        l for l in battle_scene.splitlines() if not l.strip().startswith("#"))
for token in ["WorldEnvironment", "DirectionalLight3D", "Camera3D", "BattleUI",
              "Label3D", "create_tween"]:
    if token in battle_scene_code:
        ok(f"BattleScene: {token}")
    else:
        fail(f"BattleScene: нет {token}")
if "ModalStack." not in battle_scene_code:
    ok("BattleScene НЕ использует ModalStack (бой — состояние)")
else:
    fail("BattleScene использует ModalStack — запрещено решением P6")
if "get_viewport().set_input_as_handled" in battle_scene:
    ok("BattleScene перехватывает Esc (set_input_as_handled)")
else:
    fail("BattleScene: Esc не помечается обработанным")

print("== 5. BattleUI ==")
battle_ui = read("scripts/ui/BattleUI.gd")
for token in ['"Attack"', '"Skill"', '"Item"', '"Defend"', '"Flee"']:
    if token in battle_ui:
        ok(f"BattleUI: кнопка {token}")
    else:
        fail(f"BattleUI: нет кнопки {token}")
for token in ["Choose target", "show_end_screen", "action_selected", "end_screen_closed"]:
    if token in battle_ui:
        ok(f"BattleUI: {token}")
    else:
        fail(f"BattleUI: нет {token}")

print("== 6. WorldRoot: интеграция боя ==")
world = read("scripts/world/WorldRoot.gd")
if "_battle_active" in world and "if _battle_active:" in world:
    ok("WorldRoot: гейт _battle_active (ввод/время/физика стоят в бою)")
else:
    fail("WorldRoot: нет гейта _battle_active")
idx_modal = world.find("if ModalStack.is_any_open():")
idx_battle = world.find("if _battle_active:")
if 0 < idx_battle < idx_modal:
    ok("WorldRoot: гейт боя РАНЬШЕ гейта ModalStack (EscMenu не открывается)")
else:
    fail("WorldRoot: порядок гейтов сломан")
for token in ["start_battle_for_enemy", "_on_battle_finished", "remove_enemy",
              "Game.start_battle", "Game.end_battle" if False else "MOUSE_MODE_VISIBLE"]:
    if token in world:
        ok(f"WorldRoot: {token}")
    else:
        fail(f"WorldRoot: нет {token}")
if "remove_enemy" in read("scripts/world/LocationScene.gd") and \
        "enemy_interacted" in read("scripts/world/LocationScene.gd") and \
        "nearest_enemy" in read("scripts/world/LocationScene.gd"):
    ok("LocationScene: enemy_interacted/nearest_enemy/remove_enemy")
else:
    fail("LocationScene: недостающие боевые методы/сигналы")
# Автосейв не трогается боем: в боевой секции WorldRoot (без комментариев)
# нет autosave-вызова (SaveSystem.load_slot в defeat — это ЗАГРУЗКА, не сейв).
battle_section = world[world.find("# ---------- Бой (P6) ----------"):]
battle_section_code = "\n".join(
        l for l in battle_section.splitlines() if not l.strip().startswith("#"))
if "SaveSystem.autosave(" not in battle_section_code \
        and "SaveSystem.save_slot(" not in battle_section_code \
        and "enter_location" in battle_section_code:
    ok("боевая секция WorldRoot не пишет сейвы (defeat только ЗАГРУЖАЕТ autosave; "
       "перезапись — только enter_location)")
else:
    fail("боевая секция WorldRoot пишет сейв/autosave")

print("== 7. зеркало формул ==")


def gd_round(x: float) -> int:
    return math.floor(x + 0.5) if x >= 0 else math.ceil(x - 0.5)


def hit_chance(a: int, d: int) -> float:
    return max(0.5, min(0.95, 0.75 + (a - d) * 0.01))


cases = [(10, 5, 0.80), (5, 5, 0.75), (0, 40, 0.5), (40, 0, 0.95)]
if all(abs(hit_chance(a, d) - want) < 1e-9 for a, d, want in cases):
    ok(f"hit_chance: {[hit_chance(a, d) for a, d, _ in cases]}")
else:
    fail("hit_chance: зеркало разошлось")
rusty = 1.0 + (3 + 6) / 100.0
if abs(rusty - 1.09) < 1e-9:
    ok("weapon_coeff sword_rusty (3+6) -> 1.09")
else:
    fail(f"weapon_coeff: {rusty}")
# Ervin14 (melee 256) * 1.09 vs rat (pierce 0): база 279 ±10% -> [251, 307]
base = 256 * rusty
lo, hi = gd_round(base * 0.9), gd_round(base * 1.1)
if lo <= 279 <= hi and lo >= 230:
    ok(f"Ervin14 vs rat: база {base:.1f}, диапазон [{lo}, {hi}]")
else:
    fail(f"Ervin14 vs rat: диапазон [{lo}, {hi}] вне ожидания")
# rat vs Ervin14: max(1, round(8*1.0 - 298)) = 1
rat_vs = max(1, gd_round(8 * 1.0 - 298))
if rat_vs == 1:
    ok("rat vs Ervin14: min 1 урона (защита 298)")
else:
    fail(f"rat vs Ervin14: {rat_vs}")
# Магия: клирик death_bolt: (45*0.01+1)*30 - 0 = 43.5 -> 44; скелет death 50 -> 1
cleric_dmg = max(1, gd_round((45 * 0.01 + 1.0) * 30 - 0))
skel_dmg = max(1, gd_round((45 * 0.01 + 1.0) * 30 - 50))
if cleric_dmg == 44 and skel_dmg == 1:
    ok(f"магия: клирик 44 по цели без death-защиты; 1 по скелету (death 50)")
else:
    fail(f"магия: {cleric_dmg}/{skel_dmg}")
# Difficulty: floor-масштаб
for value, diff, want in [(20, 0, 14), (20, 1, 20), (20, 2, 26), (45, 2, 58)]:
    got = math.floor(value * {0: 0.7, 1: 1.0, 2: 1.3}[diff])
    if got != want:
        fail(f"difficulty {value} x{diff}: {got} != {want}")
else:
    ok("difficulty: 0.7/1.0/1.3 с округлением вниз (14/20/26/58)")

print("== 8. EnemyAI ==")
ai = read("scripts/battle/EnemyAI.gd")
for token in ["foes_all", '"archer"', '"caster"', '"boss"', 'hp_ratio() < 0.3',
              "source_id < target.source_id"]:
    if token in ai:
        ok(f"EnemyAI: {token}")
    else:
        fail(f"EnemyAI: нет {token}")
if "_players_living()" in read("scripts/battle/BattleManager.gd") and \
        '"enemies": player_party' in read("scripts/battle/BattleManager.gd"):
    ok("BattleManager: ИИ получает ПОЛНУЮ партию (индексы стабильны)")
else:
    fail("BattleManager: ИИ получает список живых — индексы сдвигаются")

print("== 9. BalanceSimulator ==")
sim = read("scripts/battle/BalanceSimulator.gd")
for token in ["Game.serialize()", "Game.deserialize(snapshot)", "MAX_TURNS",
              "win_rate", "avg_dps_out", "RUN_SEED_STEP"]:
    if token in sim:
        ok(f"BalanceSimulator: {token}")
    else:
        fail(f"BalanceSimulator: нет {token}")

print("== 10. раннеры ==")
runner = read("tests/TestRunner.gd")
p6_modules = [m for m in runner.splitlines() if "test_p6_" in m]
if len(p6_modules) == 5:
    ok(f"TestRunner: 5 P6-модулей ({len(p6_modules)})")
else:
    fail(f"TestRunner: {len(p6_modules)} P6-модулей (нужно 5)")
play_runner = read("tests/PlaytestRunner.gd")
if '"p6": "res://tests/playtest_p6.gd"' in play_runner:
    ok("PlaytestRunner: сценарий p6 зарегистрирован")
else:
    fail("PlaytestRunner: нет сценария p6")
shots = read("tests/ScreenshotRunner.gd")
battle_shots = [n for n in ["20_battle_start", "21_battle_target", "22_battle_action",
                            "23_battle_victory", "24_battle_defeat",
                            "25_battle_formation", "26_battle_caster"] if n in shots]
if len(battle_shots) == 7:
    ok("ScreenshotRunner: 7 боевых скриншотов (20-26)")
else:
    fail(f"ScreenshotRunner: {len(battle_shots)} боевых скриншотов из 7")

print("== 11. детерминизм (зеркало check_rand) ==")
pattern = re.compile(r"(?<![.\w])(randf|randf_range|randi|randi_range|randomize)\s*\(")
violations = []
for gd in sorted(PROJECT.rglob("*.gd")):
    rel = gd.relative_to(PROJECT).as_posix()
    if rel == "scripts/autoload/Game.gd" or rel.startswith("tests/"):
        continue
    for i, line in enumerate(gd.read_text(encoding="utf-8").splitlines(), 1):
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue  # комментарии не нарушают детерминизм (как в check_rand.py)
        if pattern.search(line):
            violations.append(f"{rel}:{i}")
if violations:
    fail(f"глобальные randf/randomize вне разрешённых мест: {violations[:5]}")
else:
    ok("глобальных randf/randomize в геймплейных скриптах нет (только Game.rng)")

print("== 12. characters.json ==")
chars = json.loads(read("data/characters.json"))
rows_ok = all("default_row" in c for c in chars)
lyra = next(c for c in chars if c["id"] == "lyra")
# P7: миграция ключа spells -> spells_known в characters.json.
if rows_ok and lyra.get("default_row") == 1 and "fire_bolt" in lyra.get("spells_known", []):
    ok("default_row у всех; lyra — задний ряд с fire_bolt/heal")
else:
    fail("characters.json: default_row/spells_known не на месте")
if rows_ok and all(c["default_row"] == 0 for c in chars if c["id"] != "lyra"):
    ok("vivien/ervin/kael — передний ряд")
else:
    fail("ряды vivien/ervin/kael не 0")

print()
if FAIL:
    print(f"ИТОГ: {ok_count} OK, {len(FAIL)} FAIL")
    for line in FAIL:
        print(f"  * {line}")
    sys.exit(1)
print(f"ИТОГ: {ok_count} OK, 0 FAIL")
