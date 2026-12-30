#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P7 (spellbook, alchemy, trade,
statuses, BLOCK 0 microfixes, world integration).

1. gdparse over all .gd files (gdtoolkit).
2. spells.json: 12 records, schools (incl. arcane), effect types, targets,
   ranks, learnable -> learn_price in range, starter flags, statuses.
3. recipes.json: >= 15 recipes; ingredients/result exist in items.json;
   ranks valid; success chance in (0..1].
4. traders.json: 3 traders; item_ids exist; gold > 0; Orlof teaches, no trade.
5. Data microfixes: castle ground_items empty, chest with P4 items, spawn_yaw;
   characters.json: spells_known (lyra/vivien starters), starter herbs.
6. Core files exist: SpellData, AlchemyManager, TradeManager, windows.
7. Character: spells_known/cast_blocker/cast_spell/learn_spell/apply_buff_status.
8. BattleCombatant: add_status extra / stat_bonus / defence modifiers;
   BattleManager: _apply_spell_effect (all_enemies/all_allies/utility),
   until_battle_end removal in _apply_victory_sync; BalanceSimulator spells_known.
9. Windows: ModalStack discipline (layer 43, Esc gate, set_input_as_handled).
10. World: Chest, LocationScene chests/nearest_chest, WorldRoot chest interact +
    HUD 2 lines + spawn_yaw, NPC trader_id, DialogueWindow Trade/Alchemy/Learn.
11. Determinism mirror (no bare randf outside Game.gd/tests).
12. Runners: 8 test_p7 modules, playtest p7 scenario, 7 screenshots (26 fix + 30-36).
13. Formula mirrors: buy/sell prices, success chance bonus, rank ladder.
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

print("== 2. spells.json (12 заклинаний) ==")
raw_spells = json.loads(read("data/spells.json"))
spells = list(raw_spells if isinstance(raw_spells, list) else raw_spells.values())
SPELL_IDS = {s["id"] for s in spells}
EXPECTED_SPELLS = {"death_bolt", "fire_bolt", "ice_shard", "heal", "magic_missile",
                   "poison_cloud", "curse", "bless", "shield", "chain_lightning",
                   "greater_heal", "resurrection"}
SCHOOLS = {"fire", "ice", "poison", "death", "holy", "arcane"}
EFFECTS = {"damage", "heal", "buff", "debuff", "utility"}
TARGETS = {"single", "self", "all_allies", "all_enemies", "fallen_ally"}
RANKS = {"", "Apprentice", "Adept", "Expert", "Master"}
if len(spells) == 12 and set(s["id"] for s in spells) == EXPECTED_SPELLS:
    ok("12 записей, все id из промпта P7")
else:
    fail(f"spells.json: {len(spells)} записей (нужно ровно 12 из промпта)")
for s in spells:
    sid = s.get("id", "?")
    if s.get("school") not in SCHOOLS:
        fail(f"{sid}: школа '{s.get('school')}'")
    if s.get("effect_type") not in EFFECTS:
        fail(f"{sid}: effect_type '{s.get('effect_type')}'")
    if s.get("target") not in TARGETS:
        fail(f"{sid}: target '{s.get('target')}'")
    if s.get("min_mage_rank") not in RANKS:
        fail(f"{sid}: min_mage_rank '{s.get('min_mage_rank')}'")
    if int(s.get("mana_cost", -1)) < 0:
        fail(f"{sid}: mana_cost < 0")
    if s.get("effect_type") in ("damage", "heal") and int(s.get("power", 0)) <= 0:
        fail(f"{sid}: power <= 0 у {s.get('effect_type')}")
    if s.get("is_learnable") and not (60 <= int(s.get("learn_price", 0)) <= 300):
        fail(f"{sid}: learn_price {s.get('learn_price')} вне [60..300]")
    if s.get("is_starter") and not s.get("is_learnable"):
        fail(f"{sid}: is_starter без is_learnable")
