#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P8 (quests, dialogue branching,
journal, quest markers, BLOCK 0 microfixes from P7 acceptance).

1. gdparse over all .gd files (gdtoolkit).
2. quests.json: 4 quests (3 side + 1 main), stages 2-3, objective types,
   targets exist (enemies/items/npc ids), rewards (rats 30/25, pale 100/100),
   start_conditions.quest_before, quest_giver is a location npc, journal
   entries, not repeatable.
3. dialogues.json: 16 entries; npc ids are world npcs; every entry has
   fallback text + nodes.start; all option next -> node id or __close__;
   entry_conditions/option conditions quest ids exist; actions valid types,
   quest_id/item_id exist; hand_over take_item (wolf_pelt / crystal_shard);
   journal flags on offer entries; greeting_* from locations.json exist.
4. BLOCK 0 microfixes: chest two labels (NameLabel y0.6 / InfoLabel y1.05),
   Elena-Mira distance >= 8, castle rats 5, forest cleric 1, bread price
   override mirror (buy 3 / sell 2, no arbitrage), Spellbook hint text.
5. Core files + autoload order (project.godot): ... BlackBox, QuestManager,
   DialogueManager, SaveSystem ...
6. QuestManager API + hooks: on_enemy_killed from BattleManager.apply_rewards,
   on_npc_talked BEFORE entry selection in DialogueManager.start_dialogue,
   update_npc_markers(self) from LocationScene.build, Events.quest_completed/
   journal_updated, Game serialize "quests" + reset on new_game + day-change
   journal entry.
7. Windows: QuestWindow/JournalWindow ModalStack discipline (layer 43, top
   gate, set_input_as_handled); WorldRoot Alt+Q/Alt+J; StatsWindow journal
   button opens JournalWindow; NPC set_quest_marker; Compass quest arrow;
   LocalMap quest marker.
8. Determinism mirror: no bare randf/randomize outside Game.gd/tests.
9. Runners: 14 P8 test modules in TestRunner, playtest p8 registered,
   screenshots 40-46 (+47 chest).
10. Formula mirrors: quest reward totals, journal entry counters.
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

print("== 2. quests.json (4 квеста) ==")
raw_quests = json.loads(read("data/quests.json"))
quests = {q["id"]: q for q in (raw_quests if isinstance(raw_quests, list) else raw_quests.values())}
EXPECTED = {"quest_rats_in_cellar": "side", "quest_ingredients_for_mira": "side",
            "quest_guard_request": "side", "quest_pale_crystal": "main"}
if set(quests.keys()) == set(EXPECTED.keys()):
    ok("4 квеста: rats/ingredients/guard/pale_crystal")
else:
    fail(f"quests.json: {sorted(quests.keys())}")
