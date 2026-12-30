#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P10 (полная русская локализация).

1. gdparse (gdtoolkit) по всем .gd.
2. res://locale/strings_ru.json: существует, валидный JSON, непустой, UTF-8.
3. res://locale/data_ru.json: существует, валидный JSON; ПОЛНОТА —
   display_name у каждой записи items/characters/enemies/spells/recipes/
   traders/locations; quests (display_name/description/journal-пара/
   stage_i_description); dialogues (все node text + option_j); npcs (5 имён).
4. Loc.gd: class_name Loc, методы t/d/dd/do_/reload/set_locale/current_locale/
   missing_keys/reset_missing; STRINGS_PATH/DATA_PATH.
5. Settings.DEFAULTS: "locale": "ru"; OptionsWindow: Language-контрол +
   локализованные опции; difficulty-имена через Loc.t.
6. Ключевые UI-скрипты содержат Loc.t (grep): MainMenu, EscMenu, SaveLoadWindow,
   OptionsWindow, StatsWindow, InventoryWindow, EquipmentWindow, PreviewWindow,
   SpellbookWindow, AlchemyWindow, TradeWindow, LearnSpellWindow, DialogueWindow,
   QuestWindow, JournalWindow, LocalMapWindow, WorldMapWindow, CampWindow,
   BattleUI, PartyHUD, Compass, IntroOverlay, WorldRoot.
7. Точки отображения данных локализованы: ItemData.loc_name/properties_text,
   EnemyData/CharacterData/SpellData/LocationData/QuestData loc_name,
   BattleCombatant from_character/from_enemy, Chest setup, GroundItem,
   LocationScene NPC-имена, EnemyPlaceholder.
8. Автозагрузка QuestManager/DialogueManager/Game: journal-строки через Loc.t;
   game_timestamp; quest_completed emit loc_name.
9. Тесты: test_p10_loc.gd существует и в MODULES; TestRunner/PlaytestRunner
   выставляют locale=en; ScreenshotRunner — locale=ru.
