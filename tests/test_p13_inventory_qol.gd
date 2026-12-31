# test_p13_inventory_qol.gd — P13 BLOCK 1: SMART INVENTORY.
# Сортировка по display_name текущей локали (тесты — locale=en), фильтры по
# item_type, живой эфемерный поиск, панель «Сравнение» (iron_sword vs
# sword_rusty: урон +5..+8, ближний бой +5, вес +0.5 кг), double-click
# quick action (Equip/Use), weight bar (4 порога), персистентность
# sort/filter в Settings + эфемерность search (решение P13).
extends RefCounted

const WIN_SCRIPT: String = "res://scripts/ui/InventoryWindow.gd"


func run_all() -> void:
        await _frames(2)
        _test_static_filters_and_bar()
        _test_compare_with()
        await _test_window_sort_filter_search()
        await _test_window_compare_and_quick_action()
        _test_settings_persistence()


## Гигиена: снять ВСЁ снаряжение и очистить сумку — герои стартуют с надетым
## (Vivien: sword_rusty в weapon и т.п.), иначе точные счётчики в ассертах плывут.
func _strip_gear(ch: Character) -> void:
        for slot in ch.equipment.slots.keys():
                ch.equipment.slots[String(slot)] = ""
        ch.inventory.clear()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


## 1а: статические фильтры и пороги цвета weight bar (без окна).
func _test_static_filters_and_bar() -> void:
        Assert.begin_case("p13_inventory: filter_matches по типам + load_bar_color пороги")
        var scr: GDScript = load(WIN_SCRIPT)
        var sword: ItemData = DB.get_item_data("iron_sword")
        var bread: ItemData = DB.get_item_data("bread")
        var waterskin: ItemData = DB.get_item_data("waterskin_small")
        var helm: ItemData = DB.get_item_data("leather_cap") if DB.get_item_data("leather_cap") != null else sword
        var artifact: ItemData = DB.get_item_data("amulet_of_focus") if DB.get_item_data("amulet_of_focus") != null else sword
        Assert.assert_true(scr.filter_matches(sword, "all"), "all пропускает всё")
        Assert.assert_true(scr.filter_matches(sword, "weapons"), "weapon -> weapons")
        Assert.assert_false(scr.filter_matches(bread, "weapons"), "food НЕ weapons")
        Assert.assert_true(scr.filter_matches(waterskin, "food"), "water -> food (Food & Water)")
        Assert.assert_false(scr.filter_matches(bread, "potions"), "food НЕ potions")
        # Броня: shield/armor/helmet/boots/gloves.
        var shield: ItemData = DB.get_item_data("wooden_shield")
        if shield != null:
                Assert.assert_true(scr.filter_matches(shield, "armor"), "shield -> armor")
        Assert.assert_true(scr.filter_matches(helm, "armor"), "helmet -> armor")
        Assert.assert_true(scr.filter_matches(sword, "misc") == false or sword.item_type != "weapon",
                        "weapon НЕ misc")
        if artifact.item_type == "artifact":
                Assert.assert_true(scr.filter_matches(artifact, "misc"), "artifact -> misc (решение P13)")
        # Weight bar: <50% зелёный, 50-80 жёлтый, 80-95 оранжевый, >95 красный.
        Assert.assert_eq(scr.load_bar_color(20.0 / 65.0), Color(0.35, 0.75, 0.35), "ratio 0.31 -> зелёный")
        Assert.assert_eq(scr.load_bar_color(0.55), Color(0.85, 0.75, 0.3), "0.55 -> жёлтый")
        Assert.assert_eq(scr.load_bar_color(0.85), Color(0.9, 0.55, 0.25), "0.85 -> оранжевый")
        Assert.assert_eq(scr.load_bar_color(0.97), Color(0.9, 0.35, 0.3), "0.97 -> красный")
        Assert.end_case()


## 1б: ItemData.compare_with — разница «выбранное − экипированное».
func _test_compare_with() -> void:
        Assert.begin_case("p13_inventory: compare_with — iron_sword vs sword_rusty (+5..+8, +5, +0.5)")
        var iron: ItemData = DB.get_item_data("iron_sword")
        var rusty: ItemData = DB.get_item_data("sword_rusty")
        var diff: Dictionary = iron.compare_with(rusty)
        Assert.assert_eq(int(diff.get("damage_min", 0)), 5, "урон min +5")
        Assert.assert_eq(int(diff.get("damage_max", 0)), 8, "урон max +8")
        Assert.assert_eq(int(diff.get("bonus_melee", 0)), 5, "ближний бой +5")
        Assert.assert_true(absf(float(diff.get("weight", 0.0)) - 0.5) < 0.001, "вес +0.5")
        Assert.assert_eq(int(diff.get("value", 0)), 100, "цена +100")
        # Обратное сравнение — зеркальные знаки.
        var back: Dictionary = rusty.compare_with(iron)
        Assert.assert_eq(int(back.get("damage_min", 0)), -5, "обратно урон min -5")
        Assert.assert_true(absf(float(back.get("weight", 0.0)) + 0.5) < 0.001, "обратно вес -0.5")
        # Не-экипируемое и null.
        var bread: ItemData = DB.get_item_data("bread")
        Assert.assert_true(bread.compare_with(null).is_empty(), "other == null -> {}")
        var b2: Dictionary = bread.compare_with(DB.get_item_data("rat_tail"))
        Assert.assert_true(b2.has("weight"), "не-экипируемые сравнимы по весу/цене")
        Assert.end_case()