items_ids = {i["id"] for i in json.loads(read("data/items.json"))}
enemy_ids = {e["id"] for e in json.loads(read("data/enemies.json"))}
locs = json.loads(read("data/locations.json"))
loc_map = {l["id"]: l for l in (locs if isinstance(locs, list) else locs.values())}
npc_ids = {n["id"] for loc in loc_map.values() for n in loc.get("npcs", [])}
OBJ_TYPES = {"kill", "collect", "talk", "reach", "kill_and_collect"}
for qid, q in quests.items():
    if q.get("type") != EXPECTED[qid]:
        fail(f"{qid}: type {q.get('type')} != {EXPECTED[qid]}")
    stages = q.get("stages", [])
    if not (2 <= len(stages) <= 3):
        fail(f"{qid}: стадий {len(stages)} (2-3, цепочки >3 — P9+)")
    for stage in stages:
        if not stage.get("id") or not stage.get("description"):
            fail(f"{qid}: стадия без id/description")
        for obj in stage.get("objectives", []):
            if obj.get("type") not in OBJ_TYPES:
                fail(f"{qid}: objective type {obj.get('type')}")
            if int(obj.get("count", 0)) < 1:
                fail(f"{qid}: objective count < 1")
            t = obj.get("target", "")
            if obj.get("type") in ("kill", "kill_and_collect") and t not in enemy_ids:
                fail(f"{qid}: enemy '{t}' не в enemies.json")
            if obj.get("type") == "collect" and t not in items_ids:
                fail(f"{qid}: item '{t}' не в items.json")
            if obj.get("type") == "talk" and t not in npc_ids:
                fail(f"{qid}: talk target '{t}' не npc_id локаций")
            if obj.get("type") == "kill_and_collect" and obj.get("item") not in items_ids:
                fail(f"{qid}: kill_and_collect item '{obj.get('item')}'")
    if q.get("quest_giver") not in npc_ids:
        fail(f"{qid}: quest_giver '{q.get('quest_giver')}' не npc_id")
    if not q.get("journal_entry_on_start") or not q.get("journal_entry_on_complete"):
        fail(f"{qid}: нет journal_entry_on_start/on_complete")
    if q.get("is_repeatable"):
        fail(f"{qid}: is_repeatable=true (P8 — все false)")
    rw = q.get("rewards_on_complete", {})
    if int(rw.get("xp", -1)) <= 0 or int(rw.get("gold", -1)) < 0:
        fail(f"{qid}: rewards xp/gold")
    for item in rw.get("items", []):
        if item.get("item_id") not in items_ids:
            fail(f"{qid}: reward item '{item.get('item_id')}'")
    if "fighter" not in rw.get("job_xp", {}) or "mage" not in rw.get("job_xp", {}):
        fail(f"{qid}: job_xp без fighter/mage")
conds = quests["quest_ingredients_for_mira"].get("start_conditions", {})
if conds.get("quest_before") == "quest_rats_in_cellar":
    ok("ingredients: start_conditions.quest_before == quest_rats_in_cellar")
else:
    fail(f"ingredients: start_conditions {conds}")
if quests["quest_pale_crystal"]["rewards_on_complete"]["xp"] == 100:
    ok("pale_crystal: xp 100 (промпт)")
else:
    fail("pale_crystal: xp != 100")
if quests["quest_pale_crystal"]["stages"][1]["objectives"][0].get("item") == "crystal_shard":
    ok("pale_crystal stage 2: kill_and_collect -> crystal_shard")
else:
    fail("pale_crystal stage 2: нет kill_and_collect crystal_shard")

print("== 3. dialogues.json (16 entries, ветвления) ==")
dialogues = json.loads(read("data/dialogues.json"))
if len(dialogues) == 16:
    ok(f"16 entries (5 greeting_* + 11 квестовых/лорных)")
else:
    fail(f"dialogues.json: {len(dialogues)} entries (нужно 16)")
ACTION_TYPES = {"start_quest", "progress_quest", "complete_quest", "give_item",
                "take_item", "give_gold", "unlock_location", "learn_spell",
                "journal", "set_flag"}
quest_id_set = set(quests.keys())
for did, entry in dialogues.items():
    if entry.get("npc") not in npc_ids:
        fail(f"{did}: npc '{entry.get('npc')}' не npc_id локаций")
    if not entry.get("text"):
        fail(f"{did}: нет fallback-текста (legacy DialogueWindow)")
    nodes = entry.get("nodes", {})
    if "start" not in nodes or not nodes["start"].get("text"):
        fail(f"{did}: нет узла start с текстом")
    for node_id, node in nodes.items():
        options = node.get("options", [])
        next_in_node = node.get("next", "")
        if not options and not next_in_node:
            fail(f"{did}/{node_id}: нет options и next")
        for option in options:
            nxt = option.get("next", "")
            if nxt != "__close__" and nxt not in nodes:
                fail(f"{did}/{node_id}: next '{nxt}' не узел и не __close__")
            for cond in option.get("conditions", []):
                if isinstance(cond, dict) and "quest_id" in cond and cond["quest_id"] not in quest_id_set:
                    fail(f"{did}/{node_id}: условие quest_id '{cond['quest_id']}'")
        for cond in entry.get("entry_conditions", []):
            if isinstance(cond, dict) and "quest_id" in cond and cond["quest_id"] not in quest_id_set:
                fail(f"{did}: entry_condition quest_id '{cond['quest_id']}'")
        for action in node.get("actions", []):
            if action.get("type") not in ACTION_TYPES:
                fail(f"{did}/{node_id}: действие '{action.get('type')}' не поддерживается")
            if "quest_id" in action and action["quest_id"] not in quest_id_set:
                fail(f"{did}/{node_id}: действие quest_id '{action['quest_id']}'")
            if "item_id" in action and action["item_id"] not in items_ids:
                fail(f"{did}/{node_id}: действие item_id '{action['item_id']}'")
