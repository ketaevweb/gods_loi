# ControlsWindow — перебинд клавиш (P13 BLOCK 4, мануал p.6 CONTROLS AND
# OPTIONS: «you can set your controls keys» — реализовано вместо print-заглушки
# P3). ModalStack-модал layer=43 (над OptionsWindow 40), открывается кнопкой
# «Управление...» из Options (оба контекста: main_menu/in_game).
# Решения P13:
#   - 16 перебиндиваемых действий (Settings.REBINDABLE_ACTIONS); debug_* скрыты,
#     rotate_camera/ЛКМ-interact — hardcoded;
#   - «Изменить» → режим ловли «Нажмите новую клавишу...»: ЛЮБАЯ клавиша
#     назначает (замена всех клавиш действия), Esc — ОТМЕНА режима (окно
#     остаётся открытым — промпт P13);
#   - ALT-модификатор (stats/formation/...) сохраняется за действием;
#   - отображение клавиш: OS.get_keycode_string(physical_keycode) — физическая
#     клавиша (не зависит от раскладки, решение P13);
#   - «Сбросить по умолчанию» — Settings.reset_keybinds();
#   - BlackBox: keybind.change {action, old_key, new_key}.
extends CanvasLayer

signal closed

const LAYER: int = 43
# Порядок строк = порядок Settings.REBINDABLE_ACTIONS; подписи — Loc.t.
const ACTION_LABELS: Dictionary = {
        "move_up": "Move Up", "move_down": "Move Down",
        "move_left": "Move Left", "move_right": "Move Right",
        "interact": "Interact", "inventory": "Inventory", "stats": "Stats",
        "formation": "Formation", "quests": "Quests", "journal": "Journal",
        "world_map": "World Map", "local_map": "Local Map", "camp": "Camp",
        "pause": "Pause", "run": "Run", "help": "Help",
}

var _waiting_action: String = ""       # не пусто — режим ловли клавиши
var _rows: Dictionary = {}             # action -> {bind_btns: Array[Button], catch_label: Label}
var _scroll: ScrollContainer


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh_binds()


func _unhandled_input(event: InputEvent) -> void:
        # Режим ловли: ЛЮБАЯ клавиша назначает, Esc отменяет (окно остаётся).
        if not _waiting_action.is_empty():
                var key := event as InputEventKey
                if key != null and key.pressed and not key.echo:
                        get_viewport().set_input_as_handled()
                        if key.physical_keycode == KEY_ESCAPE:
                                _cancel_waiting()
                        else:
                                _apply_keybind(int(key.physical_keycode))
                        return
                return  # остальные события (мышь и т.п.) в режиме ловли игнорируем
        if not event.is_action_pressed("pause"):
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


# ---------- UI ----------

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
        panel.custom_minimum_size = Vector2(560.0, 0.0)
        panel.add_theme_stylebox_override("panel", _panel_style())
        center.add_child(panel)

        var margin := MarginContainer.new()
        margin.add_theme_constant_override("margin_left", 16)
        margin.add_theme_constant_override("margin_right", 16)
        margin.add_theme_constant_override("margin_top", 10)
        margin.add_theme_constant_override("margin_bottom", 10)
        panel.add_child(margin)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 8)
        margin.add_child(column)

        var title := Assets.make_label(Loc.t("Controls"), 22)
        title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(title)

        var hint := Assets.make_label(Loc.t("Click Change, then press a new key. Esc cancels."), 13)
        hint.modulate = Color(1.0, 1.0, 1.0, 0.65)
        hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        column.add_child(hint)

        _scroll = ScrollContainer.new()
        _scroll.custom_minimum_size = Vector2(528.0, 380.0)
        _scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
        column.add_child(_scroll)
        var list := VBoxContainer.new()
        list.add_theme_constant_override("separation", 4)
        list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _scroll.add_child(list)

        for action in Settings.REBINDABLE_ACTIONS:
                list.add_child(_make_action_row(String(action)))

        var buttons := HBoxContainer.new()
        buttons.alignment = BoxContainer.ALIGNMENT_END
        buttons.add_theme_constant_override("separation", 10)
        column.add_child(buttons)
        var reset_btn := Button.new()
        reset_btn.text = Loc.t("Reset to defaults")
        reset_btn.custom_minimum_size = Vector2(200.0, 34.0)
        reset_btn.pressed.connect(_on_reset_pressed)
        buttons.add_child(reset_btn)
        var back_btn := Button.new()
        back_btn.text = Loc.t("Back")
        back_btn.custom_minimum_size = Vector2(120.0, 34.0)
        back_btn.pressed.connect(close)
        buttons.add_child(back_btn)