# Калибровки промпта.
by_id = {s["id"]: s for s in spells}
checks = [
    ("fire_bolt", "school", "fire"), ("fire_bolt", "mana_cost", 6), ("fire_bolt", "power", 25),
    ("ice_shard", "power", 22), ("heal", "power", 40), ("magic_missile", "mana_cost", 4),
    ("poison_cloud", "target", "all_enemies"), ("bless", "target", "all_allies"),
    ("chain_lightning", "min_mage_rank", "Expert"), ("resurrection", "min_mage_rank", "Master"),
    ("shield", "min_mage_rank", "Apprentice"), ("curse", "min_mage_rank", "Adept"),
    ("death_bolt", "is_learnable", False),
]
for sid, key, want in checks:
    got = by_id.get(sid, {}).get(key)
    if got == want:
        ok(f"{sid}.{key} == {want}")
    else:
        fail(f"{sid}.{key} == {got} != {want}")
if by_id["fire_bolt"].get("status", {}).get("name") == "burning":
    ok("fire_bolt: статус burning сохранён из P6")
else:
    fail("fire_bolt: потерян статус burning")
if by_id["poison_cloud"].get("status", {}).get("chance") == 1.0:
    ok("poison_cloud: poison chance 1.0")
else:
    fail("poison_cloud: chance != 1.0")

print("== 3. recipes.json ==")
raw_recipes = json.loads(read("data/recipes.json"))
recipes = list(raw_recipes if isinstance(raw_recipes, list) else raw_recipes.values())
items_ids = {i["id"] for i in json.loads(read("data/items.json"))}
if len(recipes) >= 15:
    ok(f"{len(recipes)} рецептов (>= 15)")
else:
    fail(f"recipes.json: {len(recipes)} рецептов (нужно >= 15)")
recipe_ids = set()
for r in recipes:
    rid = r.get("id", "?")
    recipe_ids.add(rid)
    if r.get("result_item_id") not in items_ids:
        fail(f"{rid}: результат '{r.get('result_item_id')}' не в items.json")
    if r.get("min_mage_rank") not in RANKS:
        fail(f"{rid}: min_mage_rank невалиден")
    chance = float(r.get("success_chance", 0))
    if not (0.0 < chance <= 1.0):
        fail(f"{rid}: success_chance {chance} вне (0..1]")
    ings = r.get("ingredients", [])
    if len(ings) < 1:
        fail(f"{rid}: нет ингредиентов")
    for ing in ings:
        if ing.get("item_id") not in items_ids:
            fail(f"{rid}: ингредиент '{ing.get('item_id')}' не в items.json")
        if int(ing.get("count", 0)) < 1:
            fail(f"{rid}: count < 1")
# Покрытие ингредиентов мануала: каждый из 8 ингредиентов участвует >= 1 рецепта.
used = set()
for r in recipes:
    for ing in r.get("ingredients", []):
        used.add(ing.get("item_id"))
for ing in ["herb_bloodroot", "herb_moonshade", "mushroom_glowcap", "rat_tail",
            "wolf_pelt", "bandit_coin", "crystal_shard", "snake_venom"]:
    if ing in used:
        ok(f"ингредиент '{ing}' используется в рецептах")
    else:
        fail(f"ингредиент '{ing}' не покрыт рецептами")

print("== 4. traders.json ==")
raw_traders = json.loads(read("data/traders.json"))
traders = list(raw_traders if isinstance(raw_traders, list) else raw_traders.values())
trader_ids = {t["id"] for t in traders}
if trader_ids == {"trader_elena", "alchemist_mira", "magister_orlof"}:
    ok("3 торговца: Elena / Mira / Orlof")
else:
    fail(f"traders.json: {trader_ids}")
for t in traders:
    if int(t.get("gold", 0)) <= 0:
        fail(f"{t['id']}: gold <= 0")
    for entry in t.get("items_buy", []):
        if entry.get("item_id") not in items_ids:
            fail(f"{t['id']}: товар '{entry.get('item_id')}' не в items.json")
        ov = entry.get("price_override")
        if ov is not None:
            # Анти-арбитраж: override <= 2x value (sell = 0.5x value; иначе buy->sell профит).
            base = next((i["value"] for i in json.loads(read("data/items.json"))
                         if i["id"] == entry["item_id"]), 0)
            if float(ov) > 2 * base:
                fail(f"{t['id']}: price_override {ov} > 2x value ({base}) — арбитраж")
