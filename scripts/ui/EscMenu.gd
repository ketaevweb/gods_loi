# Esc-меню паузы (мануал p.7): Continue / Load / Save / Options / Exit.
# CanvasLayer layer=30 — ниже OptionsWindow (40) и SaveLoadWindow (45).
# P3: создаётся по требованию TestBoot, регистрируется в ModalStack; владелец
# времени жизни — стек (pop() -> queue_free). Окна, открытые поверх (Options/
# SaveLoad), перехватывают Esc раньше и закрываются сами, EscMenu остаётся.
extends CanvasLayer

signal continue_pressed
signal load_requested
signal save_requested
signal options_requested
signal exit_pressed
signal closed


func _ready() -> void:
        layer = 30
        # Меню с кнопками — курсор виден (мануал p.7).
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        BlackBox.log("escm.open", {"day": Game.day})


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause"):
                return
        # Окно выше по стеку обрабатывает Esc само (задокументированная иерархия).
        if ModalStack.top() != self:
                return
        get_viewport().set_input_as_handled()
        # Esc в EscMenu эквивалентен Continue (мануал p.7).
        continue_pressed.emit()


# ---------- Построение UI ----------

func _build_ui() -> void:
        # Затемнение на весь экран — перехватчик кликов мимо панели.
        var dim := ColorRect.new()
        dim.color = Color(0.0, 0.0, 0.0, 0.6)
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
        margin.add_theme_constant_override("margin_left", 24)
        margin.add_theme_constant_override("margin_right", 24)
        margin.add_theme_constant_override("margin_top", 16)
        margin.add_theme_constant_override("margin_bottom", 16)
        panel.add_child(margin)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 10)
        margin.add_child(column)

        var title := Assets.make_label(Loc.t("Paused"), 34)
        title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(title)

        column.add_child(_make_button(Loc.t("Continue"), _on_continue))
        column.add_child(_make_button(Loc.t("Load"), _on_load))
        column.add_child(_make_button(Loc.t("Save"), _on_save))
        column.add_child(_make_button(Loc.t("Options"), _on_options))
        column.add_child(_make_button(Loc.t("Exit"), _on_exit))


func _panel_style() -> StyleBoxFlat:
        # Тёмная панель с «орнаментальной» золотой рамкой-плейсхолдером.
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
        style.border_color = Color(0.62, 0.55, 0.35)
        style.set_border_width_all(2)
        style.set_corner_radius_all(6)
        return style


func _make_button(text: String, handler: Callable) -> Button:
        var button := Button.new()
        button.text = text
        button.custom_minimum_size = Vector2(240.0, 42.0)
        button.pressed.connect(handler)
        return button


# ---------- Кнопки ----------

func _on_continue() -> void:
        continue_pressed.emit()


func _on_load() -> void:
        load_requested.emit()


func _on_save() -> void:
        save_requested.emit()


func _on_options() -> void:
        options_requested.emit()


func _on_exit() -> void:
        exit_pressed.emit()


# ---------- Закрытие ----------

## Закрытие меню (Continue/Esc). Снимает себя со стека (pop() free-ит верхний —
## это мы); курсор в захват, только если других модальных окон не осталось.
func close_menu() -> void:
        BlackBox.log("escm.close", {})
        closed.emit()
        ModalStack.pop()
        if not ModalStack.is_any_open():
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
