# Окно сохранений/загрузки (мануал p.7): 6 слотов — 0 автосейв + 1..5 ручные.
# CanvasLayer layer=45 — самое верхнее модальное окно на P3.
# Режимы: "save" (только Save), "load" (только Load), "both".
# Контекст: "main_menu" (владелец Main, в ModalStack не попадает) или
# "in_game" (регистрируется в ModalStack, обычно поверх EscMenu).
# Решение P3: Delete выполняется БЕЗ подтверждения (одно нажатие) — сейвы
# дёшевы и пересоздаваемы; риска потери прогресса на прототипе нет.
extends CanvasLayer

signal slot_loaded(slot: int)
signal closed

const MODE_SAVE: String = "save"
const MODE_LOAD: String = "load"
const MODE_BOTH: String = "both"

var _mode: String = MODE_BOTH
var _context: String = "main_menu"
var _built: bool = false
var _title_label: Label
var _rows_box: VBoxContainer


func _ready() -> void:
        layer = 45
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Контекст/режим задаются ДО добавления в дерево (Main или TestBoot).
func show_with_mode(mode: String, context: String) -> void:
        _mode = mode
        _context = context
        if _built:
                return
        _built = true
        _build_ui()
        _refresh_rows()


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause"):
                return
        # В in_game закрываем только если окно верхнее (иначе Options выше обработает).
        if _context == "in_game" and ModalStack.top() != self:
                return
        close()
        get_viewport().set_input_as_handled()


## Закрытие: in_game — через ModalStack.pop(); main_menu — прямой free.
func close() -> void:
        closed.emit()
        if _context == "in_game":
                ModalStack.pop()
                if not ModalStack.is_any_open():
                        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
        else:
                queue_free()


# ---------- Построение UI ----------

func _build_ui() -> void:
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
        margin.add_theme_constant_override("margin_left", 16)
        margin.add_theme_constant_override("margin_right", 16)
        margin.add_theme_constant_override("margin_top", 12)
        margin.add_theme_constant_override("margin_bottom", 12)
        panel.add_child(margin)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 8)
        margin.add_child(column)

        _title_label = Assets.make_label(_title_text(), 26)
        _title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _title_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(_title_label)

        var scroll := ScrollContainer.new()
        scroll.custom_minimum_size = Vector2(640.0, 340.0)
        scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
        column.add_child(scroll)

        _rows_box = VBoxContainer.new()
        _rows_box.add_theme_constant_override("separation", 6)
        _rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        scroll.add_child(_rows_box)

        var back := Button.new()
        back.text = Loc.t("Back")
        back.custom_minimum_size = Vector2(160.0, 38.0)
        back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        back.pressed.connect(close)
        column.add_child(back)


func _title_text() -> String:
        if _mode == MODE_SAVE:
                return Loc.t("Save game")
        if _mode == MODE_LOAD:
                return Loc.t("Load game")
        return Loc.t("Save or Load")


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


# ---------- Строки слотов ----------

## Перестроить список слотов по SaveSystem.list_saves().
func _refresh_rows() -> void:
        if _rows_box == null:
                return
        for child in _rows_box.get_children():
                _rows_box.remove_child(child)
                child.queue_free()
        for entry in SaveSystem.list_saves():
                _rows_box.add_child(_make_slot_row(entry))


func _make_slot_row(entry: Dictionary) -> Control:
        var slot := int(entry.get("slot", 0))
        var exists := bool(entry.get("exists", false))

        var row := PanelContainer.new()
        var row_style := StyleBoxFlat.new()
        row_style.bg_color = Color(0.0, 0.0, 0.0, 0.45)
        row_style.border_color = Color(0.35, 0.35, 0.35)
        row_style.set_border_width_all(1)
        row_style.set_corner_radius_all(4)
        row_style.content_margin_left = 8.0
        row_style.content_margin_right = 8.0
        row_style.content_margin_top = 6.0
        row_style.content_margin_bottom = 6.0
        row.add_theme_stylebox_override("panel", row_style)
        row.custom_minimum_size = Vector2(0.0, 56.0)

        var content := HBoxContainer.new()
        content.add_theme_constant_override("separation", 10)
        row.add_child(content)

        var name_label := Assets.make_label(
                        Loc.t("Autosave") if slot == SaveSystem.AUTOSAVE_SLOT else Loc.t("Slot %d") % slot, 16)
        name_label.custom_minimum_size = Vector2(90.0, 0.0)
        content.add_child(name_label)

        var meta_text := Loc.t("Empty")
        if exists:
                meta_text = Loc.t("%s | %s | day %d") % [
                        String(entry.get("timestamp", "?")),
                        String(entry.get("location", "?")),
                        int(entry.get("day", 0)),
                ]
        var meta_label := Assets.make_label(meta_text, 14)
        meta_label.custom_minimum_size = Vector2(300.0, 0.0)
        meta_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        meta_label.modulate = Color(1.0, 1.0, 1.0, 1.0 if exists else 0.6)
        content.add_child(meta_label)

        # Кнопки по режиму (мануал p.7; слот 0 — автосейв, вручную не пишем).
        if (_mode == MODE_SAVE or _mode == MODE_BOTH) and slot != SaveSystem.AUTOSAVE_SLOT:
                content.add_child(_make_row_button(Loc.t("Save"), _on_save_pressed.bind(slot)))
        if _mode == MODE_SAVE and slot == SaveSystem.AUTOSAVE_SLOT:
                var autosave_stub := _make_row_button(Loc.t("Save"), Callable())
                autosave_stub.disabled = true
                autosave_stub.tooltip_text = Loc.t("Autosave slot — writes automatically (p.7)")
                content.add_child(autosave_stub)
        if _mode == MODE_LOAD or _mode == MODE_BOTH:
                var load_button := _make_row_button(Loc.t("Load"), _on_load_pressed.bind(slot))
                load_button.disabled = not exists
                content.add_child(load_button)
        if exists:
                content.add_child(_make_row_button(Loc.t("Delete"), _on_delete_pressed.bind(slot)))
        return row


func _make_row_button(text: String, handler: Callable) -> Button:
        var button := Button.new()
        button.text = text
        button.custom_minimum_size = Vector2(84.0, 30.0)
        if handler.is_valid():
                button.pressed.connect(handler)
        return button


# ---------- Действия ----------

func _on_save_pressed(slot: int) -> void:
        if SaveSystem.save_slot(slot):
                print("SaveLoadWindow: слот %d сохранён" % slot)
        else:
                print("SaveLoadWindow: не удалось сохранить слот %d" % slot)
        _refresh_rows()


func _on_load_pressed(slot: int) -> void:
        # Game.deserialize уже внутри load_slot; слушатели slot_loaded решают,
        # что делать дальше (Main: запуск/пересоздание мира).
        if SaveSystem.load_slot(slot):
                slot_loaded.emit(slot)
                close()
        else:
                print("SaveLoadWindow: загрузка слота %d не удалась" % slot)


func _on_delete_pressed(slot: int) -> void:
        # Решение P3: без подтверждения (см. заголовок файла).
        if SaveSystem.delete_slot(slot):
                print("SaveLoadWindow: слот %d удалён" % slot)
        _refresh_rows()
