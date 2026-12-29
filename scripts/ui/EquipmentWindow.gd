# Окно снаряжения (мануал стр. 10-11 EQUIPMENT): 8 слотов, снятие в инвентарь,
# soul-bound — снять нельзя (кнопка disabled). Открывается кнопкой «Equipment»
# из StatsWindow или InventoryWindow и открывается ПОВЕРХ родителя: push в
# ModalStack, Esc/Back закрывает ТОЛЬКО это окно и возвращает родителя
# (решение P4, то же поведение что Options поверх EscMenu на P3).
# CanvasLayer layer=43 — над StatsWindow (3) и InventoryWindow (42), под
# SaveLoadWindow (45); обоснование слоёв — docs/STATUS.md (решения P4).
extends CanvasLayer

signal closed

var _title_label: Label
var _rows: Dictionary = {}  # slot -> {name_label, unequip_button}
var _props_panel: PanelContainer
var _props_title: Label
var _props_label: Label


func _ready() -> void:
        layer = 43
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()
        Events.inventory_changed.connect(_refresh)
        # ФИКС P8: сигнал с аргументом — лямбда гасит index (как в SpellbookWindow).
        Events.active_character_changed.connect(func(_index: int) -> void: _refresh())
        Events.game_loaded.connect(_refresh)


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause"):
                return
        if _props_panel != null and _props_panel.visible:
                # Сначала закрывается встроенная панель свойств (окно остаётся top).
                _props_panel.visible = false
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
        var dim := ColorRect.new()
        dim.color = Color(0.0, 0.0, 0.0, 0.55)
        dim.set_anchors_preset(Control.PRESET_FULL_RECT)
        dim.mouse_filter = Control.MOUSE_FILTER_STOP
        add_child(dim)

        var center := CenterContainer.new()
        center.set_anchors_preset(Control.PRESET_FULL_RECT)
        center.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(center)

        var panel := PanelContainer.new()
        panel.mouse_filter = Control.MOUSE_FILTER_STOP
        panel.add_theme_stylebox_override("panel", _panel_style())
        center.add_child(panel)

        var margin := MarginContainer.new()
        margin.add_theme_constant_override("margin_left", 18)
        margin.add_theme_constant_override("margin_right", 18)
        margin.add_theme_constant_override("margin_top", 12)
        margin.add_theme_constant_override("margin_bottom", 12)
        panel.add_child(margin)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 8)
        margin.add_child(column)

        _title_label = Assets.make_label("", 22)
        _title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _title_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(_title_label)

        for slot in Equipment.SLOT_ORDER:
                column.add_child(_make_slot_row(String(slot)))

        var back := Button.new()
        back.text = Loc.t("Back")
        back.custom_minimum_size = Vector2(160.0, 38.0)
        back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        back.pressed.connect(close)
        column.add_child(back)

        _build_props_panel()


func _make_slot_row(slot: String) -> Control:
        var row := PanelContainer.new()
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.0, 0.0, 0.0, 0.45)
        style.border_color = Color(0.35, 0.35, 0.35)
        style.set_border_width_all(1)
        style.set_corner_radius_all(4)
        style.content_margin_left = 8.0
        style.content_margin_right = 8.0
        style.content_margin_top = 5.0
        style.content_margin_bottom = 5.0
        row.add_theme_stylebox_override("panel", style)

        var content := HBoxContainer.new()
        content.add_theme_constant_override("separation", 10)
        row.add_child(content)

        var caption := Assets.make_label(Loc.t(String(Equipment.SLOT_LABELS.get(slot, slot))), 15)
        caption.custom_minimum_size = Vector2(110.0, 0.0)
        content.add_child(caption)

        var name_label := Assets.make_label("-", 15)
        name_label.custom_minimum_size = Vector2(260.0, 0.0)
        name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        content.add_child(name_label)

        var props_button := Button.new()
        props_button.text = Loc.t("Properties")
        props_button.custom_minimum_size = Vector2(96.0, 28.0)
        props_button.focus_mode = Control.FOCUS_NONE
        props_button.pressed.connect(_on_props_pressed.bind(slot))
        content.add_child(props_button)

        var unequip_button := Button.new()
        unequip_button.text = Loc.t("Unequip")
        unequip_button.custom_minimum_size = Vector2(96.0, 28.0)
        unequip_button.focus_mode = Control.FOCUS_NONE
        unequip_button.pressed.connect(_on_unequip_pressed.bind(slot))
        content.add_child(unequip_button)

        _rows[slot] = {"name_label": name_label, "unequip_button": unequip_button}
        return row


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
        add_child(_props_panel)


func _panel_style() -> StyleBoxFlat:
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
        style.border_color = Color(0.62, 0.55, 0.35)
        style.set_border_width_all(2)
        style.set_corner_radius_all(6)
        return style


# ---------- Обновление ----------

func _refresh() -> void:
        var ch := Game.get_active_character()
        if ch == null:
                _title_label.text = "Equipment — нет активного персонажа"
                return
        _title_label.text = Loc.t("Equipment — %s") % ch.data.loc_name()
        for slot in _rows:
                var item_id := ch.equipment.get_equipped(String(slot))
                var name_label: Label = _rows[slot]["name_label"]
                var unequip_button: Button = _rows[slot]["unequip_button"]
                if item_id.is_empty():
                        name_label.text = "—"
                        name_label.modulate = Color(1.0, 1.0, 1.0, 0.6)
                        unequip_button.disabled = true
                        unequip_button.tooltip_text = ""
                        continue
                var item := DB.get_item_data(item_id)
                var display := item_id if item == null else item.loc_name()
                var soulbound := ch.equipment.is_slot_soulbound(String(slot), ch.data)
                name_label.text = display + (Loc.t(" (soul-bound)") if soulbound else "")
                name_label.modulate = Color(1.0, 0.85, 0.6) if soulbound else Color(1.0, 1.0, 1.0)
                # Soul-bound снять нельзя (мануал p.11) — кнопка блокируется.
                unequip_button.disabled = soulbound
                unequip_button.tooltip_text = Loc.t("Soul-bound: cannot be removed") if soulbound else ""


# ---------- Действия ----------

func _on_unequip_pressed(slot: String) -> void:
        var ch := Game.get_active_character()
        if ch == null:
                return
        if not ch.unequip_to_inventory(slot):
                print("EquipmentWindow: слот %s пуст или soul-bound" % slot)
        # Перерисовка обоих окон — по Events.inventory_changed.


func _on_props_pressed(slot: String) -> void:
        var ch := Game.get_active_character()
        if ch == null:
                return
        var item_id := ch.equipment.get_equipped(slot)
        if item_id.is_empty():
                return
        var item := DB.get_item_data(item_id)
        if item == null:
                return
        _props_title.text = item.loc_name()
        _props_label.text = item.properties_text()
        _props_panel.visible = true
