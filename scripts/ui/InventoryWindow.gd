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
# P13 BLOCK 1 — SMART INVENTORY (критика «ужасный инвентарь», мануал p.10):
#   5) панель инструментов: Sort dropdown / Filter / поиск (живой, эфемерный) /
#      «Сброс»; sort+filter сохраняются в Settings (inventory_sort/filter),
#      search — НЕ сохраняется (эфемерный, решение P13);
#   6) панель «Сравнение»: ЛКМ по экипируемому — «Экипировано / Выбранное /
#      Разница» (плюсы зелёным, минусы красным, вес инвертирован: тяжелее =
#      минус) + кнопка «Надеть» (эквивалент RMB → Equip); расходники —
#      «Эффект: …»; не-экипируемое — панель скрыта (Properties как раньше);
#   7) weight bar под «Load»: зелёный <50%, жёлтый 50–80%, оранжевый 80–95%,
#      красный >95% от лимита;
#   8) double-click — быстрое действие: potion/food/water → Use,
#      экипируемое → Equip, ingredient/misc → ничего.
#   Сортировка/фильтр — по display_name ТЕКУЩЕЙ локали (решение P13:
#   locale=ru → «Ж…», locale=en → «I…»); Weight/Value — по СУММАРНОМУ весу/цене
#   стека (weight × count / value × count — «что несёт и чего стоит стак»).
#   Фильтр «Броня» = shield/armor/helmet/boots/gloves, «Прочее» = misc/artifact
#   (решение P13). GRID_ROWS 8→6 — место под тулбар и «Сравнение».
extends CanvasLayer

signal closed
signal drop_requested(item_id: String, count: int)

const GRID_COLUMNS: int = 10
const GRID_ROWS: int = 6
const CELL_SIZE: Vector2 = Vector2(54.0, 54.0)
const EMPTY_CELL_STYLE: Color = Color(0.09, 0.1, 0.12)

# P13 BLOCK 1: сортировки/фильтры (порядок = порядок пунктов UI).
const SORT_KEYS: Array[String] = ["name_asc", "name_desc", "type", "weight_asc", "weight_desc", "value_asc", "value_desc"]
const SORT_LABELS: Dictionary = {
        "name_asc": "Name (A-Z)", "name_desc": "Name (Z-A)", "type": "Type",
        "weight_asc": "Weight (up)", "weight_desc": "Weight (down)",
        "value_asc": "Value (up)", "value_desc": "Value (down)",
}
const FILTER_KEYS: Array[String] = ["all", "weapons", "armor", "potions", "ingredients", "food", "misc"]
const FILTER_LABELS: Dictionary = {
        "all": "All", "weapons": "Weapons", "armor": "Armor", "potions": "Potions",
        "ingredients": "Ingredients", "food": "Food & Water", "misc": "Misc",
}
const ARMOR_TYPES: Array[String] = ["shield", "armor", "helmet", "boots", "gloves"]

var _root: Control
var _dim: ColorRect
var _load_label: Label
var _weight_bar: ProgressBar
var _name_label: Label
var _portrait_box: Control
var _grid: GridContainer
var _preview_container: SubViewportContainer
var _preview_model: Node3D
var _menu_panel: PanelContainer
var _menu_box: VBoxContainer
var _menu_actions: Array[String] = []
var _menu_stack_index: int = -1
var _menu_stack: Dictionary = {}           # P13: стек, на который открыто меню
var _props_panel: PanelContainer
var _props_title: Label
var _props_label: Label
var _sub_window: Node = null  # EquipmentWindow/PreviewWindow, открытые из этого окна
var _selected_stack: int = -1
var _preview_dragging: bool = false
# P13 BLOCK 1: тулбар и панель сравнения.
var _sort_option: OptionButton
var _filter_option: OptionButton
var _search_edit: LineEdit
var _compare_panel: PanelContainer
var _compare_box: VBoxContainer
var _compare_header: Label
var _compare_equipped_label: Label
var _compare_selected_label: Label
var _compare_diff_label: RichTextLabel
var _compare_equip_btn: Button
var _current_stacks: Array[Dictionary] = []   # отображаемый (отфильтрованный/отсортированный) список
var _sort_key: String = "name_asc"
var _filter_key: String = "all"
var _search_text: String = ""