func _make_action_row(action: String) -> HBoxContainer:
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 8)
        var name_label := Assets.make_label(Loc.t(String(ACTION_LABELS.get(action, action))), 14)
        name_label.custom_minimum_size = Vector2(170.0, 0.0)
        row.add_child(name_label)
        var bind_box := HBoxContainer.new()
        bind_box.add_theme_constant_override("separation", 4)
        bind_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(bind_box)
        var catch_label := Assets.make_label("", 13)
        catch_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        catch_label.custom_minimum_size = Vector2(190.0, 0.0)
        row.add_child(catch_label)
        var change_btn := Button.new()
        change_btn.text = Loc.t("Change")
        change_btn.custom_minimum_size = Vector2(110.0, 28.0)
        change_btn.pressed.connect(_begin_waiting.bind(action))
        row.add_child(change_btn)
        _rows[action] = {"bind_box": bind_box, "catch_label": catch_label}
        return row


func _panel_style() -> StyleBoxFlat:
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
        style.border_color = Color(0.62, 0.55, 0.35)
        style.set_border_width_all(2)
        style.set_corner_radius_all(6)
        style.content_margin_left = 8.0
        style.content_margin_right = 8.0
        style.content_margin_top = 6.0
        style.content_margin_bottom = 6.0
        return style


# ---------- Логика биндов ----------

func _refresh_binds() -> void:
        var binds := Settings.effective_keybinds()
        for action in _rows:
                var data: Dictionary = _rows[action]
                var bind_box: HBoxContainer = data.get("bind_box")
                for child in bind_box.get_children():
                        bind_box.remove_child(child)
                        child.queue_free()
                for code in binds.get(action, []):
                        var bind_btn := Button.new()
                        bind_btn.text = OS.get_keycode_string(int(code))
                        bind_btn.custom_minimum_size = Vector2(56.0, 28.0)
                        bind_btn.focus_mode = Control.FOCUS_NONE
                        bind_btn.disabled = true
                        bind_box.add_child(bind_btn)
                var catch_label: Label = data.get("catch_label")
                catch_label.text = Loc.t("Press a new key...") if String(action) == _waiting_action else ""


## «Изменить»: включить режим ловли для действия (предыдущий отменяется).
func _begin_waiting(action: String) -> void:
        _waiting_action = action
        _refresh_binds()


func _cancel_waiting() -> void:
        _waiting_action = ""
        _refresh_binds()


## Клавиша поймана: назначить через Settings.set_keybind (сразу применяется
## к InputMap — без перезапуска) и выйти из режима ловли.
func _apply_keybind(keycode: int) -> void:
        var action := _waiting_action
        _waiting_action = ""
        var old_key := ""
        for code in Settings.effective_keybinds().get(action, []):
                old_key = OS.get_keycode_string(int(code))
                break
        if Settings.set_keybind(action, [keycode]):
                BlackBox.log("keybind.change", {
                        "action": action,
                        "old_key": old_key,
                        "new_key": OS.get_keycode_string(keycode),
                })
        _refresh_binds()


func _on_reset_pressed() -> void:
        _waiting_action = ""
        Settings.reset_keybinds()
        _refresh_binds()
