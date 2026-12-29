# Окно инвентаря (мануал стр. 10-11 INVENTORY + скриншот): 3D-preview слева,
# сетка предметов справа, «Load: X.X kg / Y.Y kg» сверху, портрет героя,
# кнопки Journal/Equipment/Preview внизу. CanvasLayer layer=42 — между
# OptionsWindow (40) и SaveLoadWindow (45); подокна Equipment/Preview — 43/44.
# Открывается действием inventory (I/Tab) из TestBoot при ПУСТОМ ModalStack;
# регистрируется через ModalStack.push (иерархия Esc — docs/STATUS.md).
# Решения P4 (зафиксированы в STATUS):
#   1) основной способ действий — RMB-меню («Equip/Use/Split/Drop/Properties»),
#      реализованное СОБСТВЕННОЙ панелью, а не PopupMenu: детерминированная
#      позиция у курсора и явный порядок закрытия по Esc (drag&drop не делаем
#      по промпту);
#   2) Split делит стек пополам (стак 5 -> 3 + 2), ввод количества — P9;
#   3) Properties — встроенная панель поверх сетки (не отдельное модальное окно);
#   4) вес в «Load» = надетое + сумка (Inventory.get_total_load, см. BALANCE.md).
extends CanvasLayer

signal closed
signal drop_requested(item_id: String, count: int)

const GRID_COLUMNS: int = 10
const GRID_ROWS: int = 8
const CELL_SIZE: Vector2 = Vector2(54.0, 54.0)
const EMPTY_CELL_STYLE: Color = Color(0.09, 0.1, 0.12)

var _root: Control
var _dim: ColorRect
var _load_label: Label
var _name_label: Label
var _portrait_box: Control
var _grid: GridContainer
var _preview_container: SubViewportContainer
var _preview_model: Node3D
var _menu_panel: PanelContainer
var _menu_box: VBoxContainer
var _menu_actions: Array[String] = []
var _menu_stack_index: int = -1
var _props_panel: PanelContainer
var _props_title: Label
var _props_label: Label
var _sub_window: Node = null  # EquipmentWindow/PreviewWindow, открытые из этого окна
var _selected_stack: int = -1
var _preview_dragging: bool = false


func _ready() -> void:
        layer = 42
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()
        Events.inventory_changed.connect(_refresh)
        Events.active_character_changed.connect(_on_active_changed)
        Events.game_loaded.connect(_refresh)


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause") and not event.is_action_pressed("inventory"):
                return
        # Встроенные панели закрываются ПЕРВЫМИ (они не в ModalStack — окно остаётся top).
        if _props_panel != null and _props_panel.visible:
                _props_panel.visible = false
                get_viewport().set_input_as_handled()
                return
        if _menu_panel != null and _menu_panel.visible:
                _menu_panel.visible = false
                get_viewport().set_input_as_handled()
                return
        if ModalStack.top() != self:
                return
        close()
        get_viewport().set_input_as_handled()


func close() -> void:
        closed.emit()
        ModalStack.pop()
        if not ModalStack.is_any_open():
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------- Построение UI ----------