func _ready() -> void:
        layer = 42
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _sort_key = String(Settings.get_value("inventory_sort"))
        if not SORT_KEYS.has(_sort_key):
                _sort_key = "name_asc"
        _filter_key = String(Settings.get_value("inventory_filter"))
        if not FILTER_KEYS.has(_filter_key):
                _filter_key = "all"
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

        # --- Шапка: портрет, имя/уровень, Load + weight bar, Close ---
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
        # P13 BLOCK 1.3: weight bar под «Load» (цвет от доли лимита, см. load_bar_color).
        _weight_bar = ProgressBar.new()
        _weight_bar.min_value = 0.0
        _weight_bar.max_value = 1.0
        _weight_bar.show_percentage = false
        _weight_bar.custom_minimum_size = Vector2(220.0, 8.0)
        title_box.add_child(_weight_bar)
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
        var grid_hint := Assets.make_label(Loc.t("LMB — select, double-click — quick action, RMB — menu"), 13)
        grid_hint.modulate = Color(1.0, 1.0, 1.0, 0.6)
        right.add_child(grid_hint)

        # --- P13 BLOCK 1.1: тулбар (sort / filter / search / reset) ---
        var toolbar := HBoxContainer.new()
        toolbar.add_theme_constant_override("separation", 6)
        right.add_child(toolbar)
        _sort_option = OptionButton.new()
        for key in SORT_KEYS:
                _sort_option.add_item(Loc.t(String(SORT_LABELS.get(key, key))))
        _sort_option.select(maxi(SORT_KEYS.find(_sort_key), 0))
        _sort_option.custom_minimum_size = Vector2(150.0, 28.0)
        _sort_option.item_selected.connect(_on_sort_selected)
        toolbar.add_child(_sort_option)
        _filter_option = OptionButton.new()
        for key in FILTER_KEYS:
                _filter_option.add_item(Loc.t(String(FILTER_LABELS.get(key, key))))
        _filter_option.select(maxi(FILTER_KEYS.find(_filter_key), 0))
        _filter_option.custom_minimum_size = Vector2(140.0, 28.0)
        _filter_option.item_selected.connect(_on_filter_selected)
        toolbar.add_child(_filter_option)
        _search_edit = LineEdit.new()
        _search_edit.placeholder_text = Loc.t("Search...")
        _search_edit.custom_minimum_size = Vector2(120.0, 28.0)
        _search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _search_edit.text_changed.connect(_on_search_changed)
        _search_edit.clear_button_enabled = true
        toolbar.add_child(_search_edit)
        var reset_btn := Button.new()
        reset_btn.text = Loc.t("Reset")
        reset_btn.custom_minimum_size = Vector2(84.0, 28.0)
        reset_btn.pressed.connect(reset_views)
        toolbar.add_child(reset_btn)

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

        # --- P13 BLOCK 1.2: панель «Сравнение» (под сеткой) ---
        _build_compare_panel(right)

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


## P13 BLOCK 1.2: панель сравнения под сеткой: «Экипировано / Выбранное /
## Разница» + кнопка «Надеть». Скрыта по умолчанию; для расходников — строка
## «Эффект: …» вместо разницы; для не-экипируемого/не-расходника — скрыта.
func _build_compare_panel(parent: Control) -> void:
        _compare_panel = PanelContainer.new()
        _compare_panel.visible = false
        _compare_panel.add_theme_stylebox_override("panel", _panel_style())
        _compare_box = VBoxContainer.new()
        _compare_box.add_theme_constant_override("separation", 2)
        _compare_panel.add_child(_compare_box)
        var top := HBoxContainer.new()
        top.add_theme_constant_override("separation", 8)
        _compare_box.add_child(top)
        _compare_header = Assets.make_label(Loc.t("Compare"), 15)
        _compare_header.add_theme_color_override("font_color", Color(0.85, 0.8, 0.65))
        _compare_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        top.add_child(_compare_header)
        _compare_equip_btn = Button.new()
        _compare_equip_btn.text = Loc.t("Put on")
        _compare_equip_btn.custom_minimum_size = Vector2(96.0, 26.0)
        _compare_equip_btn.pressed.connect(_on_compare_equip_pressed)
        top.add_child(_compare_equip_btn)
        _compare_equipped_label = Assets.make_label("", 13)
        _compare_equipped_label.add_theme_color_override("font_color", Color(0.6, 0.62, 0.6))
        _compare_equipped_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _compare_box.add_child(_compare_equipped_label)
        _compare_selected_label = Assets.make_label("", 13)
        _compare_selected_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _compare_box.add_child(_compare_selected_label)
        _compare_diff_label = RichTextLabel.new()
        _compare_diff_label.bbcode_enabled = true
        _compare_diff_label.fit_content = true
        _compare_diff_label.scroll_active = false
        _compare_diff_label.custom_minimum_size = Vector2(0.0, 20.0)
        _compare_box.add_child(_compare_diff_label)
        parent.add_child(_compare_panel)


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
        # P13 BLOCK 1.3: weight bar с цветом по доле лимита.
        var ratio := 0.0
        if limit > 0.0 and not is_inf(limit):
                ratio = clampf(load_value / limit, 0.0, 1.0)
        _weight_bar.value = ratio
        _apply_weight_bar_color(ratio)
        _rebuild_grid(ch)
        if _preview_model != null:
                _preview_model.rebuild(ch)


