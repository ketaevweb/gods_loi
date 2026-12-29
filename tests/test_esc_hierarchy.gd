# test_esc_hierarchy.gd — ГЛАВНЫЙ тест P4.5: иерархия Esc/окон через РЕАЛЬНЫЕ
# WorldRoot/окна/ModalStack. Ввод симулируется ПРЯМЫМИ вызовами обработчиков
# (_unhandled_input с синтетическим InputEventAction) — детерминированно в
# headless; реальный keyboard-dispatch — отдельный информационный проб.
# Дополнительно закрывает UNVERIFIED_API P4: RMB-clamp (#3), SubViewport API
# (#1, уровень API), rebuild без задвоения (#6), Label3D GroundItem (#4, наличие).
extends RefCounted

var world: Variant = null


func run_all() -> void:
        world = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(world)
        await _two_frames()
        _test_ground_items_spawned()
        _test_pickup_nothing_far()
        await _test_pickup_near()
        await _test_drop_spawns_ground_item()
        _test_esc_menu_open_close()
        _test_options_over_esc_menu()
        _test_stats_equipment_nesting()
        _test_stats_preview_nesting()
        _test_inventory_and_world_gate()
        await _test_inventory_panels()
        await _test_preview_rebuild_no_duplication()
        await _test_real_input_dispatch_probe()
        # Финальная уборка: стек пуст, мир освобождён.
        Assert.begin_case("esc: уборка — стек пуст, мир освобождён")
        Assert.assert_false(ModalStack.is_any_open(), "ModalStack пуст после всех кейсов")
        world.queue_free()
        await _two_frames()
        Assert.assert_false(ModalStack.is_any_open(), "и после queue_free мира стек не «залип»")
        Assert.end_case()


# ---------- GroundItem / pickup / drop ----------

func _test_ground_items_spawned() -> void:
        # P7 (BLOCK 0.4): P4-тестовые предметы больше НЕ на земле — они переехали
        # в сундук castle_storage; земля чиста, сундук в группе chests с Label3D.
        Assert.begin_case("ground_item: земля замка чиста (P4-набор в сундуке), сундук заспавлен")
        Assert.assert_eq(_ground_nodes().size(), 0, "0 GroundItem в замке (P4-набор убран в сундук)")
        var chests := _chest_nodes()
        Assert.assert_eq(chests.size(), 1, "1 сундук castle_storage в сцене")
        var chest := chests[0] as Chest if chests.size() > 0 else null
        Assert.assert_not_null(chest, "узел группы — Chest")
        if chest != null:
                Assert.assert_eq(chest.chest_id, "castle_storage", "chest_id == castle_storage")
                Assert.assert_eq(chest.items.size(), 3, "лут: iron_dagger/minor_heal_potion/bread x3")
                Assert.assert_true(_has_label3d(chest), "у сундука Label3D с текстом")
        Assert.end_case()


func _has_label3d(node: Node) -> bool:
        for child in node.get_children():
                if child is Label3D and not String(child.text).is_empty():
                        return true
        return false


func _test_pickup_nothing_far() -> void:
        Assert.begin_case("pickup: далеко от предметов — ничего не подобрано, не падаем")
        var before := _ground_count()
        world._player.global_position = Vector3(0.0, 1.0, 0.0)
        world._try_pickup()
        Assert.assert_eq(_ground_count(), before, "предметы остались на земле")
        Assert.end_case()


func _test_pickup_near() -> void:
        # P7: на земле замка предметов больше нет — бросаем bread перед игроком
        # (тот же путь, что RMB-Drop) и подбираем E-кнопкой.
        Assert.begin_case("pickup: drop bread -> E подобрал в инвентарь, предмет исчез")
        var ch := Game.get_active_character()
        var before_inv := ch.inventory.count_item("bread")
        world._on_inventory_drop("bread", 1)
        await _two_frames()
        var before := _ground_count()
        Assert.assert_eq(before, 1, "bread на земле после drop")
        world._try_pickup()
        await _two_frames()  # queue_free предмета сработает к концу кадра
        Assert.assert_eq(ch.inventory.count_item("bread"), before_inv + 1, "bread в сумке")
        Assert.assert_eq(_ground_count(), before - 1, "GroundItem исчез с земли")
        Assert.end_case()


func _test_drop_spawns_ground_item() -> void:
        Assert.begin_case("drop: drop_requested спавнит GroundItem перед игроком с Label3D")
        var before := _ground_count()
        world._on_inventory_drop("bread", 2)  # тот же путь, что RMB-Drop из окна
        await _two_frames()
        Assert.assert_eq(_ground_count(), before + 1, "новый GroundItem на земле")
        Assert.assert_true(_ground_count() > 0, "группа не пуста")
        var last := _ground_nodes()[_ground_count() - 1] as GroundItem
        Assert.assert_not_null(last, "новый узел — GroundItem")
        if last != null:
                Assert.assert_eq(last.item_id, "bread", "item_id == bread")
                Assert.assert_eq(last.count, 2, "count == 2")
        Assert.end_case()