## 1в: окно — сортировка/фильтр/поиск/сброс.
func _test_window_sort_filter_search() -> void:
        Assert.begin_case("p13_inventory: окно — sort по имени, фильтры, живой поиск, сброс")
        Game.new_game(13010)
        var ch := Game.party[0]  # Vivien
        _strip_gear(ch)
        ch.add_to_inventory("iron_sword")
        ch.add_to_inventory("bread")
        ch.add_to_inventory("minor_heal_potion")
        ch.add_to_inventory("rat_tail", 2)
        var win: Node = (load(WIN_SCRIPT) as GDScript).new()
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(3)
        # Sort name_asc (locale=en): Bread, Iron sword, Minor healing potion, Rat tail.
        win.set_sort("name_asc")
        await _frames(1)
        var names: Array[String] = []
        for stack in win._current_stacks:
                names.append(String(DB.get_item_data(String(stack.get("item_id", ""))).loc_name()))
        Assert.assert_eq(names, ["Bread", "Iron sword", "Minor healing potion", "Rat tail"],
                        "name_asc алфавит EN: %s" % str(names))
        # name_desc — обратный порядок.
        win.set_sort("name_desc")
        await _frames(1)
        Assert.assert_eq(String(win._current_stacks[0].get("item_id", "")), "rat_tail", "name_desc: Rat tail первый")
        # weight_desc: Iron sword 3.0 кг первый (у Bread 0.3, Rat tail 0.2).
        win.set_sort("weight_desc")
        await _frames(1)
        Assert.assert_eq(String(win._current_stacks[0].get("item_id", "")), "iron_sword", "weight_desc: Iron sword первый")
        # value_asc: цены стеков — Bread 3, Rat tail 2x2=4, Minor heal 25, Iron 110.
        win.set_sort("value_asc")
        await _frames(1)
        Assert.assert_eq(String(win._current_stacks[0].get("item_id", "")), "bread", "value_asc: Bread (3) дешевле Rat tail (4)")
        Assert.assert_eq(String(win._current_stacks[1].get("item_id", "")), "rat_tail", "value_asc: Rat tail (4) второй")
        # Фильтр Weapons — только weapon.
        win.set_filter("weapons")
        win.set_sort("name_asc")
        await _frames(1)
        Assert.assert_eq(win._current_stacks.size(), 1, "Weapons: 1 предмет")
        Assert.assert_eq(String(win._current_stacks[0].get("item_id", "")), "iron_sword", "Weapons: Iron sword")
        # Фильтр Food — bread (+ вода, её нет).
        win.set_filter("food")
        await _frames(1)
        Assert.assert_eq(win._current_stacks.size(), 1, "Food: только Bread")
        Assert.assert_eq(String(win._current_stacks[0].get("item_id", "")), "bread", "Food: Bread")
        # Поиск живой и эфемерный.
        win.set_filter("all")
        win.set_search("sword")
        await _frames(1)
        Assert.assert_eq(win._current_stacks.size(), 1, "поиск 'sword': 1")
        Assert.assert_eq(String(win._current_stacks[0].get("item_id", "")), "iron_sword", "поиск 'sword': Iron sword")
        Assert.assert_false(Settings.values.has("inventory_search"), "search НЕ сохраняется (эфемерный)")
        Assert.assert_true(Settings.values.has("inventory_sort"), "sort сохраняется в Settings")
        Assert.assert_true(Settings.values.has("inventory_filter"), "filter сохраняется в Settings")
        # Сброс: sort=name_asc, filter=all, search пуст.
        win.reset_views()
        await _frames(1)
        Assert.assert_eq(String(win._sort_key), "name_asc", "сброс: sort name_asc")
        Assert.assert_eq(String(win._filter_key), "all", "сброс: filter all")
        Assert.assert_eq(String(win._search_text), "", "сброс: search пуст")
        Assert.assert_eq(win._current_stacks.size(), 4, "сброс: все 4 предмета видны")
        # Закрытие окна.
        win.close()
        await _frames(2)
        Assert.assert_false(ModalStack.is_any_open(), "ModalStack пуст после закрытия")
        Assert.end_case()