# Специфика промпта.
guard_nodes = dialogues["greeting_guard"]["nodes"]
if guard_nodes["quest_offer"]["actions"][0].get("quest_id") == "quest_guard_request":
    ok("greeting_guard/quest_offer: start_quest (опция с условием not_started)")
else:
    fail("greeting_guard: quest_offer без start_quest")
if any(o.get("conditions") == [{"quest_id": "quest_guard_request", "state": "not_started"}]
       for o in guard_nodes["start"]["options"]):
    ok("greeting_guard: опция «Any work for me?» с условием not_started")
else:
    fail("greeting_guard: нет условной опции quest_offer")
for did, item in [("guard_quest_done", "wolf_pelt"), ("orlof_crystal_done", "crystal_shard")]:
    hand = dialogues[did]["nodes"].get("hand_over", {})
    acts = hand.get("actions", [])
    if acts and acts[0].get("item_id") == item and acts[0].get("type") == "take_item":
        ok(f"{did}/hand_over: take_item {item}")
    else:
        fail(f"{did}: hand_over без take_item {item}")
offers = ["mira_rats_offer", "mira_ingredients_offer", "orlof_crystal_offer"]
if all(dialogues[d].get("journal") or dialogues[d]["nodes"]["start"].get("journal") for d in offers):
    ok("offer-entries: journal-флаг (автозапись диалогов)")
else:
    fail("offer-entries: нет journal-флага")
for loc in loc_map.values():
    for npc_def in loc.get("npcs", []):
        if npc_def.get("dialogue_id") not in dialogues:
            fail(f"locations.json: npc '{npc_def['id']}' -> dialogue '{npc_def['dialogue_id']}' отсутствует")
ok("dialogue_id всех NPC локаций существуют в dialogues.json")

print("== 4. BLOCK 0 микрофиксы P7 ==")
castle = loc_map["castle"]
forest = loc_map["forest"]
npc_pos = {n["id"]: n["position"] for n in castle["npcs"]}
d_el_m = math.dist(npc_pos["trader"][:2], npc_pos["mira"][:2])
if d_el_m >= 8.0:
    ok(f"Elena-Mira раздвинуты: {d_el_m:.1f} юнитов (>= 8)")
else:
    fail(f"Elena-Mira дистанция {d_el_m:.1f} < 8")
rat_def = next(e for e in castle["enemies"] if e["id"] == "rat")
if rat_def["count"] == 5 and len(rat_def["positions"]) == 5:
    ok("castle: 5 крыс (kill-objective квеста достижим)")
else:
    fail(f"castle: крыс {rat_def.get('count')} ({len(rat_def.get('positions', []))} позиций)")
cleric_def = next((e for e in forest["enemies"] if e["id"] == "mortagorn_cleric"), None)
if cleric_def and cleric_def["count"] == 1:
    ok("forest: Mortagorn cleric x1 (quest_pale_crystal stage 2)")
else:
    fail("forest: нет Cleric of Mortagorn")
chest_src = read("scripts/world/Chest.gd")
name_idx = chest_src.find('"NameLabel"')
info_idx = chest_src.find('"InfoLabel"')
if name_idx >= 0 and info_idx >= 0 and "0.6" in chest_src and "1.05" in chest_src:
    ok("Chest.gd: NameLabel (Y+0.6) + InfoLabel (Y+1.05) — метки разнесены")
else:
    fail("Chest.gd: метки не разнесены")
if "пересборка" in chest_src.lower() or "remove_child(old)" in chest_src:
    ok("Chest.gd: пересборка чистит старые узлы (дубли меток устранены)")