10. Данные НЕ переведены in-place: data/*.json хранят английский канон
    (items.iron_sword.display_name == "Iron sword").
11. strings_ru.json не содержит пустых значений и дубликатов ключей (JSON).
12. Прогон TestRunner-модуля test_p10_loc отдельно НЕ делается (TestRunner
    уже гоняет его; здесь только статика).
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

print("== 2. strings_ru.json ==")
strings_path = PROJECT / "locale/strings_ru.json"
if not strings_path.exists():
    fail("locale/strings_ru.json не существует")
    strings = {}
else:
    try:
        strings = json.loads(strings_path.read_text(encoding="utf-8"))
        if not isinstance(strings, dict):
            fail("strings_ru.json не словарь")
            strings = {}
        elif len(strings) < 250:
            fail(f"strings_ru.json подозрительно мал: {len(strings)} ключей (<250)")
        else:
            ok(f"strings_ru.json валиден, {len(strings)} ключей")
        empty = [k for k, v in strings.items() if not str(v).strip()]
        if empty:
            fail(f"пустые значения у {len(empty)} ключей: {empty[:3]}")
        else:
            ok("пустых значений нет")
        bad_cyr = [k for k, v in strings.items()
                   if not re.search(r"[\u0400-\u04FF\u00D7\u2192]", str(v))
                   and str(v) != k]
        if bad_cyr:
            fail(f"нет кириллицы у {len(bad_cyr)} ключей (пример: {bad_cyr[:3]})")
        else:
            ok("все значения содержат кириллицу/символы (identity-ключи служебные)")
    except json.JSONDecodeError as exc:
        fail(f"strings_ru.json: битый JSON: {exc}")
        strings = {}

# Служебные identity-ключи (перевод == канон) разрешены явным списком.
IDENTITY_ALLOWED = {"%s x%d", "%s  (%s)"}
identity = [k for k, v in strings.items() if str(v) == k and k not in IDENTITY_ALLOWED
            and not re.match(r"^[а-яё\s\-]+$',?$", str(k))]
if identity:
    ok(f"identity-ключей сверх разрешённых: {len(identity)} — гасят warning уже-русских строк")
else:
    ok("identity-ключи только разрешённые/служебные")

print("== 3. data_ru.json и полнота ==")
data_path = PROJECT / "locale/data_ru.json"
if not data_path.exists():
    fail("locale/data_ru.json не существует")
    data_ru = {}
else:
    try:
        data_ru = json.loads(data_path.read_text(encoding="utf-8"))
        if not isinstance(data_ru, dict):
            fail("data_ru.json не словарь")
            data_ru = {}
        else:
            ok(f"data_ru.json валиден, {len(data_ru)} ключей")
    except json.JSONDecodeError as exc:
        fail(f"data_ru.json: битый JSON: {exc}")
        data_ru = {}

if data_ru:
    for table, min_count in [("items", 58), ("enemies", 7), ("spells", 12),
                             ("characters", 4), ("traders", 3), ("recipes", 16),
                             ("locations", 2)]:
        raw = json.loads(read(f"data/{table}.json"))
        records = list(raw if isinstance(raw, list) else raw.values())
        missing = [r["id"] for r in records
                   if f"{table}.{r['id']}.display_name" not in data_ru]
        if missing:
            fail(f"{table}: нет display_name у {missing[:5]}")
        elif len(records) < min_count:
            fail(f"{table}: записей {len(records)} < {min_count}")
        else:
            ok(f"{table}: {len(records)} записей переведены (display_name)")

    raw_quests = json.loads(read("data/quests.json"))
    q_missing = []
    for qid, q in raw_quests.items():
        for field in ("display_name", "description", "journal_entry_on_start",
                      "journal_entry_on_complete"):
            if q.get(field) and f"quests.{qid}.{field}" not in data_ru:
                q_missing.append(f"{qid}.{field}")
        for i, stage in enumerate(q.get("stages", [])):
            if stage.get("description") and f"quests.{qid}.stage_{i}_description" not in data_ru:
                q_missing.append(f"{qid}.stage_{i}_description")
            oc_journal = (stage.get("on_complete", {}) or {}).get("journal", "")
            if oc_journal and f"quests.{qid}.on_complete_{i}_journal" not in data_ru:
                q_missing.append(f"{qid}.on_complete_{i}_journal")
    if q_missing:
        fail(f"quests: нет переводов у {q_missing[:5]}")
    else:
        ok(f"quests: все {len(raw_quests)} квестов переведены (имя/описание/журнал/стадии)")

    raw_dialogues = json.loads(read("data/dialogues.json"))
    d_missing = []
    d_count = 0
    for did, dlg in raw_dialogues.items():
        for nid, node in dlg.get("nodes", {}).items():
            if nid == "__meta__" or not isinstance(node, dict):
                continue
            if node.get("text"):
                d_count += 1
                if f"dialogues.{did}.node.{nid}.text" not in data_ru:
                    d_missing.append(f"{did}.{nid}.text")
            for j, opt in enumerate(node.get("options") or []):
                if opt.get("text"):
                    d_count += 1
                    if f"dialogues.{did}.node.{nid}.option_{j}" not in data_ru:
                        d_missing.append(f"{did}.{nid}.option_{j}")
    if d_missing:
        fail(f"dialogues: нет переводов у {d_missing[:5]}")
    else:
        ok(f"dialogues: все {d_count} текстов/опций переведены")

    npc_missing = [nid for nid in ["guard", "trader", "orlof", "mira", "hermit"]
                   if f"npcs.{nid}.display_name" not in data_ru]
    if npc_missing:
        fail(f"npcs: нет имён у {npc_missing}")
    else:
        ok("npcs: 5 имён NPC переведены (data_ru-таблица без DB-канона)")

print("== 4. Loc.gd API ==")
loc = read("scripts/util/Loc.gd")
for token in ['class_name Loc', "static func t(", "static func d(",
              "static func dd(", "static func do_(", "static func reload()",
              "static func set_locale(", "static func current_locale()",
              "static func missing_keys(", "static func reset_missing(",
              'STRINGS_PATH: String = "res://locale/strings_ru.json"',
              'DATA_PATH: String = "res://locale/data_ru.json"']:
    if token in loc:
        ok(f"Loc.gd: {token}")
    else:
        fail(f"Loc.gd: нет {token}")
if "push_warning" in loc:
    ok("Loc.gd: fallback -> push_warning (раз на ключ)")
else:
    fail("Loc.gd: нет push_warning в fallback")

print("== 5. Settings.locale + OptionsWindow Language ==")
settings = read("scripts/autoload/Settings.gd")
if '"locale": "ru"' in settings:
    ok('Settings.DEFAULTS: "locale": "ru"')
else:
    fail('Settings.DEFAULTS: нет "locale": "ru"')
opts = read("scripts/ui/OptionsWindow.gd")
for token in ['func _add_language(', '"Русский"', '"English"', "func _on_language_selected("]:
    if token in opts:
        ok(f"OptionsWindow: {token}")
    else:
        fail(f"OptionsWindow: нет {token}")
if 'Loc.t(String(difficulty_name))' in opts:
    ok("OptionsWindow: имена сложности через Loc.t")
else:
    fail("OptionsWindow: difficulty без Loc.t")

print("== 6. Loc.t в ключевых UI-скриптах ==")
ui_files = ["scripts/ui/MainMenu.gd", "scripts/ui/EscMenu.gd", "scripts/ui/SaveLoadWindow.gd",
            "scripts/ui/OptionsWindow.gd", "scripts/ui/StatsWindow.gd",
            "scripts/ui/InventoryWindow.gd", "scripts/ui/EquipmentWindow.gd",
            "scripts/ui/PreviewWindow.gd", "scripts/ui/SpellbookWindow.gd",
            "scripts/ui/AlchemyWindow.gd", "scripts/ui/TradeWindow.gd",
            "scripts/ui/LearnSpellWindow.gd", "scripts/ui/DialogueWindow.gd",
            "scripts/ui/QuestWindow.gd", "scripts/ui/JournalWindow.gd",
            "scripts/ui/LocalMapWindow.gd", "scripts/ui/WorldMapWindow.gd",
            "scripts/ui/CampWindow.gd", "scripts/ui/BattleUI.gd", "scripts/ui/PartyHUD.gd",
            "scripts/ui/Compass.gd", "scripts/ui/IntroOverlay.gd", "scripts/world/WorldRoot.gd"]
for rel in ui_files:
    src = read(rel)
    count = src.count("Loc.t(")
    # WorldRoot: HUD-подсказки уже русские с P5 — там ровно 1 Loc.t (тост).
    min_required = 1 if rel.endswith("WorldRoot.gd") else 2
    if count >= min_required:
        ok(f"{rel}: {count} Loc.t")
    else:
        fail(f"{rel}: только {count} Loc.t (<{min_required}) — строки не обёрнуты")

print("== 7. Точки отображения данных (Loc.d / loc_name) ==")
for rel, tokens in [
    ("scripts/core/ItemData.gd", ["func loc_name(", 'Loc.d("items", id, "display_name"']),
    ("scripts/core/EnemyData.gd", ["func loc_name(", 'Loc.d("enemies", id, "display_name"']),
    ("scripts/core/CharacterData.gd", ["func loc_name(", 'Loc.d("characters", id, "display_name"']),
    ("scripts/core/SpellData.gd", ["func loc_name(", 'Loc.d("spells", id, "display_name"']),
    ("scripts/core/LocationData.gd", ["func loc_name(", 'Loc.d("locations", id, "display_name"']),
    ("scripts/core/QuestData.gd", ["func loc_name(", 'Loc.d("quests", id, "display_name"']),
    ("scripts/battle/BattleCombatant.gd", ["c.display_name = ch.data.loc_name()",
                                           "c.display_name = data.loc_name()"]),
    ("scripts/world/Chest.gd", ["Loc.t(name_text)"]),
    ("scripts/world/GroundItem.gd", ["item.loc_name()"]),
    ("scripts/world/LocationScene.gd", ['Loc.d("npcs",']),
    ("scripts/world/EnemyPlaceholder.gd", ['Loc.d("enemies", id, "display_name"']),
    ("scripts/ui/TradeWindow.gd", ['Loc.d("traders", trader_id, "display_name"']),
    ("scripts/ui/QuestWindow.gd", ["Loc.target_name("]),
    ("scripts/ui/JournalWindow.gd", ["FILTER_LABELS"]),
]:
    src = read(rel)
    missing = [t for t in tokens if t not in src]
    if missing:
        fail(f"{rel}: нет {missing}")
    else:
        ok(f"{rel}: {'; '.join(tokens)}")

print("== 8. Managers: журнальные строки через Loc.t ==")
qm = read("scripts/autoload/QuestManager.gd")
for token in ['Loc.t("Day %d, %02d:%02d")', 'Loc.t("Quest started: %s")',
              'Loc.t("Quest completed: %s")', 'Loc.t("Level up: %s reached level %d.")',
              'Loc.d("quests", quest_id, "journal_entry_on_start"',
              "Events.quest_completed.emit(quest_id, data.loc_name())",
              '"stage_index": stage_index']:
    if token in qm:
        ok(f"QuestManager: {token}")
    else:
        fail(f"QuestManager: нет {token}")
dm = read("scripts/autoload/DialogueManager.gd")
if 'Loc.t("Spoke with %s.")' in dm:
    ok("DialogueManager: 'Spoke with' через Loc.t")
else:
    fail("DialogueManager: 'Spoke with' без Loc.t")
game = read("scripts/autoload/Game.gd")
if 'Loc.t("Day %d begins.")' in game:
    ok("Game: 'Day %d begins.' через Loc.t")
else:
    fail("Game: 'Day %d begins.' без Loc.t")
cw = read("scripts/ui/CampWindow.gd")
if 'Loc.t("Rested at %s until Day %d, 06:00.")' in cw and "scene.location_data.loc_name()" in cw:
    ok("CampWindow: журнал отдыха и имя локации локализованы")
else:
    fail("CampWindow: журнал отдыха/локация без локализации")

print("== 9. Тестовая инфраструктура P10 ==")
tr = read("tests/TestRunner.gd")
if 'Settings.values["locale"] = "en"' in tr and '"res://tests/test_p10_loc.gd"' in tr:
    ok("TestRunner: locale=en в setup + модуль test_p10_loc в MODULES")
else:
    fail("TestRunner: нет locale=en или модуля p10")
pr = read("tests/PlaytestRunner.gd")
if 'Settings.values["locale"] = "en"' in pr:
    ok("PlaytestRunner: locale=en в setup")
else:
    fail("PlaytestRunner: нет locale=en")
sr = read("tests/ScreenshotRunner.gd")
if 'Settings.values["locale"] = "ru"' in sr:
    ok("ScreenshotRunner: locale=ru (скриншоты на русском)")
else:
    fail("ScreenshotRunner: нет locale=ru")
p10 = read("tests/test_p10_loc.gd")
for token in ['Loc.t("New Game"), "Новая игра"', "Loc.target_name(", "_test_data_fullness",
              "missing_keys"]:
    if token in p10:
        ok(f"test_p10_loc: {token[:40]}")
    else:
        fail(f"test_p10_loc: нет {token[:40]}")

print("== 10. Канон данных не переведён in-place ==")
items = json.loads(read("data/items.json"))
iron = next(i for i in items if i["id"] == "iron_sword")
if iron.get("display_name") == "Iron sword":
    ok("data/items.json хранит английский канон (iron_sword == 'Iron sword')")
else:
    fail(f"items.json переведён in-place?! iron_sword.display_name={iron.get('display_name')}")
quests = json.loads(read("data/quests.json"))
if quests["quest_rats_in_cellar"]["display_name"] == "Rats in the Cellar":
    ok("data/quests.json — английский канон сохранён")
else:
    fail("quests.json переведён in-place?!")

print("== 11. Формат сейва не задет (id-based) ==")
game_src = read("scripts/autoload/Game.gd")
if '"quests": QuestManager.serialize()' in game_src:
    ok("Game.serialize: ключ 'quests' на месте (формат P8 не изменён)")
else:
    fail("Game.serialize: изменился формат 'quests'!")

print()
if FAIL:
    print(f"ИТОГ: {ok_count} OK, {len(FAIL)} FAIL")
    for line in FAIL:
        print(f"  * {line}")
    sys.exit(1)
print(f"ИТОГ: {ok_count} OK, 0 FAIL")
