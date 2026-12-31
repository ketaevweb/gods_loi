# test_p13_fast_travel.gd — P13 BLOCK 2: FAST TRAVEL (карта мира).
# visited_locations: new_game -> ["castle"], enter_location пополняет,
# сейв/лоад несёт; миграция старого сейва без ключа -> [current_location].
# can_fast_travel: ok / already_here / not_visited / not_unlocked / unknown /
# in_battle / modal_open. fast_travel: 4 часа (240 мин), локация сменена,
# автосейв slot_0 обновлён. WorldMap: клик по посещённой — панель «Да»;
# регрессия: ручной переход через exit-механику enter_location работает.
extends RefCounted

const AUTOSAVE_PATH: String = "user://saves/slot_0.json"


func run_all() -> void:
        await _frames(2)
        # ВСЕ кейсы с await жду последовательно (иначе begin/end_case перемешиваются
        # — корутина продолжает работать внутри чужого кейса).
        await _test_visited_locations()
        await _test_can_fast_travel_gates()
        await _test_fast_travel_execution()
        await _test_worldmap_travel_confirm()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


## 2а: посещённые локации — данные и сейв/лоад.
func _test_visited_locations() -> void:
        Assert.begin_case("p13_fast_travel: visited_locations — new_game/enter/save/load/миграция")
        Game.new_game(13020)
        Assert.assert_true(LocationManager.is_visited("castle"), "new_game: castle посещён")
        Assert.assert_false(LocationManager.is_visited("forest"), "new_game: forest НЕ посещён")
        # enter_location — лес становится посещённым (parent как в test_p5_locations).
        LocationManager.parent = Engine.get_main_loop().root
        Assert.assert_true(LocationManager.enter_location("forest", false), "enter forest ок")
        await _frames(2)
        Assert.assert_true(LocationManager.is_visited("forest"), "enter forest: forest посещён")
        Assert.assert_eq(String(Game.current_location), "forest", "current_location = forest")
        # Сейв/лоад несёт visited.
        var data := Game.serialize()
        Game.new_game(13021)
        Assert.assert_false(LocationManager.is_visited("forest"), "после new_game forest снова не посещён")
        Game.deserialize(data)
        Assert.assert_true(LocationManager.is_visited("forest"), "serialize/deserialize: forest вернулся")
        # Миграция старого сейва (P5-P12): ключ отсутствует -> [current_location].
        var old_save: Dictionary = data.duplicate(true)
        old_save["world_flags"] = {"unlocked_locations": ["castle", "forest"]}
        Game.deserialize(old_save)
        Assert.assert_true(LocationManager.is_visited("forest"),
                        "старый сейв: current_location (forest) считается посещённой")
        LocationManager.parent = null
        Assert.end_case()