## P13 BLOCK 1.3: цвет заливки weight bar: зелёный <50%, жёлтый 50–80%,
## оранжевый 80–95%, красный >95%. Статическая — приёмо-тест проверяет пороги.
static func load_bar_color(ratio: float) -> Color:
        if ratio < 0.5:
                return Color(0.35, 0.75, 0.35)
        if ratio < 0.8:
                return Color(0.85, 0.75, 0.3)
        if ratio < 0.95:
                return Color(0.9, 0.55, 0.25)
        return Color(0.9, 0.35, 0.3)


func _apply_weight_bar_color(ratio: float) -> void:
        var fill := StyleBoxFlat.new()
        fill.bg_color = load_bar_color(ratio)
        fill.set_corner_radius_all(3)
        _weight_bar.add_theme_stylebox_override("fill", fill)


func _rebuild_grid(ch: Character) -> void:
        for child in _grid.get_children():
                _grid.remove_child(child)
                child.queue_free()
        _current_stacks.clear()
        if ch == null:
                if _selected_stack >= 0:
                        _selected_stack = -1
                _hide_compare()
                return
        var stacks := _visible_stacks(ch)
        _current_stacks = stacks
        var cells_needed: int = maxi(GRID_COLUMNS * GRID_ROWS, stacks.size())
        cells_needed = int(ceil(float(cells_needed) / float(GRID_COLUMNS))) * GRID_COLUMNS
        for i in range(cells_needed):
                if i < stacks.size():
                        _grid.add_child(_make_cell(ch, stacks[i], i))
                else:
                        _grid.add_child(_make_empty_cell())
        if _selected_stack >= stacks.size():
                _selected_stack = -1
        if _selected_stack >= 0:
                _show_compare(ch, _current_stacks[_selected_stack])
        else:
                _hide_compare()


# ---------- P13 BLOCK 1.1: сортировка / фильтр / поиск ----------

## Отфильтрованный и отсортированный список стеков активного героя.
func _visible_stacks(ch: Character) -> Array[Dictionary]:
        var out: Array[Dictionary] = []
        for stack in ch.inventory.get_all_stacks():
                var item := DB.get_item_data(String(stack.get("item_id", "")))
                if item == null:
                        # Неизвестный предмет: показывается только в «Все» и без поиска.
                        if _filter_key == "all" and _search_text.is_empty():
                                out.append(stack)
                        continue
                if not filter_matches(item, _filter_key):
                        continue
                if not _search_text.is_empty() \
                                and not item.loc_name().to_lower().contains(_search_text.to_lower()):
                        continue
                out.append(stack)
        _sort_stacks(out)
        return out


## P13 BLOCK 1: соответствие предмета фильтру. «Броня» = shield/armor/helmet/
## boots/gloves; «Прочее» = misc/artifact (решение P13). Статическая — тестируется.
static func filter_matches(item: ItemData, filter: String) -> bool:
        match filter:
                "all":
                        return true
                "weapons":
                        return item.item_type == "weapon"
                "armor":
                        return ARMOR_TYPES.has(item.item_type)
                "potions":
                        return item.item_type == "potion"
                "ingredients":
                        return item.item_type == "ingredient"
                "food":
                        return item.item_type == "food" or item.item_type == "water"
                "misc":
                        return item.item_type == "misc" or item.item_type == "artifact"
        return true


