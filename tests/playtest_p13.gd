# playtest_p13.gd — флоу P13 (QoL 2.0) на реальном WorldRoot:
# smart inventory (sort/filter/search/compare/double-click) -> fast travel
# (клик по руне на WorldMap -> подтверждение -> 4 часа, автосейв) ->
# auto-consume (F12 × N до food < 25% — хлеб съеден) -> key rebind (Options ->
# Controls -> interact на F, сразу работает) -> ui scale 125% -> сейв/лоад
# несёт keybinds/visited/auto_consume.
extends RefCounted

const SAVE_SLOT: int = 2


func run_all() -> void:
        # ВСЕ кейсы — await (корутины; без await кейсы интерливятся и begin/end_case
        # перемешиваются — поймано на прогоне).
        await _test_inventory_qol_flow()
        await _test_fast_travel_flow()
        await _test_auto_consume_flow()
        await _test_keybind_flow()
        await _test_ui_scale_flow()
        await _test_save_load_step()
        await _cleanup(null)


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _spawn_world() -> Node:
        var world: Node = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(world)
        await _frames(4)
        return world


func _cleanup(world: Node) -> void:
        if world != null and is_instance_valid(world):
                world.queue_free()
        await _frames(2)
        if SaveSystem.slot_exists(SAVE_SLOT):
                SaveSystem.delete_slot(SAVE_SLOT)
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
        Settings.reset_keybinds()
        Settings.set_value("ui_scale", 1.0)
        Settings.apply_all()