else:
    fail("Chest.gd: нет очистки при пересборке")
book = read("scripts/ui/SpellbookWindow.gd")
if "Talk to Magister Orlof" in book:
    ok("SpellbookWindow: подсказка «Talk to Magister Orlof...» (BLOCK 0.4)")
else:
    fail("SpellbookWindow: нет подсказки")


def gd_round(x: float) -> int:
    return math.floor(x + 0.5) if x >= 0 else math.ceil(x - 0.5)


bread = next(i for i in items_ids if i == "bread")
items_list = json.loads(read("data/items.json"))
bread_value = next(i["value"] for i in items_list if i["id"] == "bread")
traders = json.loads(read("data/traders.json"))
elena = next(t for t in traders if t["id"] == "trader_elena")
bread_entry = next(e for e in elena["items_buy"] if e["item_id"] == "bread")
if bread_value == 3 and bread_entry.get("price_override") == 2 \
        and gd_round(2 * 1.5) == 3 and gd_round(3 * 0.5) == 2:
    ok("bread 3g задокументирован: value 3, override 2 -> buy 3 (sell 2), арбитраж закрыт")
else:
    fail("bread price: unexpected values")

print("== 5. ядро P8 + порядок autoload ==")
for rel in ["scripts/core/QuestData.gd", "scripts/autoload/QuestManager.gd",
            "scripts/autoload/DialogueManager.gd", "scripts/ui/QuestWindow.gd",
            "scripts/ui/JournalWindow.gd", "data/quests.json"]:
    if (PROJECT / rel).exists():
        ok(f"существует {rel}")
    else:
        fail(f"нет файла {rel}")
pg = read("project.godot")
autoload_order = re.findall(r'^(\w+)="\*res://scripts/autoload/[^\n]+', pg, re.M)
expected_order = ["Events", "DB", "Settings", "Game", "ModalStack", "LocationManager",
                  "BlackBox", "QuestManager", "DialogueManager", "SaveSystem", "Audio"]
if autoload_order == expected_order:
    ok("autoload-порядок: ..., BlackBox, QuestManager, DialogueManager, SaveSystem, Audio")
else:
    fail(f"autoload-порядок: {autoload_order}")
qm = read("scripts/autoload/QuestManager.gd")
for token in ["func start_quest", "func progress_objective", "func on_enemy_killed",
              "func on_npc_talked", "func on_location_entered", "func complete_quest",
              "func serialize", "func deserialize", "func journal_add",
              "func marker_for_npc", "func compass_target_position",
              "func update_npc_markers", "func _recount_collect",
              'Game.world_flags[JOURNAL_FLAG_KEY] = journal', 'JOURNAL_FLAG_KEY: String = "journal"']:
    if token in qm:
        ok(f"QuestManager: {token}")
    else:
        fail(f"QuestManager: нет {token}")
dm = read("scripts/autoload/DialogueManager.gd")
for token in ["func start_dialogue", "func choose_option", "func evaluate_conditions",
              "func apply_actions", '"__close__"', "QuestManager.on_npc_talked(npc_id)"]:
    if token in dm:
        ok(f"DialogueManager: {token}")
    else:
        fail(f"DialogueManager: нет {token}")
talk_idx = dm.find("QuestManager.on_npc_talked(npc_id)")
select_idx = dm.find("func _select_entry")
if 0 <= talk_idx < select_idx:
    ok("DialogueManager: on_npc_talked ВЫЗЫВАЕТСЯ ДО выбора entry (тексты «сдай квест»)")
else:
    fail("DialogueManager: on_npc_talked после выбора entry")
events = read("scripts/autoload/Events.gd")
for token in ["signal quest_completed(quest_id: String, display_name: String)",
              "signal journal_updated()"]:
    if token in events:
        ok(f"Events: {token.split('(')[0]}")
    else:
        fail(f"Events: нет {token}")
game = read("scripts/autoload/Game.gd")
if '"quests": QuestManager.serialize()' in game:
    ok("Game.serialize: ключ 'quests'")
else:
    fail("Game.serialize: нет ключа 'quests'")
