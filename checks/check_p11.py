#!/usr/bin/env python3
"""Self-check P11 (боевая система 2.0). Компакт: gdparse, abilities.json,
job_archer, BattleCombatant/BattleManager/EnemyAI P11-маркеры, speed/auto,
BBCode-лог, туториал, чекеры P1-P10."""
import subprocess
import sys
from pathlib import Path

_here = Path(__file__).resolve().parent
PROJECT = _here.parent if (_here.parent / "project.godot").is_file() else Path("/home/z/my-project/gods-loi-remake")
FAIL = []
ok_count = 0


def ok(msg):
    global ok_count
    ok_count += 1
    print(f"  OK   {msg}")


def fail(msg):
    FAIL.append(msg)
    print(f"  FAIL {msg}")


def read(rel):
    return (PROJECT / rel).read_text(encoding="utf-8")


print("== 1. gdparse ==")
gd_files = sorted(PROJECT.rglob("*.gd"))
proc = subprocess.run(["gdparse"] + [str(f) for f in gd_files], capture_output=True, text=True)
if proc.returncode == 0:
    ok(f"gdparse: {len(gd_files)} файлов")
else:
    fail(f"gdparse: {proc.stderr[-300:]}")

print("== 2. abilities.json ==")
import json
ab = json.loads(read("data/abilities.json"))
if len(ab) == 10:
    ok("10 способностей")
else:
    fail(f"abilities.json: {len(ab)} записей != 10")
ids = {a["id"] for a in ab}
for need in ["power_strike", "cleave", "taunt", "shield_wall", "second_wind",
             "arcane_surge", "mana_shield", "aimed_shot", "volley", "evasion"]:
    if need in ids:
        ok(f"ability {need}")
    else:
        fail(f"нет ability {need}")

print("== 3. job_archer ==")
chars = json.loads(read("data/characters.json"))
kael = next(c for c in chars if c["id"] == "kael")
lyra = next(c for c in chars if c["id"] == "lyra")
if "archer" in kael.get("job_defs", {}):
    ok("kael: job_archer")
else:
    fail("kael: нет archer")
if "archer" in lyra.get("job_defs", {}):
    ok("lyra: job_archer (Apprentice)")
else:
    fail("lyra: нет archer")
ch = read("scripts/core/Character.gd")
for token in ["func known_abilities", "func job_rank", "func archer_rank", '"archer"']:
    if token in ch:
        ok(f"Character: {token}")
    else:
        fail(f"Character: нет {token}")

print("== 4. Бой: abilities/stun/surge/dodge ==")
bc = read("scripts/battle/BattleCombatant.gd")
for token in ["func can_use_ability", "func set_ability_cooldown", "func start_turn_cooldowns",
              "func is_stunned", "func is_silenced", "func has_taunt", "func has_evasion",
              '"bleeding"', '"regeneration"', '"mana_shield"', '"shield_wall"']:
    if token in bc:
        ok(f"BattleCombatant: {token}")
    else:
        fail(f"BattleCombatant: нет {token}")
bm = read("scripts/battle/BattleManager.gd")
for token in ['"ability":', "func _perform_ability", "func _apply_arcane_surge",
              "battle.stun_skip", "func _ability_damage", "func _living_foes_of"]:
    if token in bm:
        ok(f"BattleManager: {token}")
    else:
        fail(f"BattleManager: нет {token}")
ai = read("scripts/battle/EnemyAI.gd")
if "is_silenced()" in ai and "has_taunt()" in ai:
    ok("EnemyAI: silence fallback + taunt")
else:
    fail("EnemyAI: нет silence/taunt")
bf = read("scripts/battle/BattleFormulas.gd")
if "hit_chance_tactical" in bf and "0.15" in bf and "0.30" in bf:
    ok("BattleFormulas: hit_chance_tactical (back-row -0.15, evasion -0.30)")
else:
    fail("BattleFormulas: нет тактического шанса")

print("== 5. UI: способности/авто/лог/превью/скорость ==")
ui = read("scripts/ui/BattleUI.gd")
for token in ['Loc.t("Abilities")', 'Loc.t("Auto")', "_auto_battle", "_disable_auto",
              "bbcode_enabled", "_escape_bbcode", 'Loc.t("Next: %s")', "func _on_ability_pressed"]:
    if token in ui:
        ok(f"BattleUI: {token}")
    else:
        fail(f"BattleUI: нет {token}")
opts = read("scripts/ui/OptionsWindow.gd")
if "_add_speed_option" in opts and '"battle_anim_speed"' in opts:
    ok("Options: скорость анимаций боя")
else:
    fail("Options: нет скорости")
sc = read("scripts/battle/BattleScene.gd")
if "func anim_time" in sc and "anim_time(ENEMY_ACTION_DELAY)" in sc:
    ok("BattleScene: anim_time делит задержки")
else:
    fail("BattleScene: нет speed-деления")
if "func _maybe_show_tutorial" in sc and '"tutorial_battle_seen"' in sc:
    ok("BattleScene: туториал первого боя")
else:
    fail("BattleScene: нет туториала")

print("== 6. Тесты ==")
tr = read("tests/TestRunner.gd")
for mod in ["test_p11_abilities", "test_p11_ai_positioning", "test_p11_speed_auto_ux"]:
    if mod in tr:
        ok(f"TestRunner: {mod}")
    else:
        fail(f"TestRunner: нет {mod}")
pr = read("tests/PlaytestRunner.gd")
if '"p11"' in pr:
    ok("PlaytestRunner: p11")
else:
    fail("PlaytestRunner: нет p11")

print("== 7. Данные не задеты (баланс P9) ==")
enemies = json.loads(read("data/enemies.json"))
rat = next(e for e in enemies if e["id"] == "rat")
if rat["max_hp"] == 130:
    ok("enemies v6 не сдвинуты (rat 130)")
else:
    fail("enemies.json перебалансирован?!")

print()
if FAIL:
    print(f"ИТОГ: {ok_count} OK, {len(FAIL)} FAIL")
    for line in FAIL:
        print(f"  * {line}")
    sys.exit(1)
print(f"ИТОГ: {ok_count} OK, 0 FAIL")