## Шаг 1: инвентарь — sort/filter/search/compare/double-click.
func _test_inventory_qol_flow() -> void:
        Assert.begin_case("playtest_p13: inventory — sort/filter/search/compare/double-click")
        Game.new_game(12345)
        var ch := Game.get_active_character()
        for slot in ch.equipment.slots.keys():
                ch.equipment.slots[String(slot)] = ""
        ch.inventory.clear()
        ch.add_to_inventory("sword_rusty")
        ch.add_to_inventory("iron_sword")
        ch.add_to_inventory("bread", 2)
        var win: Node = (load("res://scripts/ui/InventoryWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(3)
        # search «sword» (locale=en) — живой фильтр: rusty+iron В СУМКЕ (ещё не надеты).
        win.set_search("sword")
        await _frames(1)
        Assert.assert_eq(win._current_stacks.size(), 2, "поиск 'sword': rusty+iron")
        # filter Weapons — уточнение.
        win.set_search("")
        win.set_filter("weapons")
        await _frames(1)
        Assert.assert_eq(win._current_stacks.size(), 2, "Weapons: rusty+iron")
        # Надеваем Rusty — железный остаётся в сумке для сравнения.
        Assert.assert_true(ch.equip_from_inventory("sword_rusty", "weapon"), "Rusty sword надет")
        await _frames(2)
        # Select iron sword -> «Сравнение».
        var iron_idx := -1
        for i in range(win._current_stacks.size()):
                if String(win._current_stacks[i].get("item_id", "")) == "iron_sword":
                        iron_idx = i
        win._on_cell_pressed(iron_idx)
        await _frames(1)
        Assert.assert_true(win._compare_panel.visible, "панель «Сравнение» открылась")
        Assert.assert_true(String(win._compare_equipped_label.text).contains("Rusty sword"), "Экипировано: Rusty sword")
        Assert.assert_true(String(win._compare_diff_label.text).contains("+5..+8"), "Разница урона +5..+8")
        # «Надеть» — быстрый эквип.
        win._on_compare_equip_pressed()
        await _frames(1)
        Assert.assert_eq(String(ch.equipment.get_equipped("weapon")), "iron_sword", "«Надеть»: iron_sword в слоте")
        win.reset_views()
        win.close()
        await _frames(2)
        Assert.assert_false(ModalStack.is_any_open(), "ModalStack пуст")
        Assert.end_case()


## Шаг 2: fast travel — WorldMap, клик по руне леса, подтверждение, 4 часа.
func _test_fast_travel_flow() -> void:
        Assert.begin_case("playtest_p13: fast travel — WorldMap клик -> «Да» -> 4 часа, автосейв")
        var world: Node = await _spawn_world()
        LocationManager.parent = world
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
        # В лес через выход-механику enter_location (visit), обратно в замок.
        LocationManager.enter_location("forest", false)
        await _frames(3)
        LocationManager.enter_location("castle", false)
        await _frames(3)
        Assert.assert_true(LocationManager.is_visited("forest"), "forest посещён")
        var time_before := Game.time_minutes
        # WorldMap: клик по руне forest.
        var win: Node = (load("res://scripts/ui/WorldMapWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(2)
        var raw: Dictionary = DB.get_location("forest")
        var rune_pos: Vector2 = win._map_to_world(LocationData._vec2(raw.get("map_position", [0.5, 0.5])))
        var mb := InputEventMouseButton.new()
        mb.button_index = MOUSE_BUTTON_LEFT
        mb.pressed = true
        mb.position = rune_pos
        win._on_map_gui_input(mb)
        await _frames(1)
        Assert.assert_true(win._travel_panel.visible, "панель «Путешествовать в ...?» открылась")
        Assert.assert_true(String(win._travel_label.text).contains("Outskirts"), "имя локации в подписи")
        # «Да» — путешествие.
        win._on_travel_yes()
        await _frames(3)
        Assert.assert_eq(String(Game.current_location), "forest", "fast travel: мы в лесу")
        Assert.assert_eq(Game.time_minutes, time_before + 240, "ровно 4 часа")
        Assert.assert_true(SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT), "автосейв после fast travel")
        Assert.assert_false(ModalStack.is_any_open(), "карта закрылась")
        # Возврат в замок пешим переходом (регрессия exit-механики).
        LocationManager.enter_location("castle", false)
        await _frames(2)
        Assert.assert_eq(String(Game.current_location), "castle", "регрессия: переход через выход работает")
        world.queue_free()
        await _frames(2)
        LocationManager.parent = null
        Assert.end_case()


## Шаг 3: auto-consume — F12 × N (debug_add_hour) до порога -> хлеб съеден.
## Settings задаём ЯВНО (threshold в settings.json мог остаться от прошлого
## прогона — непредсказуемо для ассертов).
func _test_auto_consume_flow() -> void:
        Assert.begin_case("playtest_p13: auto-consume — F12×N до порога, хлеб съеден")
        var world: Node = await _spawn_world()
        LocationManager.parent = world
        Game.new_game(12346)
        Settings.values["auto_consume_food"] = true
        Settings.values["auto_consume_threshold"] = 25
        var ch := Game.get_active_character()
        Assert.assert_true(ch.inventory.count_item("bread") > 0, "у героя есть хлеб (стартовый набор)")
        var bread_before := ch.inventory.count_item("bread")
        # F12 × 42: food 65 -> ~23% — ниже порога 25% => хлеб съеден.
        var f12 := InputEventKey.new()
        f12.physical_keycode = KEY_F12
        f12.pressed = true
        for i in range(42):
                Input.parse_input_event(f12)
                await _frames(1)
        Assert.assert_true(ch.inventory.count_item("bread") < bread_before, "хлеб съеден автоматически")
        Assert.assert_true(ch.food > 25.0, "food поднят выше порога (%.1f)" % ch.food)
        world.queue_free()
        await _frames(2)
        LocationManager.parent = null
        Assert.end_case()


## Шаг 4: keybind — Options -> Controls -> rebind interact на F -> работает.
func _test_keybind_flow() -> void:
        Assert.begin_case("playtest_p13: keybind — Options -> Controls -> interact = F")
        Settings.reset_keybinds()
        var options: Node = (load("res://scripts/ui/OptionsWindow.gd") as GDScript).new()
        options.show_with_context("in_game")
        Engine.get_main_loop().root.add_child(options)
        ModalStack.push(options)
        await _frames(2)
        # Кнопка «Управление...» — реальный обработчик.
        options._on_remap_pressed()
        await _frames(2)
        Assert.assert_true(ModalStack.is_any_open() and ModalStack.top() != options,
                        "ControlsWindow открыт поверх Options")
        var controls: Node = ModalStack.top()
        Assert.assert_eq(controls._rows.size(), 16, "16 действий в ControlsWindow")
        # Ловля клавиши: F.
        controls._begin_waiting("interact")
        await _frames(1)
        var key_event := InputEventKey.new()
        key_event.physical_keycode = KEY_F
        key_event.pressed = true
        controls._unhandled_input(key_event)
        await _frames(1)
        Assert.assert_true(Settings.effective_keybinds()["interact"][0] == KEY_F, "interact = F применён")
        # Закрываем Controls (Back) — Options остаётся.
        controls.close()
        await _frames(2)
        Assert.assert_true(ModalStack.is_any_open() and ModalStack.top() == options, "возврат в Options")
        options.close()
        await _frames(2)
        Assert.assert_false(ModalStack.is_any_open(), "ModalStack пуст")
        Assert.end_case()


func _test_ui_scale_flow() -> void:
        Assert.begin_case("playtest_p13: ui scale — 125% <-> 100%")
        Settings.set_value("ui_scale", 1.25)
        Settings.apply_all()
        Assert.assert_true(absf(Engine.get_main_loop().root.content_scale_factor - 1.25) < 0.001, "125% применён")
        Settings.set_value("ui_scale", 1.0)
        Settings.apply_all()
        Assert.assert_true(absf(Engine.get_main_loop().root.content_scale_factor - 1.0) < 0.001, "100% вернулся")
        Assert.end_case()


## Шаг 6: сейв/лоад несёт visited; keybinds/threshold живут в settings.json
## (решение P13: настройки игры НЕ в сейве) — проверяем их персистентность
## через save/load Settings.
func _test_save_load_step() -> void:
        Assert.begin_case("playtest_p13: сейв/лоад — visited в сейве; keybinds/threshold в settings")
        Settings.set_keybind("interact", [KEY_F])
        Settings.set_value("auto_consume_threshold", 30)
        LocationManager.parent = Engine.get_main_loop().root
        LocationManager.enter_location("forest", false)
        await _frames(2)
        Assert.assert_true(SaveSystem.save_slot(SAVE_SLOT), "сейв слот 2")
        Game.new_game(12347)
        Assert.assert_false(LocationManager.is_visited("forest"), "new_game: visited сброшен")
        Assert.assert_true(SaveSystem.load_slot(SAVE_SLOT), "лоад слот 2")
        Assert.assert_true(LocationManager.is_visited("forest"), "visited пережил сейв/лоад")
        Assert.assert_eq(String(Game.current_location), "forest", "current_location = forest")
        # Настройки: симуляция перезапуска (save -> load -> перерегистрация InputMap).
        Assert.assert_true(Settings.save_settings(), "settings.json записан")
        Assert.assert_true(Settings.load_settings(), "settings.json прочитан")
        Settings._register_input_map()
        Assert.assert_true(Settings.effective_keybinds()["interact"][0] == KEY_F, "keybind F пережил перезапуск (settings.json)")
        Assert.assert_eq(int(Settings.get_value("auto_consume_threshold")), 30, "threshold пережил перезапуск")
        LocationManager.parent = null
        Assert.end_case()