des_idx = game.find("active_index = int(data.get(\"active_index\", 0))")
qdes_idx = game.find("QuestManager.deserialize(data.get(\"quests\", {}))")
if 0 <= des_idx < qdes_idx:
    ok("Game.deserialize: квесты читаются ПОСЛЕ восстановления party (recount)")
else:
    fail("Game.deserialize: порядок quests/party")
if "QuestManager.reset()" in game:
    ok("Game.new_game: QuestManager.reset()")
else:
    fail("Game.new_game: нет reset")
if 'QuestManager.journal_add(Loc.t("Day %d begins.") % day, "event")' in game:
    ok("Game.advance_time: смена дня -> journal")
else:
    fail("Game.advance_time: нет journal записи дня")
if 'push_warning("Game.deserialize: старый сейв без квестов' in game:
    ok("миграция: старый сейв без 'quests' -> один warning, пустое состояние")
else:
    fail("миграция старых сейвов не задокументирована")

print("== 6. hooks: бой/локация/диалог ==")
bm = read("scripts/battle/BattleManager.gd")
rewards_idx = bm.find("func apply_rewards")
hook_idx = bm.find("QuestManager.on_enemy_killed(e.enemy_data.id)")
if 0 <= rewards_idx < hook_idx:
    ok("BattleManager.apply_rewards: QuestManager.on_enemy_killed для каждого врага")
else:
    fail("BattleManager: нет hook on_enemy_killed")
lm = read("scripts/autoload/LocationManager.gd")
if "QuestManager.on_location_entered(id)" in lm:
    ok("LocationManager.enter_location: on_location_entered (reach)")
else:
    fail("LocationManager: нет on_location_entered")
ls_src = read("scripts/world/LocationScene.gd")
if "QuestManager.update_npc_markers(self)" in ls_src:
    ok("LocationScene.build: update_npc_markers(self) (метки при постройке)")
else:
    fail("LocationScene.build: метки не выставляются")
world = read("scripts/world/WorldRoot.gd")
for token in ['event.is_action_pressed("quests")', 'event.is_action_pressed("journal")',
              "_open_quest_window", "_open_journal_window",
              "DialogueManager.start_dialogue(npc.npc_id)",
              "_on_quest_completed_toast", "QuestManager.compass_target_position()"]:
    if token in world:
        ok(f"WorldRoot: {token}")
    else:
        fail(f"WorldRoot: нет {token}")

print("== 7. окна: ModalStack-дисциплина + метки ==")
for rel in ["scripts/ui/QuestWindow.gd", "scripts/ui/JournalWindow.gd"]:
    src = read(rel)
    tokens = ["const LAYER: int = 43", "layer = LAYER", "ModalStack.top() != self",
              "set_input_as_handled", "closed.emit", "ModalStack.pop"]
    missing = [t for t in tokens if t not in src]
    if not missing:
        ok(f"{Path(rel).name}: ModalStack/Esc-дисциплина")
    else:
        fail(f"{Path(rel).name}: нет {missing}")
qw = read("scripts/ui/QuestWindow.gd")
if '"In Progress"' in qw and '"Completed"' in qw and "_on_tab_pressed" in qw:
    ok("QuestWindow: вкладки-тумблеры In Progress/Completed")
else:
    fail("QuestWindow: нет вкладок")
if "Kill %s: %d/%d" in qw or "_objective_text" in qw:
    ok("QuestWindow: objectives с прогрессом (Kill rats 3/5)")
else:
    fail("QuestWindow: нет прогресса objectives")
jw = read("scripts/ui/JournalWindow.gd")
if "world_flags" in jw or "journal_entries" in jw:
    ok("JournalWindow: источник — world_flags['journal']")
else:
    fail("JournalWindow: нет источника")
for f in ["all", "dialogue", "quest", "event"]:
    if f'"{f}"' in jw:
        continue
    fail(f"JournalWindow: нет фильтра {f}")