func _build_ui() -> void:
        _dim = ColorRect.new()
        _dim.color = Color(0.0, 0.0, 0.0, 0.55)
        _dim.set_anchors_preset(Control.PRESET_FULL_RECT)
        _dim.mouse_filter = Control.MOUSE_FILTER_STOP
        _dim.gui_input.connect(_on_dim_input)
        add_child(_dim)

        var center := CenterContainer.new()
        center.set_anchors_preset(Control.PRESET_FULL_RECT)
        center.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(center)

        var panel := PanelContainer.new()
        panel.mouse_filter = Control.MOUSE_FILTER_STOP
        panel.add_theme_stylebox_override("panel", _panel_style())
        center.add_child(panel)

        var margin := MarginContainer.new()
        margin.add_theme_constant_override("margin_left", 14)
        margin.add_theme_constant_override("margin_right", 14)
        margin.add_theme_constant_override("margin_top", 10)
        margin.add_theme_constant_override("margin_bottom", 10)
        panel.add_child(margin)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 8)
        margin.add_child(column)

        # --- Шапка: портрет, имя/уровень, Load, Close ---
        var header := HBoxContainer.new()
        header.add_theme_constant_override("separation", 12)
        column.add_child(header)
        _portrait_box = ColorRect.new()
        _portrait_box.custom_minimum_size = Vector2(52.0, 52.0)
        header.add_child(_portrait_box)
        var title_box := VBoxContainer.new()
        title_box.add_theme_constant_override("separation", 2)
        title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        header.add_child(title_box)
        _name_label = Assets.make_label("", 20)
        _name_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        title_box.add_child(_name_label)
        _load_label = Assets.make_label(Loc.t("Load: 0.0 kg / 0.0 kg"), 16)
        title_box.add_child(_load_label)
        var close_button := Button.new()
        close_button.text = "X"
        close_button.custom_minimum_size = Vector2(36.0, 36.0)
        close_button.focus_mode = Control.FOCUS_NONE  # Tab — закрытие инвентаря, не фокус-навигация
        close_button.pressed.connect(close)
        header.add_child(close_button)

        # --- Тело: 3D-preview слева + сетка справа ---
        var body := HBoxContainer.new()
        body.add_theme_constant_override("separation", 12)
        column.add_child(body)

        var left := VBoxContainer.new()
        left.add_theme_constant_override("separation", 4)
        body.add_child(left)
        _preview_container = SubViewportContainer.new()
        _preview_container.stretch = true
        _preview_container.custom_minimum_size = Vector2(300.0, 430.0)
        _preview_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
        _preview_container.gui_input.connect(_on_preview_input)
        left.add_child(_preview_container)
        var preview_hint := Assets.make_label(Loc.t("LMB drag — rotate model"), 13)
        preview_hint.modulate = Color(1.0, 1.0, 1.0, 0.6)
        left.add_child(preview_hint)
        _build_preview_scene()

        var right := VBoxContainer.new()
        right.add_theme_constant_override("separation", 4)
        right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        body.add_child(right)
        var grid_hint := Assets.make_label(Loc.t("LMB — select, RMB — actions"), 13)
        grid_hint.modulate = Color(1.0, 1.0, 1.0, 0.6)
        right.add_child(grid_hint)
        var scroll := ScrollContainer.new()
        scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
        scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
        right.add_child(scroll)
        _grid = GridContainer.new()
        _grid.columns = GRID_COLUMNS
        _grid.add_theme_constant_override("h_separation", 4)
        _grid.add_theme_constant_override("v_separation", 4)
        _grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        scroll.add_child(_grid)

        # --- Низ: кнопки как на скриншоте стр. 11 ---
        var footer := HBoxContainer.new()
        footer.add_theme_constant_override("separation", 10)
        column.add_child(footer)
        footer.add_child(_make_footer_button(Loc.t("Journal"), _on_journal_pressed))
        footer.add_child(_make_footer_button(Loc.t("Equipment"), _on_equipment_pressed))
        footer.add_child(_make_footer_button(Loc.t("Preview"), _on_preview_pressed))
        var footer_hint := Assets.make_label(Loc.t("RMB — menu, Esc — close"), 13)
        footer_hint.modulate = Color(1.0, 1.0, 1.0, 0.6)
        footer_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        footer_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
        footer_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        footer.add_child(footer_hint)

        _build_menu_panel()
        _build_props_panel()