## 2б: гейты can_fast_travel.
func _test_can_fast_travel_gates() -> void:
        Assert.begin_case("p13_fast_travel: can_fast_travel — все reason-ветки")
        Game.new_game(13022)
        # unknown-локация.
        var check: Dictionary = LocationManager.can_fast_travel("nowhere_land")
        Assert.assert_false(bool(check.get("ok", true)), "неизвестная локация -> не ok")
        Assert.assert_eq(String(check.get("reason", "")), "unknown", "reason = unknown")
        # already_here (castle == current).
        check = LocationManager.can_fast_travel("castle")
        Assert.assert_eq(String(check.get("reason", "")), "already_here", "в текущую -> already_here")
        # not_visited (forest не посещён).
        check = LocationManager.can_fast_travel("forest")
        Assert.assert_eq(String(check.get("reason", "")), "not_visited", "не посещённая -> not_visited")
        # modal_open (строгий вызов при открытом окне).
        var win: Node = (load("res://scripts/ui/WorldMapWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(2)
        check = LocationManager.can_fast_travel("castle")
        Assert.assert_eq(String(check.get("reason", "")), "already_here", "already_here важнее modal_open")
        LocationManager.parent = Engine.get_main_loop().root
        LocationManager.enter_location("forest", false)
        await _frames(2)
        check = LocationManager.can_fast_travel("castle")
        Assert.assert_false(bool(check.get("ok", true)), "открытая карта (строго) -> не ok")
        Assert.assert_eq(String(check.get("reason", "")), "modal_open", "reason = modal_open")
        # ignore_modal — карта сама не блокирует.
        check = LocationManager.can_fast_travel("castle", win)
        Assert.assert_true(bool(check.get("ok", false)), "ignore_modal=self -> ok")
        Assert.assert_eq(String(check.get("reason", "")), "", "reason пуст")
        # in_battle.
        Game.start_battle(["rat"])
        check = LocationManager.can_fast_travel("castle", win)
        Assert.assert_eq(String(check.get("reason", "")), "in_battle", "в бою -> in_battle")
        Game.end_battle("victory")
        check = LocationManager.can_fast_travel("castle", win)
        Assert.assert_true(bool(check.get("ok", false)), "после боя снова ok")
        win._close()
        await _frames(2)
        LocationManager.parent = null
        Assert.end_case()


## 2в: fast_travel — время +240, локация сменена, автосейв обновлён.
func _test_fast_travel_execution() -> void:
        Assert.begin_case("p13_fast_travel: fast_travel — 4 часа, локация, автосейв slot_0")
        LocationManager.parent = Engine.get_main_loop().root
        Game.new_game(13023)
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
        LocationManager.enter_location("forest", false)
        await _frames(2)
        LocationManager.enter_location("castle", false)
        await _frames(2)
        var time_before := Game.time_minutes
        var day_before := Game.day
        Assert.assert_true(LocationManager.fast_travel("forest"), "fast_travel вернул true")
        await _frames(2)
        Assert.assert_eq(String(Game.current_location), "forest", "текущая локация = forest")
        Assert.assert_eq(Game.time_minutes, time_before + 240, "время +240 (ровно 4 часа)")
        Assert.assert_eq(Game.day, day_before, "день не сменился (06:00 + 4ч = 10:00)")
        Assert.assert_true(SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT),
                        "автосейв slot_0 создан при fast_travel (is_from_load=false)")
        # Читаем файл напрямую (load_slot ПРИМЕНЯЕТ сейв — не годится для проверки).
        var text := FileAccess.get_file_as_string("user://saves/slot_0.json")
        var parsed: Variant = JSON.parse_string(text)
        Assert.assert_true(parsed is Dictionary, "slot_0.json читается")
        var saved: Dictionary = (parsed as Dictionary).get("game", {}) if parsed is Dictionary else {}
        Assert.assert_eq(String(saved.get("current_location", "")), "forest", "автосейв содержит forest")
        # Блокировка в бою.
        Game.start_battle(["rat"])
        Assert.assert_false(LocationManager.fast_travel("castle"), "fast_travel в бою -> false")
        Game.end_battle("victory")
        LocationManager.parent = null
        Assert.end_case()


## 2г: WorldMapWindow — клик по посещённой: панель «Да» сработает.
func _test_worldmap_travel_confirm() -> void:
        Assert.begin_case("p13_fast_travel: WorldMap — панель подтверждения, «Да» путешествует")
        LocationManager.parent = Engine.get_main_loop().root
        Game.new_game(13024)
        LocationManager.enter_location("forest", false)
        await _frames(2)
        LocationManager.enter_location("castle", false)
        await _frames(2)
        var win: Node = (load("res://scripts/ui/WorldMapWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(2)
        # Программный путь UI: выбор цели + «Да» (реальный клик по координатам карты
        # покрывает playtest; здесь детерминированный вызов обработчиков).
        win._travel_target = "forest"
        win._on_travel_yes()
        await _frames(2)
        Assert.assert_eq(String(Game.current_location), "forest", "«Да»: current_location = forest")
        Assert.assert_false(is_instance_valid(win) and win.is_inside_tree(),
                        "карта закрылась после путешествия")
        Assert.assert_false(ModalStack.is_any_open(), "ModalStack пуст")
        # «Нет» скрывает панель и не путешествует.
        var win2: Node = (load("res://scripts/ui/WorldMapWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(win2)
        ModalStack.push(win2)
        await _frames(2)
        win2._travel_target = "castle"
        win2._on_travel_no()
        await _frames(1)
        Assert.assert_eq(String(Game.current_location), "forest", "«Нет»: локация не сменилась")
        Assert.assert_false(win2._travel_panel.visible, "«Нет»: панель скрыта")
        win2._close()
        await _frames(2)
        LocationManager.parent = null
        Assert.end_case()