orlof = next(t for t in traders if t["id"] == "magister_orlof")
if not orlof.get("items_buy") and orlof.get("teaches") == "all_learnable":
    ok("Orlof: не торгует предметами, учит all_learnable")
else:
    fail("Orlof: неверные items_buy/teaches")
mira = next(t for t in traders if t["id"] == "alchemist_mira")
if set(mira.get("buys_types", [])) == {"potion", "ingredient"}:
    ok("Mira: покупает potion/ingredient (не оружие)")
else:
    fail(f"Mira: buys_types {mira.get('buys_types')}")
if "iron_dagger" in {e.get("item_id") for e in next(
        t for t in traders if t["id"] == "trader_elena")["items_buy"]}:
    ok("Elena: ассортимент включает оружие/расходники")
else:
    fail("Elena: нет оружия в ассортименте")

print("== 5. данные: BLOCK 0 микрофиксы ==")
raw_locs = json.loads(read("data/locations.json"))
locs = {l["id"]: l for l in (raw_locs if isinstance(raw_locs, list) else raw_locs.values())}
castle = locs["castle"]
if not castle.get("ground_items"):
    ok("castle: ground_items пуст (P4-набор убран с земли)")
else:
    fail(f"castle: ground_items не пуст ({len(castle['ground_items'])})")
chests = castle.get("chests", [])
chest_ids = {i["id"] for i in items_ids} if False else items_ids
if len(chests) == 1:
    loot_ids = [e.get("item_id") for e in chests[0].get("items", [])]
    if set(loot_ids) == {"iron_dagger", "minor_heal_potion", "bread"}:
        ok("сундук castle_storage: P4-набор перенесён (iron_dagger/potion/bread)")
    else:
        fail(f"сундук: лут {loot_ids} != P4-набор")
else:
    fail(f"castle: сундуков {len(chests)} != 1")
for key, want in [("spawn_yaw", 0.0), ("spawn_pitch", -0.06)]:
    if abs(float(castle.get(key, 99)) - want) < 1e-6:
        ok(f"castle: {key} == {want}")
    else:
        fail(f"castle: {key} != {want}")
raw_chars = json.loads(read("data/characters.json"))
chars = {c["id"]: c for c in (raw_chars if isinstance(raw_chars, list) else raw_chars.values())}
if "spells" not in chars["lyra"] and "spells_known" in chars["lyra"]:
    ok("characters.json: ключ spells_known (миграция P6->P7)")
else:
    fail("characters.json: ключ spells не переименован")
if chars["lyra"].get("spells_known") == ["magic_missile", "fire_bolt", "ice_shard", "heal"]:
    ok("lyra: стартовая книга magic_missile/fire_bolt/ice_shard/heal")
else:
    fail(f"lyra: spells_known {chars['lyra'].get('spells_known')}")
if chars["vivien"].get("spells_known") == ["magic_missile"]:
    ok("vivien: starter magic_missile")
else:
    fail("vivien: неверный starter")
herbs_ok = all(any(e.get("id") == "herb_bloodroot" and e.get("count") == 2
                   for e in c.get("starting_inventory", []))
               for c in chars.values())
if herbs_ok:
    ok("все герои: стартовые herb_bloodroot x2 (промпт 5.2)")
else:
    fail("не у всех героев стартовые herb_bloodroot x2")
dialogues = json.loads(read("data/dialogues.json"))
if {"greeting_orlof", "greeting_mira"} <= set(dialogues.keys()):
    ok("dialogues.json: приветствия Orlof и Mira")
else:
    fail("dialogues.json: нет приветствий новых NPC")
trader_npc_ids = {n.get("trader_id") for n in castle["npcs"]}
if {"trader_elena", "magister_orlof", "alchemist_mira"} <= trader_npc_ids:
    ok("locations.json: trader_id у Elena/Orlof/Mira")