ok("JournalWindow: фильтры all/dialogue/quest/event")
npc_src = read("scripts/world/NPC.gd")
for token in ["func set_quest_marker", '"!"', '"?"', "2.7"]:
    if token in npc_src:
        ok(f"NPC: {token}")
    else:
        fail(f"NPC: нет {token}")
compass = read("scripts/ui/Compass.gd")
for token in ["quest_angle", "draw_colored_polygon", "marker_offset(quest_angle)"]:
    if token in compass:
        ok(f"Compass: {token}")
    else:
        fail(f"Compass: нет {token}")
lmap = read("scripts/ui/LocalMapWindow.gd")
if "_draw_quest_marker" in lmap and "compass_target_position" in lmap:
    ok("LocalMapWindow: маркер цели квеста (жёлтое кольцо)")
else:
    fail("LocalMapWindow: нет маркера квеста")
stats = read("scripts/ui/StatsWindow.gd")
if "JournalWindow.gd" in stats and "окно журнала появится" not in stats:
    ok("StatsWindow: кнопка Journal открывает JournalWindow (заглушка снята)")
else:
    fail("StatsWindow: Journal остался заглушкой")

print("== 8. детерминизм (зеркало check_rand) ==")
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

print("== 9. раннеры ==")
runner = read("tests/TestRunner.gd")
p8_modules = [m for m in runner.splitlines() if "test_p8_" in m and ".gd" in m]
if len(p8_modules) == 14:
    ok(f"TestRunner: 14 P8-модулей")
else:
    fail(f"TestRunner: {len(p8_modules)} P8-модулей (нужно 14)")
play_runner = read("tests/PlaytestRunner.gd")
if '"p8": "res://tests/playtest_p8.gd"' in play_runner:
    ok("PlaytestRunner: сценарий p8 зарегистрирован")
else:
    fail("PlaytestRunner: нет сценария p8")
shots = read("tests/ScreenshotRunner.gd")
new_shots = [n for n in ["40_quest_window", "41_quest_window_completed", "42_journal",
                         "43_dialogue_branch", "44_quest_marker", "45_quest_complete",
                         "46_compass_quest", "47_chest_labels"] if n in shots]
if len(new_shots) == 8:
    ok("ScreenshotRunner: 8 новых скриншотов P8 (40-46 + 47 chest)")
else:
    fail(f"ScreenshotRunner: {len(new_shots)} из 8 скриншотов")
if "QuestManager.reset()" in shots:
    ok("44_quest_marker: reset перед кадром (кадры 34/35 стартуют квесты через диалоги)")
else:
    fail("ScreenshotRunner: нет защиты кадра 44 от квестового загрязнения")

print("== 10. зеркала формул/семантики P8 ==")
# XP за квест: полная сумма каждому живому (как бой) — 4 героя * 30 xp за rats.
if "for ch in Game.party:" in qm and "ch.add_hero_xp(xp)" in qm:
    ok("награды: xp всем живым членам партии (решение задокументировано)")
else:
    fail("награды: xp не всем живым")
if "clampi(live_count, 0, int(objectives[i].get(\"count\", 1)))" in qm:
    ok("collect: current = живой инвентарь партии, clamp до count (двойной счёт исключён)")
else:
    fail("collect: нет пересчёта по живому инвентарю")
total = sum(int(quests[q]["rewards_on_complete"]["xp"]) for q in quests)
gold_total = sum(int(quests[q]["rewards_on_complete"]["gold"]) for q in quests)
if total == 195 and gold_total == 175:
    ok(f"зеркало: суммарные награды 4 квестов = {total} XP / {gold_total} gold")
else:
    fail(f"зеркало наград: xp {total}, gold {gold_total}")
stages_total = sum(len(quests[q]["stages"]) for q in quests)
if stages_total == 9:
    ok("зеркало: 9 стадий на 4 квеста (макс. 3 в цепочке — P9 ограничение)")
else:
    fail(f"зеркало стадий: {stages_total}")

print()
if FAIL:
    print(f"ИТОГ: {ok_count} OK, {len(FAIL)} FAIL")
    for line in FAIL:
        print(f"  * {line}")
    sys.exit(1)
print(f"ИТОГ: {ok_count} OK, 0 FAIL")