func _ground_nodes() -> Array:
        return Engine.get_main_loop().root.get_tree().get_nodes_in_group("ground_items")


func _chest_nodes() -> Array:
        return Engine.get_main_loop().root.get_tree().get_nodes_in_group("chests")


func _ground_count() -> int:
        return _ground_nodes().size()


# ---------- Иерархия Esc (P3 + P4) ----------

func _act(action: String) -> InputEventAction:
        var ev := InputEventAction.new()
        ev.action = StringName(action)
        ev.pressed = true
        return ev


func _top_script() -> String:
        var top := ModalStack.top()
        if top == null:
                return ""
        return String(top.get_script().resource_path.get_file())


func _test_esc_menu_open_close() -> void:
        Assert.begin_case("esc: EscMenu открывается из мира и закрывается по Esc")
        Assert.assert_false(ModalStack.is_any_open(), "перед тестом стек пуст")
        world._unhandled_input(_act("pause"))
        Assert.assert_eq(_top_script(), "EscMenu.gd", "EscMenu открыт и верх стека")
        var menu := ModalStack.top()
        menu._unhandled_input(_act("pause"))  # Esc == Continue (мануал p.7)
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл EscMenu")
        Assert.end_case()


func _test_options_over_esc_menu() -> void:
        Assert.begin_case("esc: Options поверх EscMenu -> Esc закрывает Options, меню живо")
        world._unhandled_input(_act("pause"))
        var menu := ModalStack.top()
        Assert.assert_eq(_top_script(), "EscMenu.gd", "EscMenu открыт")
        menu._on_options()  # кнопка Options
        Assert.assert_eq(_top_script(), "OptionsWindow.gd", "OptionsWindow поверх EscMenu")
        Assert.assert_eq(ModalStack._stack.size(), 2, "в стеке EscMenu + OptionsWindow")
        var options := ModalStack.top()
        options._unhandled_input(_act("pause"))
        Assert.assert_eq(_top_script(), "EscMenu.gd", "после Esc — снова EscMenu")
        menu._unhandled_input(_act("pause"))
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл EscMenu — стек пуст")
        Assert.end_case()


func _test_stats_equipment_nesting() -> void:
        Assert.begin_case("esc: Alt+I Stats -> Equipment поверх -> Esc возвращает статистику")
        world._unhandled_input(_act("stats"))
        Assert.assert_eq(_top_script(), "StatsWindow.gd", "StatsWindow открыт (Alt+I)")
        var stats := ModalStack.top()
        stats._on_equipment_pressed()  # кнопка Equipment
        Assert.assert_eq(_top_script(), "EquipmentWindow.gd", "EquipmentWindow поверх StatsWindow")
        Assert.assert_eq(ModalStack._stack.size(), 2, "в стеке Stats + Equipment")
        var equip := ModalStack.top()
        equip._unhandled_input(_act("pause"))
        Assert.assert_eq(_top_script(), "StatsWindow.gd", "Esc -> вернулась StatsWindow")
        stats._unhandled_input(_act("pause"))
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл StatsWindow — стек пуст")
        Assert.end_case()


func _test_stats_preview_nesting() -> void:
        Assert.begin_case("esc: Preview поверх Stats -> Esc -> Esc")
        world._unhandled_input(_act("stats"))
        var stats := ModalStack.top()
        stats._on_preview_pressed()
        Assert.assert_eq(_top_script(), "PreviewWindow.gd", "PreviewWindow поверх StatsWindow")
        var preview := ModalStack.top()
        preview._unhandled_input(_act("pause"))
        Assert.assert_eq(_top_script(), "StatsWindow.gd", "Esc -> StatsWindow")
        stats._unhandled_input(_act("pause"))
        Assert.assert_false(ModalStack.is_any_open(), "стек пуст")
        Assert.end_case()


func _test_inventory_and_world_gate() -> void:
        Assert.begin_case("esc: I/Tab инвентарь; мир ЗАГЕЙТЕН — Esc/I не открывают новое")
        world._unhandled_input(_act("inventory"))  # I/Tab
        Assert.assert_eq(_top_script(), "InventoryWindow.gd", "InventoryWindow открыт")
        # Esc из мира при открытом окне: WorldRoot гейтится is_any_open() — EscMenu НЕ открыт.
        world._unhandled_input(_act("pause"))
        Assert.assert_eq(_top_script(), "InventoryWindow.gd", "Esc мира проигнорирован — окно живо")
        world._unhandled_input(_act("inventory"))
        Assert.assert_eq(_top_script(), "InventoryWindow.gd", "повторный I/Tab не открывает второе окно")
        Assert.assert_eq(ModalStack._stack.size(), 1, "в стеке ровно одно окно")
        # Alt+I из мира тоже загейтван.
        world._unhandled_input(_act("stats"))
        Assert.assert_eq(_top_script(), "InventoryWindow.gd", "Alt+I мира проигнорирован")
        var inv := ModalStack.top()
        inv._unhandled_input(_act("pause"))
        Assert.assert_false(ModalStack.is_any_open(), "Esc закрыл InventoryWindow")
        Assert.end_case()