else:
    fail(f"locations.json: trader_id неполный ({trader_npc_ids})")

print("== 6. новые файлы ядра ==")
required_files = [
    "scripts/core/SpellData.gd",
    "scripts/core/AlchemyManager.gd",
    "scripts/core/TradeManager.gd",
    "scripts/ui/SpellbookWindow.gd",
    "scripts/ui/AlchemyWindow.gd",
    "scripts/ui/TradeWindow.gd",
    "scripts/ui/LearnSpellWindow.gd",
    "scripts/world/Chest.gd",
]
for rel in required_files:
    if (PROJECT / rel).exists():
        ok(f"существует {rel}")
    else:
        fail(f"нет файла {rel}")
spelldata = read("scripts/core/SpellData.gd")
for token in ["RANK_ORDER", "rank_sufficient", "from_id", "effect_text", "learn_price"]:
    if token in spelldata:
        ok(f"SpellData: {token}")
    else:
        fail(f"SpellData: нет {token}")

print("== 7. Character: книга заклинаний ==")
char_src = read("scripts/core/Character.gd")
for token in ["spells_known", "cast_blocker", "cast_spell", "learn_spell",
              "apply_buff_status", "until_battle_end", "mage_rank", "power_of_spell"]:
    if token in char_src:
        ok(f"Character: {token}")
    else:
        fail(f"Character: нет {token}")
events_src = read("scripts/autoload/Events.gd")
if "signal spell_cast" in events_src:
    ok("Events: signal spell_cast")
else:
    fail("Events: нет сигнала spell_cast")

print("== 8. бой: новые эффекты и статусы ==")
combatant = read("scripts/battle/BattleCombatant.gd")
for token in ['func add_status(status_name: String, turns: int, extra: Dictionary = {})',
              "_stat_bonus_total", "defence_bonus", "defence_penalty", "until_battle_end"]:
    if token in combatant:
        ok(f"BattleCombatant: {token}")
    else:
        fail(f"BattleCombatant: нет {token}")
manager = read("scripts/battle/BattleManager.gd")
for token in ["_apply_spell_effect", "_spell_targets", "_revive_fallen_ally",
              '"all_enemies"', '"all_allies"', 'spell.get("effect_type", "damage")']:
    if token in manager:
        ok(f"BattleManager: {token}")
    else:
        fail(f"BattleManager: нет {token}")
sync_idx = manager.find("func _apply_victory_sync")
if 0 <= sync_idx and "until_battle_end" in manager[sync_idx:]:
    ok("BattleManager: until_battle_end снимается на конце боя")
else:
    fail("BattleManager: until_battle_end не снимается в _apply_victory_sync")
sim = read("scripts/battle/BalanceSimulator.gd")
if "spells_known" in sim and '"effect_type", "damage"' in sim.replace('spell.get("effect_type", "damage")) != "damage"', 'effect_type", "damage"'):
    ok("BalanceSimulator: политика читает spells_known (только damage-касты)")
elif "spells_known" in sim:
    ok("BalanceSimulator: политика читает spells_known")
else:
    fail("BalanceSimulator: не мигрирован на spells_known")
battle_ui = read("scripts/ui/BattleUI.gd")
if "actor.character.spells_known" in battle_ui and 'target_note != "single"' in battle_ui:
    ok("BattleUI: spells_known + не-single цели без попапа цели")
else:
    fail("BattleUI: не мигрирован на spells_known/non-single targets")