## Отдельный мини-мир превью: own_world_3d обязателен, иначе увидим тестовый мир.
func _build_preview_scene() -> void:
        var vp := SubViewport.new()
        vp.own_world_3d = true
        vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
        _preview_container.add_child(vp)
        var env := Environment.new()
        env.background_mode = Environment.BG_COLOR
        env.background_color = Color(0.07, 0.09, 0.11)
        env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
        env.ambient_light_color = Color(0.75, 0.75, 0.8)
        env.ambient_light_energy = 0.7
        var world_env := WorldEnvironment.new()
        world_env.environment = env
        vp.add_child(world_env)
        var sun := DirectionalLight3D.new()
        sun.rotation_degrees = Vector3(-45.0, -30.0, 0.0)
        vp.add_child(sun)
        var camera := Camera3D.new()
        camera.position = Vector3(0.0, 1.15, 2.6)
        camera.rotation_degrees = Vector3(-5.0, 0.0, 0.0)
        vp.add_child(camera)
        _preview_model = (load("res://scripts/ui/CharacterPreviewModel.gd") as GDScript).new()
        vp.add_child(_preview_model)


func _build_menu_panel() -> void:
        _menu_panel = PanelContainer.new()
        _menu_panel.visible = false
        _menu_panel.mouse_filter = Control.MOUSE_FILTER_STOP
        _menu_panel.add_theme_stylebox_override("panel", _panel_style())
        _menu_panel.z_index = 10
        _menu_box = VBoxContainer.new()
        _menu_box.add_theme_constant_override("separation", 4)
        _menu_panel.add_child(_menu_box)
        _add_overlay(_menu_panel)


func _build_props_panel() -> void:
        _props_panel = PanelContainer.new()
        _props_panel.visible = false
        _props_panel.mouse_filter = Control.MOUSE_FILTER_STOP
        _props_panel.add_theme_stylebox_override("panel", _panel_style())
        _props_panel.z_index = 10
        _props_panel.set_anchors_preset(Control.PRESET_CENTER)
        _props_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
        _props_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
        var box := VBoxContainer.new()
        box.add_theme_constant_override("separation", 8)
        box.custom_minimum_size = Vector2(420.0, 320.0)
        _props_panel.add_child(box)
        _props_title = Assets.make_label("", 18)
        _props_title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        box.add_child(_props_title)
        _props_label = Assets.make_label("", 14)
        _props_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _props_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
        box.add_child(_props_label)
        var close := Button.new()
        close.text = Loc.t("Close")
        close.custom_minimum_size = Vector2(120.0, 32.0)
        close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        close.pressed.connect(func() -> void: _props_panel.visible = false)
        box.add_child(close)
        _add_overlay(_props_panel)


## Оверлей-панели добавляются напрямую в CanvasLayer поверх содержимого окна.
func _add_overlay(node: Control) -> void:
        add_child(node)


func _panel_style() -> StyleBoxFlat:
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
        style.border_color = Color(0.62, 0.55, 0.35)
        style.set_border_width_all(2)
        style.set_corner_radius_all(6)
        style.content_margin_left = 10.0
        style.content_margin_right = 10.0
        style.content_margin_top = 8.0
        style.content_margin_bottom = 8.0
        return style


func _make_footer_button(text: String, handler: Callable) -> Button:
        var button := Button.new()
        button.text = text
        button.custom_minimum_size = Vector2(120.0, 34.0)
        button.focus_mode = Control.FOCUS_NONE
        button.pressed.connect(handler)
        return button


# ---------- Обновление ----------