# ---------- UNVERIFIED_API P4 (#1, #3, #6) ----------

func _open_inventory() -> Variant:
        world._unhandled_input(_act("inventory"))
        return ModalStack.top()


func _close_inventory(inv: Variant) -> void:
        inv._unhandled_input(_act("pause"))
        await _two_frames()


func _test_inventory_panels() -> void:
        Assert.begin_case("inventory: RMB-панель у курсора с clamp (#3); SubViewport API (#1)")
        # Явный Variant: _open_inventory -> Node, но ниже нужны динамические члены окна
        # ( _menu_panel/_preview_container ) — Node их не декларирует (анализатор строго).
        var inv: Variant = _open_inventory()
        Assert.assert_eq(_top_script(), "InventoryWindow.gd", "инвентарь открыт для панельных кейсов")
        if _top_script() != "InventoryWindow.gd":
                Assert.end_case()
                return
        var ch := Game.get_active_character()
        var stacks := ch.inventory.get_all_stacks()
        Assert.assert_true(stacks.size() > 0, "в сумке есть стак для меню")
        if stacks.size() > 0:
                # Headless: get_mouse_position() == (0,0) — панель обязана clamp-нуться в экран.
                inv._open_cell_menu(ch, stacks[0], 0)
                var panel: Control = inv._menu_panel
                Assert.assert_true(panel.visible, "RMB-панель видима")
                var pos := panel.position
                Assert.assert_true(pos.x >= 4.0 and pos.y >= 4.0, "панель не уехала в отрицательные координаты (%s)" % str(pos))
                Assert.assert_true(pos.x < 1280.0 and pos.y < 720.0, "панель в пределах 1280x720 (%s)" % str(pos))
                panel.visible = false
        # SubViewport: own_world_3d, камера, текстура существуют (API-уровень; картинка — ручная).
        var vp := _find_subviewport(inv)
        Assert.assert_not_null(vp, "SubViewport превью найден")
        if vp != null:
                Assert.assert_true(vp.own_world_3d, "own_world_3d = true (мини-мир, не тестовая локация)")
                Assert.assert_not_null(vp.get_texture(), "get_texture() != null (API работает headless)")
                Assert.assert_not_null(vp.get_camera_3d(), "камера превью присутствует")
        await _close_inventory(inv)
        Assert.end_case()


func _find_subviewport(inv: Variant) -> SubViewport:
        var container: Node = inv._preview_container
        if container == null:
                return null
        for child in container.get_children():
                if child is SubViewport:
                        return child
        return null


func _test_preview_rebuild_no_duplication() -> void:
        Assert.begin_case("preview: rebuild x2 не задваивает геометрию (#6)")
        var model := CharacterPreviewModel.new()
        Engine.get_main_loop().root.add_child(model)
        var ch := Game.get_active_character()  # vivien: weapon+armor+boots = 3 бокса
        model.rebuild(ch)
        await _two_frames()
        var expected := 1  # капсула
        for slot in Equipment.SLOT_ORDER:
                if not ch.equipment.get_equipped(slot).is_empty():
                        expected += 1
        Assert.assert_eq(model.get_children().size(), expected, "после первого rebuild: капсула + боксы надетого")
        model.rebuild(ch)  # повторный rebuild (аналог equip/unequip в живом окне)
        await _two_frames()
        Assert.assert_eq(model.get_children().size(), expected, "после повторного rebuild детей столько же — нет задвоения")
        model.rebuild(null)  # пустая заглушка
        await _two_frames()
        Assert.assert_eq(model.get_children().size(), 0, "rebuild(null) -> пустая модель")
        model.free()
        Assert.end_case()


# ---------- Реальный keyboard-dispatch (информационный) ----------

func _test_real_input_dispatch_probe() -> void:
        Assert.begin_case("esc: реальный dispatch через Input.parse_input_event (probe)")
        world._unhandled_input(_act("pause"))
        Assert.assert_eq(_top_script(), "EscMenu.gd", "EscMenu открыт для probe")
        Input.parse_input_event(_act("pause"))
        await _two_frames()
        if ModalStack.is_any_open() and _top_script() == "EscMenu.gd":
                # Headless-дисплей не доставляет parsed events — известное ограничение,
                # реальный порядок Esc требует ручной приёмки (см. docs/TESTING.md).
                print("[INFO] parse_input_event не доставлен в headless — логика покрыта прямыми вызовами, порядок Esc требует ручной приёмки")
                ModalStack.top()._unhandled_input(_act("pause"))
        else:
                Assert.assert_false(ModalStack.is_any_open(), "реальный Esc закрыл EscMenu")
        Assert.assert_false(ModalStack.is_any_open(), "после probe стек пуст")
        Assert.end_case()


func _two_frames() -> void:
        await Engine.get_main_loop().process_frame
        await Engine.get_main_loop().process_frame