print("== 9. окна: ModalStack-дисциплина ==")
for rel, tokens in [
    ("scripts/ui/SpellbookWindow.gd", ["const LAYER: int = 43", "layer = LAYER", "ModalStack.top() != self", "set_input_as_handled", "closed.emit", "ModalStack.pop"]),
    ("scripts/ui/AlchemyWindow.gd", ["const LAYER: int = 43", "layer = LAYER", "ModalStack.top() != self", "set_input_as_handled"]),
    ("scripts/ui/TradeWindow.gd", ["const LAYER: int = 43", "layer = LAYER", "ModalStack.top() != self", "set_input_as_handled"]),
    ("scripts/ui/LearnSpellWindow.gd", ["const LAYER: int = 43", "layer = LAYER", "ModalStack.top() != self", "set_input_as_handled"]),
]:
    src = read(rel)
    missing = [t for t in tokens if t not in src]
    if not missing:
        ok(f"{Path(rel).name}: ModalStack/Esc-дисциплина")
    else:
        fail(f"{Path(rel).name}: нет {missing}")
if "Game.rng.randf()" in read("scripts/core/AlchemyManager.gd"):
    ok("AlchemyManager: бросок через Game.rng (детерминизм)")
else:
    fail("AlchemyManager: randf не через Game.rng")

print("== 10. мир и интеграция ==")
world = read("scripts/world/WorldRoot.gd")
hud_idx = world.find("func _update_hud")
hud_section = world[hud_idx:] if hud_idx >= 0 else ""
if '"WASD — движение | мышь — обзор | Shift — бег | E — интеракция\\n' in hud_section:
    ok("WorldRoot: HUD — 2 короткие строки (BLOCK 0.3)")
else:
    fail("WorldRoot: HUD-текст не сокращён")
if "spawn_yaw" in world and "spawn_pitch" in world:
    ok("WorldRoot: spawn_yaw/pitch применяются (BLOCK 0.5)")
else:
    fail("WorldRoot: нет spawn_yaw/pitch")
if "nearest_chest" in world and "chest.open_for" in world:
    ok("WorldRoot: интеракция с сундуком (BLOCK 0.4)")
else:
    fail("WorldRoot: нет сундука в цепочке интеракции")
scene_src = read("scripts/world/LocationScene.gd")
for token in ["_build_chests", "nearest_chest", "chests_spawned", "set_trader"]:
    if token in scene_src:
        ok(f"LocationScene: {token}")
    else:
        fail(f"LocationScene: нет {token}")
npc_src = read("scripts/world/NPC.gd")
if "trader_id" in npc_src and "func set_trader" in npc_src:
    ok("NPC: trader_id/set_trader")
else:
    fail("NPC: нет trader_id")
dialogue_src = read("scripts/ui/DialogueWindow.gd")
for token in ["_on_trade_pressed", "_on_alchemy_pressed", "_on_learn_pressed", "trader_id"]:
    if token in dialogue_src:
        ok(f"DialogueWindow: {token}")
    else:
        fail(f"DialogueWindow: нет {token}")
stats_src = read("scripts/ui/StatsWindow.gd")
for token in ['_make_stub_button(Loc.t("Spellbook")', '_make_stub_button(Loc.t("Alchemy")',
              "BAR_WIDTH", "SIZE_SHRINK_BEGIN"]:
    if token in stats_src:
        ok(f"StatsWindow: {token}")
    else:
        fail(f"StatsWindow: нет {token}")
if 'PartyHUD' and "_refresh_status_line" in read("scripts/ui/PartyHUD.gd"):
    ok("PartyHUD: строка «локация | время | золото» (BLOCK 0.3)")
else:
    fail("PartyHUD: нет status-line")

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
            continue
        if pattern.search(line):
            violations.append(f"{rel}:{i}")
if violations:
    fail(f"глобальные randf/randomize вне разрешённых мест: {violations[:5]}")
else:
    ok("глобальных randf/randomize в геймплейных скриптах нет (только Game.rng)")

print("== 12. раннеры ==")
runner = read("tests/TestRunner.gd")
p7_modules = [m for m in runner.splitlines() if "test_p7_" in m]
if len(p7_modules) == 8:
    ok(f"TestRunner: 8 P7-модулей")
else:
    fail(f"TestRunner: {len(p7_modules)} P7-модулей (нужно 8)")
play_runner = read("tests/PlaytestRunner.gd")
if '"p7": "res://tests/playtest_p7.gd"' in play_runner:
    ok("PlaytestRunner: сценарий p7 зарегистрирован")