func _refresh() -> void:
        var ch := Game.get_active_character()
        if ch == null:
                _name_label.text = "Нет активного персонажа"
                _load_label.text = Loc.t("Load: 0.0 kg / 0.0 kg")
                _rebuild_grid(ch)
                return
        _name_label.text = Loc.t("%s: lvl %d") % [ch.data.loc_name(), ch.hero_level]
        # Портрет: перезаполняем нод каждый раз (текстура по пути, иначе цвет) — как PartyHUD.
        var texture := Assets.load_tex(ch.data.portrait_path)
        var new_portrait: Control = ColorRect.new()
        (new_portrait as ColorRect).color = ch.data.portrait_color
        if texture != null:
                var rect := TextureRect.new()
                rect.texture = texture
                rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
                rect.stretch_mode = TextureRect.STRETCH_SCALE
                new_portrait = rect
        new_portrait.custom_minimum_size = Vector2(52.0, 52.0)
        # Детерминированная замена нода портрета (replace_by зависит от версии — P4 UNVERIFIED снимаем).
        var portrait_parent := _portrait_box.get_parent()
        var portrait_index := _portrait_box.get_index()
        portrait_parent.remove_child(_portrait_box)
        _portrait_box.queue_free()
        portrait_parent.add_child(new_portrait)
        portrait_parent.move_child(new_portrait, portrait_index)
        _portrait_box = new_portrait
        var load_value := ch.get_total_load()
        var limit := ch.get_weight_limit()
        _load_label.text = Loc.t("Load: %.1f kg / %.1f kg") % [load_value, limit]
        # Перегруз — красный цвет подписи (визуальный сигнал перед P5-штрафами).
        _load_label.add_theme_color_override(
                "font_color", Color(0.9, 0.35, 0.3) if load_value > limit else Color(0.9, 0.9, 0.9))
        _rebuild_grid(ch)
        if _preview_model != null:
                _preview_model.rebuild(ch)


func _rebuild_grid(ch: Character) -> void:
        for child in _grid.get_children():
                _grid.remove_child(child)
                child.queue_free()
        if ch == null:
                return
        var stacks := ch.inventory.get_all_stacks()
        var cells_needed: int = maxi(GRID_COLUMNS * GRID_ROWS, stacks.size())
        cells_needed = int(ceil(float(cells_needed) / float(GRID_COLUMNS))) * GRID_COLUMNS
        for i in range(cells_needed):
                if i < stacks.size():
                        _grid.add_child(_make_cell(ch, stacks[i], i))
                else:
                        _grid.add_child(_make_empty_cell())
        if _selected_stack >= stacks.size():
                _selected_stack = -1


func _make_cell(ch: Character, stack: Dictionary, stack_index: int) -> Button:
        var item := DB.get_item_data(String(stack.get("item_id", "")))
        var count := int(stack.get("count", 0))
        var button := Button.new()
        button.custom_minimum_size = CELL_SIZE
        button.focus_mode = Control.FOCUS_NONE
        button.clip_text = true
        var count_text := "x%d" % count if count > 1 else ""
        if item == null:
                button.tooltip_text = Loc.t("??? (unknown item)")
                _style_cell(button, Color(0.35, 0.3, 0.3))
                button.text = count_text
        else:
                button.tooltip_text = item.loc_name()
                var texture := Assets.load_tex(item.icon_path)
                if texture != null:
                        button.icon = texture
                        button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
                        button.expand_icon = true
                else:
                        _style_cell(button, ItemData.color_for_type(item.item_type))
                button.text = count_text
        button.pressed.connect(_on_cell_pressed.bind(stack_index))
        button.gui_input.connect(_on_cell_gui_input.bind(ch, stack, stack_index))
        if stack_index == _selected_stack:
                button.self_modulate = Color(1.35, 1.35, 1.1)
        return button


## Пустая ячейка — тёмный квадрат (мануал: сетка инвентаря).
func _make_empty_cell() -> Button:
        var button := Button.new()
        button.custom_minimum_size = CELL_SIZE
        button.focus_mode = Control.FOCUS_NONE
        button.disabled = true
        _style_cell(button, EMPTY_CELL_STYLE)
        return button


func _style_cell(button: Button, color: Color) -> void:
        var normal := StyleBoxFlat.new()
        normal.bg_color = color
        normal.border_color = Color(0.2, 0.2, 0.22)
        normal.set_border_width_all(1)
        normal.set_corner_radius_all(4)
        button.add_theme_stylebox_override("normal", normal)
        button.add_theme_stylebox_override("disabled", normal)
        var hover := StyleBoxFlat.new()
        hover.bg_color = color.lightened(0.18)
        hover.border_color = Color(0.62, 0.55, 0.35)
        hover.set_border_width_all(1)
        hover.set_corner_radius_all(4)
        button.add_theme_stylebox_override("hover", hover)
        var pressed := StyleBoxFlat.new()
        pressed.bg_color = color.darkened(0.15)
        pressed.border_color = Color(0.9, 0.82, 0.55)
        pressed.set_border_width_all(2)
        pressed.set_corner_radius_all(4)
        button.add_theme_stylebox_override("pressed", pressed)


