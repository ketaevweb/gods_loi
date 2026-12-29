# FormationWindow — формация В МИРЕ (P9, мануал p.8: ALT+F). ModalStack-модал
# layer=43. Перестановка рядов ПО УМОЛЧАНИЮ для будущих боёв: ряд героя =
# оверрайд Game.formation (set_formation_row) -> CharacterData.default_row.
# В бою своя панель в BattleUI (ALT+F) — она меняет ряды НЕМЕДЛЕННО и пишет
# те же оверрайды. Решение P9: список живых героев + кнопка хода ряда.
extends CanvasLayer

signal closed

const LAYER: int = 43

var _list_box: VBoxContainer


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause") and not event.is_action_pressed("formation"):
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

        var title := Assets.make_label(Loc.t("Formation (ALT+F)"), 24)
        title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(title)

        var hint := Assets.make_label(
                        Loc.t("Front row: melee take hits. Back row: -50% melee damage (bows/staffs full)."), 13)
        hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        hint.modulate = Color(0.8, 0.82, 0.85)
        column.add_child(hint)

        var scroll := ScrollContainer.new()
        scroll.custom_minimum_size = Vector2(520.0, 200.0)
        column.add_child(scroll)
        _list_box = VBoxContainer.new()
        _list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _list_box.add_theme_constant_override("separation", 4)
        scroll.add_child(_list_box)

        var close_row := HBoxContainer.new()
        close_row.alignment = BoxContainer.ALIGNMENT_END
        var close_btn := Button.new()
        close_btn.text = Loc.t("Close (Esc)")
        close_btn.custom_minimum_size = Vector2(150.0, 36.0)
        close_btn.pressed.connect(close)
        close_row.add_child(close_btn)
        column.add_child(close_row)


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


## Строки героев: имя — ряд — кнопка перевода.
func _refresh() -> void:
        for child in _list_box.get_children():
                child.queue_free()
        for ch in Game.party:
                if ch == null:
                        continue
                var row := HBoxContainer.new()
                row.add_theme_constant_override("separation", 10)
                var label := Assets.make_label("%s — %s" % [ch.data.loc_name(),
                                Loc.t("front") if _row_of(ch) == 0 else Loc.t("back")], 15)
                label.custom_minimum_size = Vector2(240.0, 0.0)
                row.add_child(label)
                var move_btn := Button.new()
                move_btn.text = Loc.t("Move to Back") if _row_of(ch) == 0 else Loc.t("Move to Front")
                move_btn.custom_minimum_size = Vector2(150.0, 30.0)
                move_btn.pressed.connect(_on_move_pressed.bind(ch))
                row.add_child(move_btn)
                _list_box.add_child(row)


## Ряд героя с учётом оверрайда P9 (Game.formation).
func _row_of(ch: Character) -> int:
        var override := Game.formation_row_for(ch.data.id)
        return override if override >= 0 else ch.data.default_row


func _on_move_pressed(ch: Character) -> void:
        var new_row := 1 if _row_of(ch) == 0 else 0
        Game.set_formation_row(ch.data.id, new_row)
        BlackBox.log("formation.world", {"char_id": ch.data.id, "new_row": new_row})
        _refresh()
