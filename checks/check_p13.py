#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P13 (QoL 2.0 + accessibility).

1. BLOCK 0: карточки перков без обрезки (Button+VBox autowrap, width 220,
   card_min_height/card_desc_lines static), CareerWindow per-job_defs решение.
2. BLOCK 1 (smart inventory): Settings.inventory_sort/inventory_filter,
   InventoryWindow (sort/filter/search/reset, панель «Сравнение» + «Надеть»,
   weight bar, double-click quick action), ItemData.compare_with,
   Character.get_equipped_in_slot.
3. BLOCK 2 (fast travel): Game.world_flags.visited_locations + in_battle,
   LocationManager.can_fast_travel/fast_travel (4 часа, автосейв),
   WorldMapWindow панель «Путешествовать в ...? [Да/Нет]».
4. BLOCK 3 (auto-consume): Settings.auto_consume_food/threshold,
   Game.advance_time drain_supplies + _drain_supplies (1%/1.5% в час),
   Character.try_auto_consume (приоритет bread/dried_meat/trail_ration,
   waterskin_small/full), Camp без двойного дренажа, Options-контроль.
5. BLOCK 4 (key rebinding): Settings.REBINDABLE_ACTIONS (16)/DEFAULT_KEYBINDS/
   set_keybind/reset_keybinds, _register_input_map из оверрайдов,
   ControlsWindow (ловля клавиши, Esc-отмена, reset), Options «Управление...».
6. BLOCK 5 (ui scale): Settings.UI_SCALE_VALUES/_apply_ui_scale
   (content_scale_factor), Options «Interface scale» 75-150%.
7. Тесты/плеи: test_p13_* в TestRunner, playtest_p13 в PlaytestRunner.
8. Локализация: новые RU-ключи (Compare/Put on/Travel to/Yes/No/Not explored/
   Press a new key.../Interface scale/Auto eat and drink/сортировки/фильтры).