# ---------- Ввод ячеек и RMB-меню ----------

func _on_cell_pressed(stack_index: int) -> void:
        # ЛКМ — выбрать/подсветить (задел под будущие действия, промпт P4).
        _menu_panel.visible = false
        _selected_stack = stack_index
        _refresh()


func _on_cell_gui_input(event: InputEvent, ch: Character, stack: Dictionary, stack_index: int) -> void:
        var mb := event as InputEventMouseButton
        if mb == null or not mb.pressed:
                return
        if mb.button_index == MOUSE_BUTTON_RIGHT:
                # ФИКС P5 (минор приёмки P4.6): меню привязывается к ЯЧЕЙКЕ
                # (global rect кнопки), а не к «застывшему» курсору — раньше при
                # захваченной мыши меню прыгало к (0,0) с clamp-смещением от клика.
                var anchor := get_viewport().get_mouse_position()
                # Ищем кнопку-ячейку среди детей грида по индексу — детерминированно.
                var idx := stack_index
                if idx >= 0 and idx < _grid.get_child_count():
                        var node := _grid.get_child(idx) as Control
                        if node != null:
                                anchor = node.get_global_rect().position + Vector2(CELL_SIZE.x * 0.5, 0.0)
                _open_cell_menu(ch, stack, stack_index, anchor)


## RMB-меню действий (решение P4: собственная панель вместо PopupMenu).
## anchor_pos — точка привязки (центр верхнего края ячейки); <= 0 — курсор.
func _open_cell_menu(ch: Character, stack: Dictionary, stack_index: int, anchor_pos: Vector2 = Vector2(-1, -1)) -> void:
        _selected_stack = stack_index
        var item := DB.get_item_data(String(stack.get("item_id", "")))
        if item == null:
                return
        # Пересобираем панель меню под этот стек.
        if _menu_box != null:
                _menu_panel.remove_child(_menu_box)
                _menu_box.queue_free()
        _menu_box = VBoxContainer.new()
        _menu_box.add_theme_constant_override("separation", 4)
        _menu_panel.add_child(_menu_box)
        _menu_actions.clear()
        _menu_stack_index = stack_index
        var count := int(stack.get("count", 0))
        if item.is_equippable() and not item.soulbound and not ch.data.soulbound_items.has(item.id) \
                        and ch.equipment.can_equip(item, ch.equipment.preferred_slot(item)):
                _menu_actions.append("equip")
        if item.is_usable():
                _menu_actions.append("use")
        if count > 1:
                _menu_actions.append("split")
        _menu_actions.append("drop")
        _menu_actions.append("properties")
        for i in range(_menu_actions.size()):
                _menu_box.add_child(_make_menu_button(_menu_caption(_menu_actions[i], item), i))
        # Позиция: привязка к ячейке (P5) или у курсора, с зажимом в экран.
        var mouse := anchor_pos
        if mouse.x <= 0.0 and mouse.y <= 0.0:
                mouse = get_viewport().get_mouse_position()
        var panel_size := Vector2(150.0, 34.0 * _menu_actions.size() + 16.0)
        var vp_size := get_viewport().get_visible_rect().size
        mouse.x = clampf(mouse.x, 4.0, vp_size.x - panel_size.x - 4.0)
        mouse.y = clampf(mouse.y, 4.0, vp_size.y - panel_size.y - 4.0)
        _menu_panel.position = mouse
        _menu_panel.visible = true