func _sort_stacks(stacks: Array[Dictionary]) -> void:
        match _sort_key:
                "name_asc":
                        stacks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
                                return _stack_name(a).naturalnocasecmp_to(_stack_name(b)) < 0)
                "name_desc":
                        stacks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
                                return _stack_name(a).naturalnocasecmp_to(_stack_name(b)) > 0)
                "type":
                        stacks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
                                var ta := _stack_type(a)
                                var tb := _stack_type(b)
                                if ta != tb:
                                        return ta < tb
                                return _stack_name(a).naturalnocasecmp_to(_stack_name(b)) < 0)
                "weight_asc":
                        stacks.sort_custom(_stack_number_comparator("weight", true))
                "weight_desc":
                        stacks.sort_custom(_stack_number_comparator("weight", false))
                "value_asc":
                        stacks.sort_custom(_stack_number_comparator("value", true))
                "value_desc":
                        stacks.sort_custom(_stack_number_comparator("value", false))


## Компаратор по суммарному весу/цене СТЕКА (weight|value × count), тай-брейк — имя.
func _stack_number_comparator(field: String, ascending: bool) -> Callable:
        return func(a: Dictionary, b: Dictionary) -> bool:
                var va := _stack_total(a, field)
                var vb := _stack_total(b, field)
                if va != vb:
                        return va < vb if ascending else va > vb
                return _stack_name(a).naturalnocasecmp_to(_stack_name(b)) < 0


func _stack_name(stack: Dictionary) -> String:
        var item := DB.get_item_data(String(stack.get("item_id", "")))
        if item == null:
                return "???"
        return item.loc_name()


func _stack_type(stack: Dictionary) -> String:
        var item := DB.get_item_data(String(stack.get("item_id", "")))
        if item == null:
                return "zzz"
        return item.item_type


func _stack_total(stack: Dictionary, field: String) -> float:
        var item := DB.get_item_data(String(stack.get("item_id", "")))
        if item == null:
                return 0.0
        # ItemData — Resource: weight/value объявлены полями, достаём item.get(field).
        var per_unit: Variant = item.get(field)
        return float(per_unit) * float(int(stack.get("count", 0)))


# ---------- P13 BLOCK 1: публичные сеттеры (UI и приёмо-тесты) ----------

func set_sort(key: String) -> void:
        _sort_key = key if SORT_KEYS.has(key) else "name_asc"
        Settings.set_value("inventory_sort", _sort_key)
        _selected_stack = -1
        _refresh_grid_and_compare()


func set_filter(key: String) -> void:
        _filter_key = key if FILTER_KEYS.has(key) else "all"
        Settings.set_value("inventory_filter", _filter_key)
        _selected_stack = -1
        _refresh_grid_and_compare()


func set_search(text: String) -> void:
        _search_text = text
        # Эфемерность поиска (решение P13): НЕ пишем в Settings.
        _selected_stack = -1
        _refresh_grid_and_compare()


func reset_views() -> void:
        set_sort("name_asc")
        set_filter("all")
        set_search("")
        if _sort_option != null:
                _sort_option.select(maxi(SORT_KEYS.find(_sort_key), 0))
        if _filter_option != null:
                _filter_option.select(maxi(FILTER_KEYS.find(_filter_key), 0))
        if _search_edit != null:
                _search_edit.text = ""


func _refresh_grid_and_compare() -> void:
        _rebuild_grid(Game.get_active_character())


func _on_sort_selected(index: int) -> void:
        set_sort(String(SORT_KEYS[clampi(index, 0, SORT_KEYS.size() - 1)]))


func _on_filter_selected(index: int) -> void:
        set_filter(String(FILTER_KEYS[clampi(index, 0, FILTER_KEYS.size() - 1)]))


func _on_search_changed(text: String) -> void:
        # Прямая запись (без set_search) — LineEdit сам держит текст; сброс выделения
        # нужен только при изменении набора видимых стеков.
        _search_text = text
        _selected_stack = -1
        _refresh_grid_and_compare()


# ---------- P13 BLOCK 1.2: панель «Сравнение» ----------

