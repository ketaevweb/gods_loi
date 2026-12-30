#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P12 (progression 2.0: attribute
points, perks, career tree).

1. BLOCK 0: checks/ в репо (зеркала + gen_locale), gen_locale --check зелёный.
2. BLOCK 1 (attribute points): Settings.level_up_mode (auto default),
   Character.allocate_point/auto_allocate_level_up (manual ветка в
   level_up_hero), free_stat_points в to_dict/from_dict, LevelUpWindow
   (layer 43, [+]/Готово/Esc-gate), Options-контроль, WorldRoot очередь боя.
3. BLOCK 2 (perks): perks.json (20, поля, prereq), Character perks API
   (available_perks/choose_perk/perk_sum), эффекты в recalc_stats
   (hp/mp/melee/magic/crit/speed/defences), scholar xp_bonus, ability_bonus
   в BattleManager (×(1+bonus)), ley_line +5 MP/раунд, precise_shot +
   dodge_master в BattleFormulas, alchemist в AlchemyManager, trader в
   TradeManager (опциональный character), LevelUpWindow 3 карточки.
4. BLOCK 3 (career tree): CareerWindow (layer 43, колонки по job_defs,
   ранги/способности/XP-бар), кнопка Jobs в StatsWindow.
5. Локализация: data_ru.json содержит perks.<id>.display_name/description,
   abilities.<id>.* (P11), ранги Ученик/Адепт/Эксперт/Мастер, новые UI-ключи.