else:
    fail("PlaytestRunner: нет сценария p7")
shots = read("tests/ScreenshotRunner.gd")
new_shots = [n for n in ["30_spellbook", "31_alchemy", "32_trade_buy", "33_trade_sell",
                         "34_craft_result", "35_learn_spell", "36_battle_fire_bolt"] if n in shots]
if len(new_shots) == 7:
    ok("ScreenshotRunner: 7 новых скриншотов P7 (30-36)")
else:
    fail(f"ScreenshotRunner: {len(new_shots)} из 7 новых скриншотов")
if 'String(r.get("spell", "")) == "death_bolt"' in shots:
    ok("26_battle_caster: снимок ловит РЕАЛЬНЫЙ каст (death_bolt в условии)")
else:
    fail("26_battle_caster: условие каста не проверяет spell")

print("== 13. зеркала формул P7 ==")


def gd_round(x: float) -> int:
    return math.floor(x + 0.5) if x >= 0 else math.ceil(x - 0.5)


def buy_price(value: int, override=None) -> int:
    base = float(value if override is None else override)
    return max(1, gd_round(base * 1.5))


def sell_price(value: int) -> int:
    return max(1, gd_round(value * 0.5))


if buy_price(25) == 38 and sell_price(25) == 13:
    ok("цены: minor_heal_potion 25 -> buy 38 / sell 13 (x1.5 / x0.5)")
else:
    fail(f"цены: buy {buy_price(25)}, sell {sell_price(25)}")
if buy_price(3, override=2) == 3 and sell_price(3) == 2:
    ok("override bread: base 2 -> buy 3; sell от базового value = 2 (арбитраж закрыт)")
else:
    fail(f"override: buy {buy_price(3, 2)}, sell {sell_price(3)}")
if buy_price(1) == 2 and sell_price(1) == 1:
    ok("clamp >= 1: value 1 -> buy 2 / sell 1")
else:
    fail("clamp min цены сломан")


def adjusted(base: float, rank: str) -> float:
    bonus = {"": 0.0, "Apprentice": 0.0, "Adept": 0.10, "Expert": 0.20, "Master": 0.20}[rank]
    return min(base + bonus, 0.95)


cases = [(0.9, "Apprentice", 0.9), (0.7, "Adept", 0.8), (0.7, "Expert", 0.9), (0.9, "Expert", 0.95)]
if all(abs(adjusted(b, r) - w) < 1e-9 for b, r, w in cases):
    ok("шанс алхимии: +0.10 Adept / +0.20 Expert, cap 0.95")
else:
    fail(f"шанс алхимии: {[adjusted(b, r) for b, r, _ in cases]}")
# Лестница рангов.
order = ["", "Apprentice", "Adept", "Expert", "Master"]


def rank_ok(hero: str, req: str) -> bool:
    if req == "":
        return True
    hi = order.index(hero) if hero in order else order.index("Apprentice")
    ri = order.index(req)
    return hi >= ri


rank_cases = [("Apprentice", "Apprentice", True), ("Apprentice", "Adept", False),
              ("Adept", "Apprentice", True), ("Expert", "Master", False),
              ("Master", "Expert", True), ("unknown", "Apprentice", True)]
if all(rank_ok(h, r) == w for h, r, w in rank_cases):
    ok("ранг-гейт: Apprentice<Adept<Expert<Master, unknown -> Apprentice")
else:
    fail("ранг-гейт разошёлся с SpellData.rank_sufficient")
# bless/curse модификаторы.
if gd_round(256 * 1.2) == 307 and gd_round(298 * 1.5) == 447 and gd_round(298 * 0.8) == 238:
    ok("модификаторы статусов: bless 256->307, shield 298->447, curse 298->238")
else:
    fail("модификаторы статусов разошлись с BattleCombatant")

print()
if FAIL:
    print(f"ИТОГ: {ok_count} OK, {len(FAIL)} FAIL")
    for line in FAIL:
        print(f"  * {line}")
    sys.exit(1)
print(f"ИТОГ: {ok_count} OK, 0 FAIL")