func _show_compare(ch: Character, stack: Dictionary) -> void:
        var item := DB.get_item_data(String(stack.get("item_id", "")))
        if item == null:
                _hide_compare()
                return
        var count := int(stack.get("count", 0))
        _compare_header.text = "%s — %s" % [Loc.t("Compare"), item.loc_name()]
        if item.is_equippable():
                # P13 (промпт): weapon/shield/armor/helmet/boots/gloves/artifact —
                # сравнение с надетым аналогом preferred-слота (artifact -> artifact1/2).
                var slot := ch.equipment.preferred_slot(item)
                var equipped := ch.get_equipped_in_slot(slot)
                _compare_selected_label.text = "%s: %s" % [
                        Loc.t("Selected:"), _item_summary(item)]
                if equipped != null:
                        _compare_equipped_label.text = "%s: %s" % [
                                Loc.t("Equipped:"), _item_summary(equipped)]
                        _compare_diff_label.text = _diff_bbcode(item.compare_with(equipped))
                        _compare_diff_label.visible = true
                else:
                        _compare_equipped_label.text = "%s %s" % [
                                Loc.t("Slot is empty:"), Loc.t(String(Equipment.SLOT_LABELS.get(slot, slot)))]
                        _compare_diff_label.visible = false
                _compare_equip_btn.visible = _can_equip_now(ch, item)
        elif item.is_usable():
                # Расходник: эффект без сравнения (решение P13).
                _compare_selected_label.text = "%s: %s (x%d)" % [Loc.t("Selected:"), item.loc_name(), count]
                _compare_equipped_label.text = "%s %s" % [Loc.t("Effect:"), _use_effects_text(item)]
                _compare_diff_label.visible = false
                _compare_equip_btn.visible = false
        else:
                # Не-экипируемый/не-расходник: панель не нужна (Properties — RMB).
                _hide_compare()
                return
        _compare_panel.visible = true


func _hide_compare() -> void:
        if _compare_panel != null:
                _compare_panel.visible = false


func _can_equip_now(ch: Character, item: ItemData) -> bool:
        return not item.soulbound and not ch.data.soulbound_items.has(item.id) \
                        and ch.equipment.can_equip(item, ch.equipment.preferred_slot(item))


## Краткая сводка предмета для панели сравнения (урон/бонусы/вес).
func _item_summary(item: ItemData) -> String:
        var parts: Array[String] = [item.loc_name()]
        if item.item_type == "weapon":
                parts.append("%s %s" % [Loc.t("Damage"), item.damage_text()])
        if item.weapon_bonus_melee > 0:
                parts.append("%s +%d" % [Loc.t("Melee bonus"), item.weapon_bonus_melee])
        if item.weapon_bonus_magic > 0:
                parts.append("%s +%d" % [Loc.t("Magic bonus"), item.weapon_bonus_magic])
        parts.append("%s %.1f %s" % [Loc.t("Weight"), item.weight, Loc.t("kg")])
        return ", ".join(parts)


## P13 BLOCK 1: bbcode строки «Разница»: плюс — зелёный, минус — красный;
## вес инвертирован (тяжелее = красный). Пустая разница — серое «без изменений».
func _diff_bbcode(diff: Dictionary) -> String:
        var segments: Array[String] = []
        var dmin := int(diff.get("damage_min", 0))
        var dmax := int(diff.get("damage_max", 0))
        if dmin != 0 or dmax != 0:
                var dmg_text := "%s..%s" % [_signed(dmin), _signed(dmax)] if dmin != dmax else _signed(dmin)
                segments.append(_colored("%s %s" % [Loc.t("Damage"), dmg_text], dmin + dmax))
        var melee := int(diff.get("bonus_melee", 0))
        if melee != 0:
                segments.append(_colored("%s %s" % [Loc.t("Melee bonus"), _signed(melee)], melee))
        var magic := int(diff.get("bonus_magic", 0))
        if magic != 0:
                segments.append(_colored("%s %s" % [Loc.t("Magic bonus"), _signed(magic)], magic))
        var weight_delta := float(diff.get("weight", 0.0))
        if absf(weight_delta) >= 0.05:
                # Тяжелее (+) — МИНУС (красный), легче (−) — зелёный (решение P13).
                segments.append(_colored("%s %s %s" % [Loc.t("Weight"), _signed_snapped(weight_delta), Loc.t("kg")], -weight_delta))
        var value_delta := int(diff.get("value", 0))
        if value_delta != 0:
                segments.append(_colored("%s %s" % [Loc.t("Value"), _signed(value_delta)], value_delta))
        for stat in diff.get("stats", {}):
                var delta := int(diff["stats"][stat])
                if delta != 0:
                        segments.append(_colored("%s %s" % [
                                Loc.t(String(ItemData.STAT_LABELS.get(String(stat), String(stat)))), _signed(delta)], delta))
        for def_type in diff.get("defences", {}):
                var delta := int(diff["defences"][def_type])
                if delta != 0:
                        segments.append(_colored("%s %s %s" % [
                                Loc.t(String(ItemData.DEFENCE_LABELS_RU.get(String(def_type), String(def_type)))),
                                Loc.t("def"), _signed(delta)], delta))
        if segments.is_empty():
                return "[color=#8a8a8a]%s[/color]" % Loc.t("No changes")
        return "[color=#8a8a8a]%s[/color] " % Loc.t("Difference:") + ", ".join(segments)