## 1г: панель «Сравнение» + double-click quick action.
func _test_window_compare_and_quick_action() -> void:
        Assert.begin_case("p13_inventory: Сравнение (Rusty vs Iron) + double-click Equip/Use")
        Game.new_game(13011)
        var ch := Game.party[0]
        _strip_gear(ch)
        # Экипируем Rusty sword, в сумку кладём Iron sword + bread + rat_tail.
        ch.add_to_inventory("sword_rusty")
        Assert.assert_true(ch.equip_from_inventory("sword_rusty", "weapon"), "Rusty sword надет")
        ch.add_to_inventory("iron_sword")
        ch.add_to_inventory("bread", 2)
        ch.add_to_inventory("rat_tail")
        var win: Node = (load(WIN_SCRIPT) as GDScript).new()
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(3)
        # Выбор Iron sword -> панель сравнения с «Экипировано: Rusty sword».
        var idx := -1
        for i in range(win._current_stacks.size()):
                if String(win._current_stacks[i].get("item_id", "")) == "iron_sword":
                        idx = i
        Assert.assert_true(idx >= 0, "Iron sword в видимых стеках")
        win._on_cell_pressed(idx)
        await _frames(1)
        Assert.assert_true(win._compare_panel.visible, "панель сравнения видна")
        var equipped_text := String(win._compare_equipped_label.text)
        var selected_text := String(win._compare_selected_label.text)
        var diff_text := String(win._compare_diff_label.text)
        Assert.assert_true(equipped_text.contains("Rusty sword"), "Экипировано: Rusty sword (%s)" % equipped_text)
        Assert.assert_true(selected_text.contains("Iron sword"), "Выбранное: Iron sword")
        Assert.assert_true(diff_text.contains("+5..+8"), "Разница: урон +5..+8 (%s)" % diff_text)
        Assert.assert_true(diff_text.contains("+5"), "Разница: ближний бой +5")
        Assert.assert_true(diff_text.contains("+0.5"), "Разница: вес +0.5")
        Assert.assert_true(diff_text.contains("#7dc87d"), "плюсы зелёным (bbcode)")
        Assert.assert_true(win._compare_equip_btn.visible, "кнопка «Надеть» видна")
        # «Надеть» — Iron sword в слоте, Rusty вернулся в сумку.
        win._on_compare_equip_pressed()
        await _frames(1)
        Assert.assert_eq(String(ch.equipment.get_equipped("weapon")), "iron_sword", "Надеть: iron_sword надет")
        Assert.assert_true(ch.inventory.count_item("sword_rusty") == 1, "Rusty вернулся в сумку")
        # double-click по экипируемому: rat_tail — не надевается (ingredient).
        var rat_stack := {"item_id": "rat_tail", "count": 1}
        win._quick_action(ch, rat_stack)
        Assert.assert_eq(String(ch.equipment.get_equipped("weapon")), "iron_sword", "double-click rat_tail: ничего")
        # double-click по bread: Use — Food +15, стак -1.
        var food_before := ch.food
        var bread_before := ch.inventory.count_item("bread")
        win._quick_action(ch, {"item_id": "bread", "count": 1})
        Assert.assert_true(absf(ch.food - food_before - 15.0) < 0.001, "double-click bread: Food +15")
        Assert.assert_eq(ch.inventory.count_item("bread"), bread_before - 1, "double-click bread: стак -1")
        # Событие double_click через gui_input (реальный путь ввода).
        var ev := InputEventMouseButton.new()
        ev.button_index = MOUSE_BUTTON_LEFT
        ev.pressed = true
        ev.double_click = true
        win._on_cell_gui_input(ev, ch, {"item_id": "bread", "count": 1}, 0)
        Assert.assert_eq(ch.inventory.count_item("bread"), bread_before - 2, "gui_input double_click: Use снова")
        win.close()
        await _frames(2)
        Assert.end_case()


## 1д: персистентность sort/filter в settings.json (search не пишется).
func _test_settings_persistence() -> void:
        Assert.begin_case("p13_inventory: sort/filter переживают save/load Settings")
        Settings.set_value("inventory_sort", "weight_asc")
        Settings.set_value("inventory_filter", "potions")
        Assert.assert_true(Settings.save_settings(), "settings.json записан")
        Assert.assert_true(Settings.load_settings(), "settings.json прочитан")
        Assert.assert_eq(String(Settings.get_value("inventory_sort")), "weight_asc", "sort пережил save/load")
        Assert.assert_eq(String(Settings.get_value("inventory_filter")), "potions", "filter пережил save/load")
        # Возврат к дефолтам (гигиена для других тестов).
        Settings.set_value("inventory_sort", "name_asc")
        Settings.set_value("inventory_filter", "all")
        Settings.save_settings()
        Assert.end_case()