9. Регрессия: checks p1-p12 в репо, P12-структуры не тронуты.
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

    print("== P13 BLOCK 0: карточки перков без обрезки ==")
    luw = read("scripts/ui/LevelUpWindow.gd")
    check("const CARD_WIDTH: float = 220.0" in luw, "LevelUpWindow: CARD_WIDTH 220")
    check("static func card_min_height" in luw, "LevelUpWindow: card_min_height (static)")
    check("static func card_desc_lines" in luw, "LevelUpWindow: card_desc_lines (static)")
    check("AUTOWRAP_WORD_SMART" in luw, "LevelUpWindow: autowrap описаний")
    check("_make_perk_card" in luw, "LevelUpWindow: карточка Button+VBox")
    check("Font.get_multiline_string_size" in luw,
          "LevelUpWindow: детерминированный замер (headless-safe)")
    prog = read("docs/PROGRESSION.md")
    check("перк НЕ выбирается" in prog, "PROGRESSION: «Авто» = skip перка (BLOCK 0.3)")
    check("колонки per-job_defs сохранены" in prog, "PROGRESSION: решение CareerWindow (BLOCK 0.2)")
    tr = read("tests/TestRunner.gd")
    check("test_p13_block0.gd" in tr, "TestRunner: test_p13_block0")
    shot = read("tests/ScreenshotRunner.gd")
    check("_shot_career_kael" in shot, "ScreenshotRunner: 73_career_kael")

    print("== P13 BLOCK 1: smart inventory ==")
    settings = read("scripts/autoload/Settings.gd")
    check('"inventory_sort": "name_asc"' in settings, "Settings: inventory_sort default")
    check('"inventory_filter": "all"' in settings, "Settings: inventory_filter default")
    inv = read("scripts/ui/InventoryWindow.gd")
    check("const SORT_KEYS" in inv and "value_desc" in inv, "InventoryWindow: 7 сортировок")
    check("const FILTER_KEYS" in inv and '"food"' in inv, "InventoryWindow: 7 фильтров")
    check("static func filter_matches" in inv, "InventoryWindow: filter_matches (static)")
    check("static func load_bar_color" in inv, "InventoryWindow: load_bar_color (static)")
    check("func set_sort" in inv and "func set_filter" in inv, "InventoryWindow: set_sort/set_filter")
    check("func set_search" in inv, "InventoryWindow: set_search (эфемерный)")
    check("func reset_views" in inv, "InventoryWindow: reset_views")
    check("_compare_panel" in inv and '"Put on"' in inv, "InventoryWindow: панель «Сравнение» + «Надеть»")
    check("func _diff_bbcode" in inv, "InventoryWindow: bbcode разницы (зелёный/красный)")
    check("#e06a5a" in inv and "#7dc87d" in inv, "InventoryWindow: цвета плюс/минус")
    check("func _quick_action" in inv, "InventoryWindow: double-click quick action")
    check("double_click" in inv, "InventoryWindow: InputEventMouseButton.double_click")
    check("const GRID_ROWS: int = 6" in inv, "InventoryWindow: GRID_ROWS 6 (место под тулбар)")
    check("_menu_stack = stack.duplicate(true)" in inv, "InventoryWindow: слепок стека для RMB-меню")
    item = read("scripts/core/ItemData.gd")
    check("func compare_with" in item, "ItemData: compare_with")
    check('"damage_min"' in item and '"bonus_melee"' in item, "ItemData: ключи diff")
    chsrc = read("scripts/core/Character.gd")
    check("func get_equipped_in_slot" in chsrc, "Character: get_equipped_in_slot")

    print("== P13 BLOCK 2: fast travel ==")
    game = read("scripts/autoload/Game.gd")
    check('world_flags["visited_locations"] = [START_LOCATION]' in game,
          "Game: new_game -> visited=[castle]")
    check("var in_battle: bool = false" in game, "Game: флаг in_battle (не сериализуется)")
    check("in_battle = true" in game and "in_battle = false" in game,
          "Game: start/end_battle переключают флаг")
    check("world_flags[\"visited_locations\"] = [current_location]" in game,
          "Game: миграция старых сейвов (visited default)")
    loc = read("scripts/autoload/LocationManager.gd")
    check("const FAST_TRAVEL_MINUTES: int = 240" in loc, "LocationManager: 4 часа")
    check("func add_visited" in loc and "func is_visited" in loc, "LocationManager: visited API")
    check("func can_fast_travel" in loc, "LocationManager: can_fast_travel")
    check('"already_here"' in loc and '"not_visited"' in loc and '"in_battle"' in loc
          and '"modal_open"' in loc and '"not_unlocked"' in loc,
          "LocationManager: reason-ветки")
    check("ignore_modal: Node = null" in loc, "LocationManager: ignore_modal (карта сама модал)")
    check("func fast_travel" in loc, "LocationManager: fast_travel")
    check("enter_location(to, false, FAST_TRAVEL_MINUTES)" in loc,
          "LocationManager: время тратит enter_location (без двойного advance)")
    check("travel_minutes: int = 10" in loc, "LocationManager: параметр travel_minutes")
    check("add_visited(id)" in loc, "LocationManager: вход фиксирует посещение")
    wm = read("scripts/ui/WorldMapWindow.gd")
    check("_build_travel_panel" in wm, "WorldMap: панель подтверждения")
    check("_on_travel_yes" in wm and "_on_travel_no" in wm, "WorldMap: Да/Нет")
    check('Loc.t("Travel to")' in wm and 'Loc.t("4 hours in travel")' in wm,
          "WorldMap: подпись «Путешествовать в X? 4 часа»")
    check('Loc.t("Not explored")' in wm and 'Loc.t("You are here")' in wm,
          "WorldMap: «Не исследовано»/«Вы здесь»")
    check("fast_travel(target, self)" in wm, "WorldMap: fast_travel с ignore_modal=self")

    print("== P13 BLOCK 3: auto-consume ==")
    check('"auto_consume_food": true' in settings, "Settings: auto_consume_food default true")
    check('"auto_consume_threshold": 25' in settings, "Settings: порог 25 default")
    check("const FOOD_DRAIN_PER_HOUR: float = 1.0" in game, "Game: дренаж еды 1%/час")
    check("const WATER_DRAIN_PER_HOUR: float = 1.5" in game, "Game: дренаж воды 1.5%/час")
    check("func _drain_supplies" in game, "Game: _drain_supplies")
    check("func advance_time(minutes: int, drain_supplies: bool = true)" in game,
          "Game: advance_time(+drain_supplies)")
    check("ch.try_auto_consume(threshold)" in game, "Game: хук авто-подкрепления для партии")
    check('"auto_consume_food"' in game and 'Settings.get_value("auto_consume_food")' in game,
          "Game: гейт Settings.auto_consume_food")
    check("const AUTO_CONSUME_FOOD_IDS" in chsrc and '"bread", "dried_meat", "trail_ration"' in chsrc,
          "Character: приоритет еды bread->dried_meat->trail_ration")
    check("const AUTO_CONSUME_WATER_IDS" in chsrc and '"waterskin_small", "waterskin_full"' in chsrc,
          "Character: приоритет воды small->full")
    check("func try_auto_consume" in chsrc, "Character: try_auto_consume")
    check('BlackBox.log("auto_consume"' in chsrc, "Character: BlackBox auto_consume")
    camp = read("scripts/ui/CampWindow.gd")
    check("Game.advance_time(until_morning, false)" in camp, "Camp: без двойного дренажа")
    check("_add_auto_consume(list)" in read("scripts/ui/OptionsWindow.gd"),
          "Options: «Автоматически есть и пить» + порог")

    print("== P13 BLOCK 4: key rebinding ==")
    check("const REBINDABLE_ACTIONS" in settings, "Settings: REBINDABLE_ACTIONS")
    check("const DEFAULT_KEYBINDS" in settings, "Settings: DEFAULT_KEYBINDS")
    check("func effective_keybinds" in settings, "Settings: effective_keybinds")
    check("func set_keybind" in settings, "Settings: set_keybind")
    check("func reset_keybinds" in settings, "Settings: reset_keybinds")
    check("var binds := effective_keybinds()" in settings,
          "Settings: _register_input_map из оверрайдов")
    check("ALT_ACTIONS.has(String(action))" in settings, "Settings: ALT сохраняется за действием")
    check("events.append(_mouse(MOUSE_BUTTON_LEFT))" in settings,
          "Settings: ЛКМ-interact hardcoded")
    check('"keybinds": {}' in settings, "Settings: keybinds в DEFAULTS (сейв settings.json)")
    cw = read("scripts/ui/ControlsWindow.gd")
    check("const LAYER: int = 43" in cw, "ControlsWindow: layer 43")
    check("_begin_waiting" in cw and "_apply_keybind" in cw, "ControlsWindow: ловля клавиши")
    check("KEY_ESCAPE" in cw, "ControlsWindow: Esc = отмена режима")
    check('"Press a new key..."' in cw, "ControlsWindow: подсказка «Нажмите новую клавишу...»")
    check("_on_reset_pressed" in cw and "reset_keybinds()" in cw,
          "ControlsWindow: «Сбросить по умолчанию»")
    check('BlackBox.log("keybind.change"' in cw, "ControlsWindow: BlackBox keybind.change")
    check("OS.get_keycode_string" in cw, "ControlsWindow: отображение physical_keycode")
    check("ControlsWindow.gd" in read("scripts/ui/OptionsWindow.gd"),
          "Options: «Управление...» открывает ControlsWindow")

    print("== P13 BLOCK 5: ui scale ==")
    check("const UI_SCALE_VALUES: Array[float] = [0.75, 1.0, 1.25, 1.5]" in settings,
          "Settings: 4 допустимых масштаба")
    check("func _apply_ui_scale" in settings, "Settings: _apply_ui_scale")
    check("win.content_scale_factor = us" in settings, "Settings: Window.content_scale_factor")
    check("_apply_ui_scale()" in settings, "Settings: применение в apply_all")
    check("_add_ui_scale(list)" in read("scripts/ui/OptionsWindow.gd"),
          "Options: «Interface scale» OptionButton")

    print("== P13 BLOCK 6: тесты/плеи/локализация ==")
    for t in ["test_p13_block0.gd", "test_p13_inventory_qol.gd", "test_p13_fast_travel.gd",
              "test_p13_auto_consume.gd", "test_p13_keybinds.gd", "test_p13_ui_scale.gd"]:
        check(f"res://tests/{t}" in tr, f"TestRunner: {t}")
        check((PROJECT / "tests" / t).is_file(), f"tests/{t} в репо")
    pr = read("tests/PlaytestRunner.gd")
    check('"p13"' in pr, "PlaytestRunner: сценарий p13")
    check((PROJECT / "tests" / "playtest_p13.gd").is_file(), "tests/playtest_p13.gd в репо")
    ru = json.loads((PROJECT / "locale" / "strings_ru.json").read_text(encoding="utf-8"))
    for key in ["Compare", "Put on", "Selected:", "Equipped:", "Difference:", "Search...",
                "Reset", "Travel to", "4 hours in travel", "Yes", "No", "Not explored",
                "You are here", "Press a new key...", "Reset to defaults", "Change",
                "Interface scale", "Auto eat and drink", "Food/water threshold",
                "Name (A-Z)", "Weight (up)", "Food & Water"]:
        check(key in ru, f"strings_ru: «{key}»")
    check(ru.get("Name (A-Z)") == "Имя (А→Я)", "strings_ru: сортировка локализована (А→Я)")
    check(ru.get("Travel to") == "Путешествовать в", "strings_ru: «Путешествовать в»")
    for shot_name in ["80_inventory_sort_filter", "81_inventory_compare", "82_inventory_search",
                      "83_fast_travel_confirm", "84_controls_window", "85_ui_scale_125",
                      "86_auto_consume"]:
        check(f'"{shot_name}"' in shot, f"ScreenshotRunner: {shot_name}")

    print("== P13: регрессия ==")
    for i in range(1, 13):
        check((PROJECT / "checks" / f"check_p{i}.py").is_file(), f"checks/check_p{i}.py в репо")
    perks = json.loads((PROJECT / "data" / "perks.json").read_text(encoding="utf-8"))
    check(len(perks) == 20, f"perks.json: 20 перков (регрессия P12)")
    d_ru = json.loads((PROJECT / "locale" / "data_ru.json").read_text(encoding="utf-8"))
    check("perks.sharp_edge.description" in d_ru, "data_ru: perks-ключи не тронуты")

    print()
    print(f"ИТОГ: {ok_count} OK, {len(FAIL)} FAIL")
    if FAIL:
        print("ПРОВАЛЫ:")
        for f in FAIL:
            print(f"  - {f}")
    raise SystemExit(1 if FAIL else 0)


if __name__ == "__main__":
    main()