func _colored(text: String, goodness: float) -> String:
        if goodness > 0:
                return "[color=#7dc87d]%s[/color]" % text
        if goodness < 0:
                return "[color=#e06a5a]%s[/color]" % text
        return "[color=#8a8a8a]%s[/color]" % text


func _signed(value: int) -> String:
        return "+%d" % value if value >= 0 else "%d" % value


func _signed_snapped(value: float) -> String:
        var snapped := snappedf(value, 0.1)
        return "+%.1f" % snapped if snapped >= 0.0 else "%.1f" % snapped


func _use_effects_text(item: ItemData) -> String:
        var effects: Array[String] = []
        if item.heal_hp > 0:
                effects.append("HP +%d" % item.heal_hp)
        if item.heal_mp > 0:
                effects.append("MP +%d" % item.heal_mp)
        if item.food_value > 0.0:
                effects.append("%s +%.0f%%" % [Loc.t("Food"), item.food_value])
        if item.water_value > 0.0:
                effects.append("%s +%.0f%%" % [Loc.t("Water"), item.water_value])
        if not item.cure_statuses.is_empty():
                effects.append("%s: %s" % [Loc.t("Cures"), ", ".join(item.cure_statuses)])
        return ", ".join(effects)


func _on_compare_equip_pressed() -> void:
        var ch := Game.get_active_character()
        if ch == null or _selected_stack < 0 or _selected_stack >= _current_stacks.size():
                return
        var item_id := String(_current_stacks[_selected_stack].get("item_id", ""))
        var item := DB.get_item_data(item_id)
        if item == null or not _can_equip_now(ch, item):
                return
        ch.equip_from_inventory(item_id, ch.equipment.preferred_slot(item))


# ---------- Ввод ячеек и RMB-меню ----------

## Ячейка предмета: иконка (или цвет плейсхолдер), xN, tooltip, подсветка выбора.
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


func _on_cell_pressed(stack_index: int) -> void:
        # ЛКМ — выбрать/подсветить + панель «Сравнение» (P13).
        _menu_panel.visible = false
        _selected_stack = stack_index
        _refresh()


func _on_cell_gui_input(event: InputEvent, ch: Character, stack: Dictionary, stack_index: int) -> void:
        var mb := event as InputEventMouseButton
        if mb == null or not mb.pressed:
                return
        if mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
                # P13 BLOCK 1.4: double-click — быстрое действие (Use/Equip).
                _quick_action(ch, stack)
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


## P13 BLOCK 1.4: двойной ЛКМ — potion/food/water → Use; экипируемое → Equip;
## ingredient/misc → ничего (RMB как раньше). Условия Equip — как в RMB-меню.
func _quick_action(ch: Character, stack: Dictionary) -> void:
        var item := DB.get_item_data(String(stack.get("item_id", "")))
        if item == null:
                return
        if item.item_type == "potion" or item.item_type == "food" or item.item_type == "water":
                if item.is_usable():
                        ch.use_item(item.id)
                return
        if item.is_equippable() and _can_equip_now(ch, item):
                ch.equip_from_inventory(item.id, ch.equipment.preferred_slot(item))


## RMB-меню действий (решение P4: собственная панель вместо PopupMenu).
## anchor_pos — точка привязки (центр верхнего края ячейки); <= 0 — курсор.
func _open_cell_menu(ch: Character, stack: Dictionary, stack_index: int, anchor_pos: Vector2 = Vector2(-1, -1)) -> void:
        _selected_stack = stack_index
        var item := DB.get_item_data(String(stack.get("item_id", "")))
        if item == null:
                return
        _menu_stack = stack.duplicate(true)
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
        # P13: стек, на который открыто меню (индексы — по ОТОБРАЖАЕМОМУ списку,
        # который мог пересобраться после сортировки/фильтра — берём снятый слепок).
        var stack := _menu_stack
        if stack.is_empty():
                return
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
        _selected_stack = -1
        _refresh()