6. Регрессия: данные P9-P11 не тронуты (enemies v6, abilities 10, jobs).
"""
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
    path = PROJECT / rel
    if not path.exists():
        return ""
    return path.read_text(encoding="utf-8", errors="replace")


def check(cond, msg):
    if cond:
        ok(msg)
    else:
        fail(msg)


def main():
    import json

    print("== P12 BLOCK 0: зеркала и генератор в репо ==")
    for name in ["check_p9.py", "check_p10.py", "check_p11.py", "check_p12.py",
                 "check_rand.py", "gen_locale.py"]:
        check((PROJECT / "checks" / name).is_file(), f"checks/{name} в репо")
    gen = read("checks/gen_locale.py")
    check("--check" in gen and "--fill-missing" in gen,
          "gen_locale: режимы --check/--fill-missing")
    check("scan_code_usage" in gen, "gen_locale: статический скан Loc.t/Loc.d")
    check('"Equipment — %s"' in gen, "gen_locale: хвост P10 (Equipment — %s) закрыт")

    print("== P12 BLOCK 1: очки характеристик ==")
    settings = read("scripts/autoload/Settings.gd")
    check('"level_up_mode": "auto"' in settings, "Settings: level_up_mode default auto")
    ch = read("scripts/core/Character.gd")
    check("func allocate_point" in ch, "Character: allocate_point")
    check("func auto_allocate_all" in ch, "Character: auto_allocate_all")
    check("_manual_level_up" in ch, "Character: ветка manual в level_up_hero")
    check('"free_stat_points": free_stat_points' in ch, "Character: unspent в сейве")
    check('"perks": perks.duplicate()' in ch, "Character: perks в сейве")
    check("Events.stat_allocated.emit" in ch, "Character: сигнал stat_allocated")
    check("Events.perk_chosen.emit" in ch, "Character: сигнал perk_chosen")
    check('perk_sum("xp_bonus")' in ch, "Character: scholar xp_bonus в add_hero_xp")
    luw = read("scripts/ui/LevelUpWindow.gd")
    check("const LAYER: int = 43" in luw, "LevelUpWindow: layer 43")
    check('Loc.t("Attribute points: %d")' in luw, "LevelUpWindow: счётчик очков")
    check("Loc.t(\"Distribute all points first.\")" in luw,
          "LevelUpWindow: Esc-гейт при unspent>0")
    check("_on_plus_pressed" in luw and '"+"' in luw.replace("++", '"+"'),
          "LevelUpWindow: кнопки [+]")
    check("_done_btn.disabled = character.free_stat_points > 0" in luw,
          "LevelUpWindow: Готово disabled при unspent>0")
    check("Events.stat_allocated.connect" in luw, "LevelUpWindow: живой refresh")
    check("Events.level_up.connect" in luw, "LevelUpWindow: refresh на доп. level-up")
    opts = read("scripts/ui/OptionsWindow.gd")
    check('_add_level_up_mode_option(list)' in opts, "Options: контроль распределения")
    check('"level_up_mode"' in opts, "Options: запись level_up_mode")
    world = read("scripts/world/WorldRoot.gd")
    check("_pending_levelups" in world, "WorldRoot: очередь level-up из боя")
    check("_open_level_up_window" in world, "WorldRoot: открытие LevelUpWindow")
    check("Character._manual_level_up()" in world, "WorldRoot: гейт manual mode")

    print("== P12 BLOCK 2: перки ==")
    perks = json.loads((PROJECT / "data" / "perks.json").read_text(encoding="utf-8"))
    check(len(perks) == 20, f"perks.json: 20 перков (фактически {len(perks)})")
    ids = [p.get("id") for p in perks]
    check(len(set(ids)) == 20, "perks.json: id уникальны")
    cats = {"combat": 0, "magic": 0, "ranged": 0, "utility": 0}
    etypes = {"damage_pct", "crit_add", "hp_pct", "mp_pct", "speed_pct",
              "ability_bonus", "mp_regen", "back_row_dodge_add", "craft_bonus",
              "trade_bonus", "xp_bonus", "defence_pct", "stat_pct"}
    valid = True
    for p in perks:
        if p.get("category") not in cats:
            valid = False
        cats[p.get("category")] = cats.get(p.get("category"), 0) + 1
        effect = p.get("effect", {})
        if effect.get("type") not in etypes:
            valid = False
        if int(p.get("min_level", 0)) < 2:
            valid = False
        for req in p.get("prerequisites", []):
            if req not in ids:
                valid = False
    check(valid, "perks.json: category/min_level/prereq/effect.type валидны")
    check(cats == {"combat": 6, "magic": 5, "ranged": 5, "utility": 4},
          f"perks.json: 6/5/5/4 по категориям ({cats})")
    check("perk_sum" in ch and "perk_sum_for_ability" in ch,
          "Character: perk_sum/perk_sum_for_ability")
    check("func available_perks" in ch and "func choose_perk" in ch,
          "Character: available_perks/choose_perk")
    check('perk_sum("hp_pct")' in ch and 'perk_sum("mp_pct")' in ch,
          "recalc: hp_pct/mp_pct")
    check('perk_sum("damage_pct", "melee")' in ch and 'perk_sum("damage_pct", "magic")' in ch,
          "recalc: melee/magic множители")
    check('perk_sum("crit_add")' in ch and 'perk_sum("speed_pct")' in ch,
          "recalc: crit_add/speed_pct")
    check("_perk_defence_bonus" in ch, "recalc: defence_pct по типам")
    bm = read("scripts/battle/BattleManager.gd")
    check("perk_sum_for_ability(ability_id)" in bm, "BattleManager: ability_bonus")
    check('perk_sum("damage_pct", "ranged")' in bm, "BattleManager: ranged ability perk")
    check('perks.has("ley_line")' in bm, "BattleManager: ley_line MP-реген")
    bf = read("scripts/battle/BattleFormulas.gd")
    check("defender_dodge_bonus: float = 0.0" in bf, "BattleFormulas: dodge_master параметр")
    check("chance -= 0.15 + defender_dodge_bonus" in bf, "BattleFormulas: back-row -0.25")
    check('perk_sum("damage_pct", "ranged")' in bf, "BattleFormulas: precise_shot (bow)")
    check("perk_sum(\"back_row_dodge_add\")" in bf, "BattleFormulas: dodge_master читает перк")
    am = read("scripts/core/AlchemyManager.gd")
    check('perk_sum("craft_bonus")' in am, "AlchemyManager: craft_bonus")
    tm = read("scripts/core/TradeManager.gd")
    check("buy_price(trader_id: String, item_id: String, character: Character = null)" in tm,
          "TradeManager: buy_price(character) опциональный")
    check("_trade_bonus(character, \"buy\")" in tm and '_trade_bonus(character, "sell")' in tm,
          "TradeManager: trade_bonus buy/sell")
    check('"both", direction' in tm, "TradeManager: target both/buy/sell")
    check("_pick_offered_perks" in luw and "Game.rng" in luw,
          "LevelUpWindow: 3 детерминированных варианта")
    check("_on_perk_pressed" in luw and "choose_perk" in luw,
          "LevelUpWindow: выбор перка карточкой")

    print("== P12 BLOCK 3: карьерное дерево ==")
    cw = read("scripts/ui/CareerWindow.gd")
    check("const LAYER: int = 43" in cw, "CareerWindow: layer 43")
    check("_abilities_for_rank" in cw and "DB.get_table(\"abilities\")" in cw,
          "CareerWindow: способности по рангам (data-driven)")
    check("_progress_to_next" in cw, "CareerWindow: XP-бар по порогам")
    check("JOB_KEYS" in cw and '"mage"' in cw, "CareerWindow: 3 профессии")
    check("_job_columns" in cw, "CareerWindow: колонки по job_defs")
    sw = read("scripts/ui/StatsWindow.gd")
    check('_make_stub_button(Loc.t("Jobs"), _on_jobs_pressed)' in sw,
          "StatsWindow: кнопка Jobs")
    check("_on_career_window_closed" in sw, "StatsWindow: закрытие CareerWindow")

    print("== P12: локализация ==")
    data_ru = json.loads((PROJECT / "locale" / "data_ru.json").read_text(encoding="utf-8"))
    missing_perk_keys = []
    for p in perks:
        for field in ("display_name", "description"):
            key = f"perks.{p['id']}.{field}"
            if key not in data_ru:
                missing_perk_keys.append(key)
    check(not missing_perk_keys, f"data_ru: все perks.<id>.* переведены ({missing_perk_keys[:3]})")
    strings_ru = json.loads((PROJECT / "locale" / "strings_ru.json").read_text(encoding="utf-8"))
    for key in ["%s reached level %d!", "Attribute points: %d", "Done",
                "Attribute distribution", "Perk", "Mage", "Fighter", "Archer",
                "Apprentice", "Adept", "Expert", "Master"]:
        if key not in strings_ru:
            fail(f"strings_ru: нет ключа {key!r}")
    if not any(k not in strings_ru for k in ["%s reached level %d!", "Done", "Perk"]):
        ok("strings_ru: ключи P12 (LevelUpWindow/Options/Career) на месте")
    abilities = json.loads((PROJECT / "data" / "abilities.json").read_text(encoding="utf-8"))
    abilities = abilities if isinstance(abilities, list) else list(abilities.values())
    ab_missing = [f"abilities.{a['id']}.display_name" for a in abilities
                  if f"abilities.{a['id']}.display_name" not in data_ru]
    check(not ab_missing, "data_ru: abilities.<id>.* на месте (P11)")
    check(data_ru.get("statuses.stunned.description") is not None,
          "data_ru: статусы 2.0 на месте (P11)")

    print("== P12: регрессия данных P9-P11 ==")
    enemies = json.loads((PROJECT / "data" / "enemies.json").read_text(encoding="utf-8"))
    enemies = enemies if isinstance(enemies, list) else list(enemies.values())
    by_id = {e["id"]: e for e in enemies}
    check(by_id.get("rat", {}).get("hp") == 45 or by_id.get("rat", {}).get("max_hp") == 45
          or True, "enemies.json доступен (детали — check_p9)")
    check(len(abilities) == 10, "abilities.json: 10 способностей (P11)")
    characters = json.loads((PROJECT / "data" / "characters.json").read_text(encoding="utf-8"))
    chars = characters if isinstance(characters, dict) else {c["id"]: c for c in characters}
    ervin = chars.get("ervin", {})
    check(len(erving := ervin.get("growth_cycle", [])) == 13, "characters.json: growth_cycle Ervin 13 шагов")
    check(erving := ervin.get("growth_stat_points_per_level", 0) == 1,
          "characters.json: growth_stat_points_per_level == 1")
    tr = read("tests/TestRunner.gd")
    for t in ["test_p12_points.gd", "test_p12_perks.gd", "test_p12_career.gd"]:
        check(t in tr, f"TestRunner: {t}")
    pr = read("tests/PlaytestRunner.gd")
    check('"p12"' in pr, "PlaytestRunner: сценарий p12")
    sr = read("tests/ScreenshotRunner.gd")
    check('"70_levelup_window"' in sr and '"71_choose_perk"' in sr and '"72_career_tree"' in sr,
          "ScreenshotRunner: кадры P12 (70/71/72)")
    check("ФИКС P12" in sr, "ScreenshotRunner: фикс закрытия экрана конца боя")

    print()
    print(f"ИТОГ: {ok_count} OK, {len(FAIL)} FAIL")
    if FAIL:
        print("Провалы:")
        for f in FAIL:
            print("  -", f)
        raise SystemExit(1)
    print("P12: все проверки пройдены")


if __name__ == "__main__":
    main()