func _menu_caption(action: String, item: ItemData) -> String:
        match action:
                "equip":
                        var slot_caption := String(Equipment.SLOT_LABELS.get(item.equip_slot, item.equip_slot))
                        return Loc.t("Equip (%s)") % (Loc.t("Artifact I") if item.item_type == "artifact" else Loc.t(slot_caption))
                "use":
                        return Loc.t("Use")
                "split":
                        return Loc.t("Split half")
                "drop":
                        return Loc.t("Drop")
                "properties":
                        return Loc.t("Properties")
        return action


func _make_menu_button(text: String, action_index: int) -> Button:
        var button := Button.new()
        button.text = text
        button.custom_minimum_size = Vector2(140.0, 30.0)
        button.focus_mode = Control.FOCUS_NONE
        button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        button.pressed.connect(_on_menu_action.bind(action_index))
        return button


func _on_menu_action(action_index: int) -> void:
        _menu_panel.visible = false
        if action_index < 0 or action_index >= _menu_actions.size():
                return
        var ch := Game.get_active_character()
        if ch == null:
                return
        var stacks := ch.inventory.get_all_stacks()
        if _menu_stack_index < 0 or _menu_stack_index >= stacks.size():
                return
        var stack := stacks[_menu_stack_index]
        var item_id := String(stack.get("item_id", ""))
        var count := int(stack.get("count", 0))
        match _menu_actions[action_index]:
                "equip":
                        var item := DB.get_item_data(item_id)
                        if item != null:
                                ch.equip_from_inventory(item_id, ch.equipment.preferred_slot(item))
                "use":
                        ch.use_item(item_id)
                "split":
                        # Split половины стека (стак 5 -> 3 + 2; решение P4, ввод числа — P9).
                        var half := maxi(int(count / 2.0), 1)
                        if ch.inventory.split_stack(item_id, half):
                                Events.inventory_changed.emit()
                "drop":
                        # Сначала снимаем из сумки; GroundItem спавнит TestBoot по сигналу.
                        if ch.drop_from_inventory(item_id, count):
                                drop_requested.emit(item_id, count)
                "properties":
                        _show_properties(item_id)


func _on_dim_input(event: InputEvent) -> void:
        # Клик мимо меню/панелей закрывает их (панель свойств закрывается по Esc/Close).
        var mb := event as InputEventMouseButton
        if mb == null or not mb.pressed:
                return
        if _menu_panel.visible:
                _menu_panel.visible = false


func _show_properties(item_id: String) -> void:
        var item := DB.get_item_data(item_id)
        if item == null:
                return
        _props_title.text = item.loc_name()
        _props_label.text = item.properties_text()
        _props_panel.visible = true


# ---------- 3D-preview: вращение модели ----------

func _on_preview_input(event: InputEvent) -> void:
        var mb := event as InputEventMouseButton
        if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
                _preview_dragging = mb.pressed
                return
        var motion := event as InputEventMouseMotion
        if motion != null and _preview_dragging and _preview_model != null:
                # Локальный yaw модели (промпт P4: мышь вращает модель в превью).
                _preview_model.rotation.y -= motion.relative.x * 0.01


# ---------- Кнопки низа и подокна ----------

func _on_journal_pressed() -> void:
        print("InventoryWindow: Journal — окно журнала появится на этапе P8")


## Equipment/Preview открываются ПОВЕРХ инвентаря (push в ModalStack),
## Esc закрывает подокно и возвращает инвентарь — как Options поверх EscMenu.
func _on_equipment_pressed() -> void:
        if _sub_window != null:
                return
        _sub_window = (load("res://scripts/ui/EquipmentWindow.gd") as GDScript).new()
        add_child(_sub_window)
        ModalStack.push(_sub_window)
        _sub_window.connect("closed", _on_sub_window_closed)


func _on_preview_pressed() -> void:
        if _sub_window != null:
                return
        _sub_window = (load("res://scripts/ui/PreviewWindow.gd") as GDScript).new()
        add_child(_sub_window)
        ModalStack.push(_sub_window)
        _sub_window.connect("closed", _on_sub_window_closed)


func _on_sub_window_closed() -> void:
        _sub_window = null


func _on_active_changed(_index: int) -> void:
        _refresh()
